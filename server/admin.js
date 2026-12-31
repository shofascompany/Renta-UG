// Main-admin account management, shared by the Express server (server/index.js) and the
// Netlify Function (netlify/functions/admin.mjs), so it works locally AND on the live site.
// `db` is a Supabase client created with the SERVICE ROLE key: never use this in the browser.
import { randomBytes } from 'node:crypto'
import { phoneKey } from '../src/lib/phone.js'
import { PHONE_ONLY_EMAIL_DOMAIN, isPlaceholderEmail } from '../src/lib/placeholderEmail.js'
import { strongPassword, PASSWORD_MESSAGE } from './password.js'

export class HttpError extends Error {
  constructor(status, message) {
    super(message)
    this.status = status
  }
}

const BAN_FOREVER = '876000h' // ~100 years

// Unusable random password: first-time landlords sign in by email only, then set their own.
export const placeholderPassword = () => randomBytes(24).toString('base64url')

function check(error) {
  if (error) throw new HttpError(500, error.message)
}

// The signed-in user behind a "Bearer <token>" header, who must be the main admin.
export async function requireSuperadmin(db, authorization) {
  const token = authorization?.replace(/^Bearer\s+/i, '')
  if (!token) throw new HttpError(401, 'Not signed in.')
  const { data, error } = await db.auth.getUser(token)
  if (error || !data.user) throw new HttpError(401, 'Session expired. Please sign in again.')
  const { data: profile, error: pErr } = await db.from('profiles').select('role').eq('id', data.user.id).maybeSingle()
  check(pErr)
  if (profile?.role !== 'superadmin') throw new HttpError(403, 'Only the main admin can do this.')
  return data.user
}

// Register a landlord: creates their login and marks them for a password-free first sign-in.
export async function createLandlord(db, body) {
  const name = body?.name?.trim()
  const email = body?.email?.trim().toLowerCase()
  const phone = body?.phone?.trim() || null
  if (!name || !email) throw new HttpError(400, 'Name and email are required.')

  const { data, error } = await db.auth.admin.createUser({
    email,
    password: placeholderPassword(), // never used: they set their own on first sign-in
    email_confirm: true,
    user_metadata: { full_name: name },
  })
  if (error) {
    const taken = /already|registered|exists/i.test(error.message)
    throw new HttpError(400, taken ? 'An account with this email already exists.' : error.message)
  }

  const { error: pErr } = await db
    .from('profiles')
    .upsert({ id: data.user.id, email, full_name: name, phone, role: 'landlord', active: true, must_change_password: true })
  if (pErr) {
    // Never leave a half-made login behind: it would sign in as a TENANT and be asked for a connection code
    await db.auth.admin.deleteUser(data.user.id)
    check(pErr)
  }
  // No setup code for landlords: they sign in the first time with their email (or phone) and choose a password
  await db.from('setup_codes').delete().eq('user_id', data.user.id)
  return { id: data.user.id }
}

// The permanent landlord account: can never be deleted or suspended (the database refuses it too,
// see database/49_protected_account.sql). Matched by its flag, or its email before database/46 ran.
export const PROTECTED_EMAILS = ['ngumisiriza@gmail.com']
export const isProtectedProfile = (p) =>
  Boolean(p && (p.subscription_exempt === true || PROTECTED_EMAILS.includes(String(p.email ?? '').toLowerCase())))

// Update a landlord's details, reset their password (→ first sign-in again), or suspend / reactivate.
export async function updateLandlord(db, id, body) {
  const { data: target, error: tErr } = await db.from('profiles').select('*').eq('id', id).maybeSingle()
  check(tErr)
  if (target?.role !== 'landlord') throw new HttpError(404, 'Landlord not found.')

  const { name, phone, resetPassword, active } = body ?? {}
  if (active === false && isProtectedProfile(target)) {
    throw new HttpError(403, 'This is the permanent Renta UG landlord account. It cannot be suspended.')
  }
  if (resetPassword === true && isProtectedProfile(target)) {
    throw new HttpError(403, 'This is the permanent Renta UG landlord account. Its password is permanent and cannot be reset.')
  }
  const authAttrs = {}
  const profile = {}
  if (typeof name === 'string' && name.trim()) {
    profile.full_name = name.trim()
    authAttrs.user_metadata = { full_name: name.trim() }
  }
  if (typeof phone === 'string') profile.phone = phone.trim() || null
  if (resetPassword === true) {
    authAttrs.password = placeholderPassword()
    profile.must_change_password = true
  }
  if (typeof active === 'boolean') {
    profile.active = active
    authAttrs.ban_duration = active ? 'none' : BAN_FOREVER
  }

  if (Object.keys(authAttrs).length) {
    const { error } = await db.auth.admin.updateUserById(id, authAttrs)
    if (error) throw new HttpError(400, error.message)
  }
  if (Object.keys(profile).length) {
    const { error } = await db.from('profiles').update(profile).eq('id', id)
    check(error)
  }
  return { ok: true }
}

// ── Tenants without a smartphone → app access ─────────────────────────────
// A tenant managed by their landlord has no app account. When they get a smartphone, the landlord
// gives them app access: we create their login straight away (already linked to the landlord, so
// no connection code). They sign in with their PHONE NUMBER the first time, then add their email
// and choose a password (completeTenantAccount).

// Stand-in email until the tenant adds their own (never shown, never emailed). The same rule as the browser's.
export { PHONE_ONLY_EMAIL_DOMAIN, isPlaceholderEmail }

// The signed-in user behind a "Bearer <token>" header + their profile.
export async function requireUserProfile(db, authorization) {
  const token = authorization?.replace(/^Bearer\s+/i, '')
  if (!token) throw new HttpError(401, 'Not signed in.')
  const { data, error } = await db.auth.getUser(token)
  if (error || !data.user) throw new HttpError(401, 'Session expired. Please sign in again.')
  const { data: profile, error: pErr } = await db
    .from('profiles')
    .select('id, role, active, must_change_password, full_name')
    .eq('id', data.user.id)
    .maybeSingle()
  check(pErr)
  return { user: data.user, profile }
}

// Landlord gives one of their tenants app access (sign-in with their phone number).
export async function giveTenantAppAccess(db, landlordId, tenantId) {
  // The server writes with full rights, so it checks the landlord's subscription itself
  const { data: me, error: sErr } = await db.from('profiles').select('*').eq('id', landlordId).maybeSingle()
  if (sErr && !/subscription_(until|exempt)/.test(sErr.message)) check(sErr) // column missing = database update not run yet
  // To the exact moment, like the database (database/61): the day after the last whole day, at its time of day
  const ends = me?.subscription_until ? new Date(`${me.subscription_until}T${(me.subscription_clock ?? '00:00:00').slice(0, 8)}+03:00`).getTime() + 86_400_000 : 0
  if (!sErr && me && 'subscription_until' in me && !me.subscription_exempt && ends <= Date.now()) {
    throw new HttpError(402, 'Your Renta UG subscription has ended. Renew it on the Subscription page to keep managing your properties.')
  }
  const { data: t, error } = await db
    .from('tenants')
    .select('id, landlord_id, user_id, property_id, full_name, phone, email')
    .eq('id', tenantId)
    .maybeSingle()
  check(error)
  if (!t || t.landlord_id !== landlordId) throw new HttpError(404, 'Tenant not found.')
  if (!t.property_id) throw new HttpError(400, 'This tenant is not renting a house right now.')
  if (t.user_id) throw new HttpError(400, 'This tenant already has app access.')
  // They sign in with their phone number, or with the email their landlord added them with
  const ownEmail = t.email && !isPlaceholderEmail(t.email) ? String(t.email).trim().toLowerCase() : null
  const hasPhone = Boolean(phoneKey(t.phone))
  if (!hasPhone && !ownEmail) throw new HttpError(400, "Add the tenant's phone number or email first. They sign in with it.")

  // The phone number and the email must not already belong to another account (they then connect with a code instead)
  if (hasPhone) {
    const { data: others, error: oErr } = await db.from('profiles').select('id, phone').not('phone', 'is', null)
    check(oErr)
    if ((others ?? []).some((p) => phoneKey(p.phone) === phoneKey(t.phone))) {
      throw new HttpError(409, 'This phone number is already used by another Renta account.')
    }
  }
  if (ownEmail) {
    const { data: taken, error: eErr } = await db.from('profiles').select('id').ilike('email', ownEmail).limit(1)
    check(eErr)
    if (taken?.length) throw new HttpError(409, 'This email is already used by another Renta account.')
  }

  const email = ownEmail ?? `tenant-${t.id}@${PHONE_ONLY_EMAIL_DOMAIN}`
  const { data: created, error: cErr } = await db.auth.admin.createUser({
    email,
    password: placeholderPassword(), // never used: they set their own on first sign-in
    email_confirm: true,
    user_metadata: { full_name: t.full_name },
  })
  if (cErr) {
    const dup = /already|registered|exists/i.test(cErr.message)
    throw new HttpError(dup ? 409 : 400, dup ? 'This email is already used by another Renta account.' : cErr.message)
  }
  const userId = created.user.id

  const { error: pErr } = await db.from('profiles').upsert({
    id: userId,
    email,
    full_name: t.full_name,
    phone: hasPhone ? t.phone : null,
    role: 'tenant',
    must_change_password: true,
  })
  if (pErr) {
    await db.auth.admin.deleteUser(userId)
    check(pErr)
  }

  // Link the login to the tenant record: no connection code needed. Until they have registered, their landlord runs
  // the account (managed, "invited, not registered yet"), with or without a smartphone; completeTenantAccount (and
  // their first visit, database/57) switches them over.
  const { error: lErr } = await db
    .from('tenants')
    .update({ user_id: userId, managed_by_landlord: true, connect_code: null, connect_code_expires_at: null })
    .eq('id', t.id)
  if (lErr) {
    await db.auth.admin.deleteUser(userId)
    check(lErr)
  }
  // No setup code: their first sign-in with this phone number or email goes straight to creating a password
  await db.from('setup_codes').delete().eq('user_id', userId)
  return { ok: true, phone: hasPhone ? t.phone : null, email: ownEmail, signInWith: hasPhone ? t.phone : ownEmail }
}

// Tenant's first sign-in (after app access was given): add their email and choose a password.
export async function completeTenantAccount(db, user, profile, body) {
  if (profile?.role !== 'tenant' || !profile.must_change_password) {
    throw new HttpError(400, 'Your account is already set up.')
  }
  const email = String(body?.email ?? '').trim().toLowerCase()
  const password = String(body?.password ?? '')
  if (!/^[^\s@]+@[^\s@]+\.[a-z]{2,}$/i.test(email)) throw new HttpError(400, 'Enter a valid email address.')
  if (isPlaceholderEmail(email)) throw new HttpError(400, 'Enter your own email address.')
  if (!strongPassword(password, email)) throw new HttpError(400, PASSWORD_MESSAGE)

  const { data: taken, error: tErr } = await db.from('profiles').select('id').ilike('email', email).neq('id', user.id).limit(1)
  check(tErr)
  if (taken?.length) throw new HttpError(400, 'This email is already used by another account.')

  const { error } = await db.auth.admin.updateUserById(user.id, { email, email_confirm: true, password, app_metadata: { links: null } })
  if (error) {
    const dup = /already|registered|exists/i.test(error.message)
    throw new HttpError(400, dup ? 'This email is already used by another account.' : error.message)
  }
  const { error: pErr } = await db.from('profiles').update({ email, must_change_password: false }).eq('id', user.id)
  check(pErr)
  // Two updates, so a problem with one never stops the other. Their landlord sees them as "uses the app" at once.
  for (const change of [{ email }, { managed_by_landlord: false }]) {
    const { error: tenantErr } = await db.from('tenants').update(change).eq('user_id', user.id)
    if (tenantErr) console.error('[tenant account]', Object.keys(change)[0], tenantErr.message) // retried: see invite.js and database/57
  }
  return { ok: true, email }
}

// Permanently delete an inactive account: a suspended landlord, or a tenant with no current rental.
// Main admin: archive everything, then delete every landlord + tenant (data AND login accounts).
// The main admin types the exact phrase to confirm. The archive stays readable by the main admin only.
export const CLEAR_PHRASE = 'DELETE ALL USERS'
export async function archiveAndClear(db, meId, body) {
  if (String(body?.confirm ?? '').trim().toUpperCase() !== CLEAR_PHRASE) {
    throw new HttpError(400, `Type ${CLEAR_PHRASE} to confirm.`)
  }
  const { data, error } = await db.rpc('admin_archive_and_clear', { p_actor: meId, p_note: body?.note ?? null })
  if (error) {
    if (/could not find the function|does not exist/i.test(error.message)) {
      throw new HttpError(500, 'This needs a database update: run database/update_existing.sql in Supabase.')
    }
    throw new HttpError(500, error.message)
  }
  // Remove the login accounts too (their data is already archived and cleared).
  // The database never lists the permanent account; this check is a second lock.
  const { data: keep } = await db.from('profiles').select('*').in('id', data.user_ids ?? [])
  const protectedIds = new Set((keep ?? []).filter(isProtectedProfile).map((p) => p.id))
  const failed = []
  for (const id of data.user_ids ?? []) {
    if (id === meId || protectedIds.has(id)) continue
    const { error: dErr } = await db.auth.admin.deleteUser(id)
    if (dErr && !/not found/i.test(dErr.message)) failed.push(id)
  }
  return { archiveId: data.archive_id, counts: data.counts, accountsDeleted: (data.user_ids?.length ?? 0) - failed.length, failed: failed.length }
}

// opts.force (main admin's Danger zone, typed confirmation): delete ANY landlord or tenant account.
//   • an active landlord: their account and everything they own (houses, tenants, payments) is removed
//   • a renting tenant: their tenancy is ended first (the house becomes vacant, history kept in Records)
export async function deleteUser(db, meId, id, opts = {}) {
  const force = opts?.force === true
  if (id === meId) throw new HttpError(400, 'You cannot delete the main admin account.')
  const { data: target, error } = await db.from('profiles').select('*').eq('id', id).maybeSingle()
  check(error)
  if (!target) throw new HttpError(404, 'User not found.')
  if (target.role === 'superadmin') throw new HttpError(400, 'The main admin account cannot be deleted.')
  if (isProtectedProfile(target)) {
    throw new HttpError(403, 'This is the permanent Renta UG landlord account. It and its data can never be deleted.')
  }
  if (target.role === 'landlord' && target.active && !force) {
    throw new HttpError(400, 'Suspend this landlord first. Only inactive landlords can be deleted.')
  }
  if (target.role === 'tenant') {
    const { data: stays, error: rErr } = await db
      .from('tenants')
      .select('id, property_id')
      .eq('user_id', id)
      .not('property_id', 'is', null)
    check(rErr)
    if (stays?.length && !force) {
      throw new HttpError(400, 'This tenant still has an active rental. Their landlord must end the tenancy first.')
    }
    for (const s of stays ?? []) {
      const { error: eErr } = await db
        .from('tenants')
        .update({ property_id: null, last_property_id: s.property_id, ended_at: new Date().toISOString(), user_id: null })
        .eq('id', s.id)
      check(eErr)
    }
  }
  const { error: delErr } = await db.auth.admin.deleteUser(id)
  if (delErr) throw new HttpError(400, delErr.message)
  return { ok: true }
}
