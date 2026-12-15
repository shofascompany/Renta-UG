// The QR code / 8-digit code on a house or room (database/70). Shared by Express and Netlify Functions.
//
//   POST /api/room/open { code } → { status, room? }
//     ok        the room is free: { name, house, location, type, rent, landlord }
//     reserved  the landlord already added a tenant there who has no account yet (same details shown)
//     taken     a tenant with an account lives there: nobody else can join until they leave; only that tenant can
//               sign in from here (/api/room/enter). + mine: true when the person asking is signed in as that tenant
//               + email: the email of their account, partly hidden ("am•••••@gmail.com"), so the sign-in page can
//               say whose account it is; null when they have no email yet (they sign in with their phone number)
//     invalid   no such code       locked  too many wrong codes from this connection (+ minutes)
//     blank     a QR sticker the main admin hasn't given a room yet (database/71)
//     retired   a QR sticker that was replaced or deleted: it never works again
//
//   POST /api/room/enter { code, password, email? } → { status: 'ok', accessToken, refreshToken } | { status: 'changed' }
//     The room's sign-in page (RoomSignInView). A room that is taken opens only for the tenant who lives there: the page
//     shows whose account it is and asks only for its password, which signs them in. A wrong password is refused and
//     nobody is signed in. (An email may still be sent, by an older copy of the page: then it must be the tenant's, and
//     a wrong email gets the same answer as a wrong password.) 'changed': the code is wrong, or nobody with an account
//     lives there any more (the page goes back to the room's welcome page).
//     Continue with Google on the same page: POST /api/auth/google/room (server/googleAuth.js), via tenantOfRoom below.
//
// Anyone can open it (they have no account yet), so wrong codes are counted per connection: 12 wrong ones lock it for
// 15 minutes. A right code never resets the count. Only a hash of the address is kept (login_failures, database/44).
// Wrong login details for a taken room are counted per room: 5 lock that room's login for 15 minutes.
import { createHash } from 'node:crypto'
import { HttpError } from './admin.js'

const MAX_FAILS = 12
const ENTER_FAILS = 5
const LOCK_MINUTES = 15
const NEEDS_DB = 'This needs a database update: run database/update_existing.sql in Supabase.'
const NOT_THEIRS = "These are not the login details of this room's tenant. Only the tenant who lives here can sign in here."
const WRONG_PASSWORD = 'Incorrect password. Please try again.'
// The stand-in address of a tenant who signs in with their phone number (database/57): not an email to show
const STAND_IN = /@phone-signin\.example\.com$/i

// "amina.nakato@gmail.com" → "am•••••@gmail.com": enough for the tenant to see it is their account, not enough to
// give their address away to whoever scans the sticker. Always five dots, so it doesn't tell the length either.
export function maskEmail(email) {
  const e = String(email ?? '').trim().toLowerCase()
  const at = e.lastIndexOf('@')
  if (at < 1 || at === e.length - 1 || STAND_IN.test(e)) return null
  return `${e.slice(0, at <= 2 ? 1 : 2)}•••••${e.slice(at)}`
}

const keyFor = (ip) => `room-ip:${createHash('sha256').update(`renta-room:${ip || 'unknown'}`).digest('hex').slice(0, 32)}`
const enterKey = (propertyId) => `room-enter:${propertyId}`
const firstName = (name) => String(name ?? '').trim().split(/\s+/)[0] || null
const cleanCode = (v) => String(v ?? '').replace(/\D/g, '')
const isCode = (c) => /^[1-9]\d{7}$/.test(c)
const pause = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

function fail(error) {
  if (!error) return
  throw new HttpError(500, /room_code|login_failures|does not exist|schema cache/i.test(error.message) ? NEEDS_DB : error.message)
}

async function lockedFor(db, key) {
  const { data, error } = await db.from('login_failures').select('locked_until').eq('key', key).maybeSingle()
  fail(error)
  const until = data?.locked_until ? new Date(data.locked_until).getTime() : 0
  return until > Date.now() ? Math.ceil((until - Date.now()) / 60_000) : 0
}

// One more failure for this key → true when it is now locked for LOCK_MINUTES
async function countFailure(db, key, max) {
  const { data } = await db.from('login_failures').select('fails, locked_until').eq('key', key).maybeSingle()
  const expired = data?.locked_until && new Date(data.locked_until).getTime() <= Date.now()
  const fails = (expired ? 0 : (data?.fails ?? 0)) + 1
  const locked = fails >= max
  await db.from('login_failures').upsert({
    key,
    fails: locked ? 0 : fails,
    locked_until: locked ? new Date(Date.now() + LOCK_MINUTES * 60_000).toISOString() : null,
    updated_at: new Date().toISOString(),
  })
  return locked
}

async function wrongCode(db, key) {
  return (await countFailure(db, key, MAX_FAILS)) ? { status: 'locked', minutes: LOCK_MINUTES } : { status: 'invalid' }
}

// The house or room with this code, or null
async function roomByCode(db, code) {
  const { data: p, error } = await db
    .from('properties')
    .select('id, landlord_id, name, location, type, rent, rental_id')
    .eq('room_code', code)
    .maybeSingle()
  fail(error)
  return p
}

// The tenant living in a room (the same one claim_room looks at: the first one added)
async function occupantOf(db, propertyId) {
  const { data, error } = await db.from('tenants').select('user_id').eq('property_id', propertyId).order('created_at').limit(1).maybeSingle()
  fail(error)
  return data
}

// Who is asking (signed in), or null. Never fails the page: a wrong or old token is just "not signed in".
async function callerId(db, authorization) {
  const token = String(authorization ?? '').replace(/^Bearer\s+/i, '').trim()
  if (!token) return null
  try {
    const { data, error } = await db.auth.getUser(token)
    return error ? null : (data?.user?.id ?? null)
  } catch {
    return null
  }
}

// The email a user signs in with (their Supabase account's), or null. Never fails the page.
async function emailOf(db, userId) {
  try {
    const { data, error } = await db.auth.admin.getUserById(userId)
    return error ? null : (data?.user?.email ?? null)
  } catch {
    return null
  }
}

export async function openRoom(db, body, ip, authorization = null) {
  const key = keyFor(ip)
  const minutes = await lockedFor(db, key)
  if (minutes) return { status: 'locked', minutes }

  const code = cleanCode(body?.code)
  if (!isCode(code)) return wrongCode(db, key)

  const p = await roomByCode(db, code)
  if (!p) {
    // A real sticker that has no room (yet): not a wrong code
    const { data: sticker } = await db.from('room_stickers').select('retired_at').eq('code', code).maybeSingle()
    if (sticker) return { status: sticker.retired_at ? 'retired' : 'blank' }
    // A sticker that was deleted (database/72): it no longer works
    const { data: gone } = await db.from('room_codes_retired').select('code').eq('code', code).maybeSingle()
    if (gone) return { status: 'retired' }
    return wrongCode(db, key)
  }

  const [landlord, rental, tenant] = await Promise.all([
    db.from('profiles').select('full_name, role, active').eq('id', p.landlord_id).maybeSingle(),
    p.rental_id ? db.from('rentals').select('name, location').eq('id', p.rental_id).maybeSingle() : { data: null },
    occupantOf(db, p.id),
  ])
  for (const r of [landlord, rental]) fail(r.error)
  if (landlord.data?.role !== 'landlord' || !landlord.data.active) return wrongCode(db, key)

  const status = !tenant ? 'ok' : tenant.user_id ? 'taken' : 'reserved'
  let taken = {}
  if (status === 'taken') {
    const [caller, email] = await Promise.all([callerId(db, authorization), emailOf(db, tenant.user_id)])
    taken = { email: maskEmail(email), ...(caller === tenant.user_id ? { mine: true } : {}) }
  }
  return {
    status,
    ...taken,
    room: {
      name: p.name,
      house: rental.data?.name ?? null,
      location: p.location || rental.data?.location || '',
      type: p.type ?? null,
      rent: Number(p.rent) || 0,
      landlord: firstName(landlord.data.full_name),
    },
  }
}

// The tenant with an account who lives in the room with this code: { propertyId, userId }. Null when the code is wrong
// (counted against this connection, as on the welcome page) or nobody with an account lives there any more (or the
// landlord was suspended): the page then goes back to the welcome page, which checks again and says why.
// Shared by the password sign-in below and Continue with Google (server/googleAuth.js, step 'room').
export async function tenantOfRoom(db, rawCode, ip) {
  const ipKey = keyFor(ip)
  const ipMinutes = await lockedFor(db, ipKey)
  if (ipMinutes) throw new HttpError(429, `Too many wrong tries. Try again in ${ipMinutes} minute${ipMinutes === 1 ? '' : 's'}.`)
  const code = cleanCode(rawCode)
  const p = isCode(code) ? await roomByCode(db, code) : null
  if (!p) {
    await countFailure(db, ipKey, MAX_FAILS)
    return null
  }
  const [landlord, tenant] = await Promise.all([
    db.from('profiles').select('role, active').eq('id', p.landlord_id).maybeSingle(),
    occupantOf(db, p.id),
  ])
  fail(landlord.error)
  if (landlord.data?.role !== 'landlord' || !landlord.data.active || !tenant?.user_id) return null
  return { propertyId: p.id, userId: tenant.user_id }
}

// POST /api/room/enter (see the top of this file). `signInClient` is a throwaway Supabase client used only to check the
// password, so the server's own client never holds anyone's session. Every refusal takes at least `minMs`, so a wrong
// email (refused at once) can't be told apart from a wrong password (checked by Supabase).
export async function enterRoom(db, signInClient, body, ip, { minMs = 900 } = {}) {
  const started = Date.now()
  const email = String(body?.email ?? '').trim().toLowerCase() // optional: the page shows whose account it is
  const password = String(body?.password ?? '')
  if (email && !/^[^\s@]+@[^\s@]+\.[a-z]{2,}$/i.test(email)) throw new HttpError(400, 'Enter the email of the tenant who lives here, like you@gmail.com.')
  if (!password) throw new HttpError(400, 'Enter your password.')

  const room = await tenantOfRoom(db, body?.code, ip)
  if (!room) return { status: 'changed' }

  const key = enterKey(room.propertyId)
  const minutes = await lockedFor(db, key)
  if (minutes) throw new HttpError(429, `Too many wrong tries for this room. Try again in ${minutes} minute${minutes === 1 ? '' : 's'}.`)

  // Not the tenant's details: counted, and the same answer whatever was wrong
  const refuse = async () => {
    const locked = await countFailure(db, key, ENTER_FAILS)
    const wait = minMs - (Date.now() - started)
    if (wait > 0) await pause(wait)
    if (locked) throw new HttpError(429, `Too many wrong tries for this room. Try again in ${LOCK_MINUTES} minutes.`)
    throw new HttpError(400, email ? NOT_THEIRS : WRONG_PASSWORD)
  }

  const { data: who, error: whoError } = await db.auth.admin.getUserById(room.userId)
  if (whoError) throw new HttpError(503, 'The login could not be checked. Please try again.')
  const theirEmail = String(who?.user?.email ?? '').trim().toLowerCase()
  // No email yet (they sign in with their phone number): no password sign-in from here
  if (!theirEmail || STAND_IN.test(theirEmail) || (email && theirEmail !== email)) return refuse()

  const { data, error } = await signInClient.auth.signInWithPassword({ email: theirEmail, password })
  if (error) {
    if (/banned/i.test(error.message)) throw new HttpError(403, 'This account has been suspended. Please contact Renta UG.')
    if (/invalid login|invalid credentials/i.test(error.message)) return refuse()
    throw new HttpError(503, 'The login could not be checked. Check your internet connection and try again.')
  }
  if (data?.user?.id !== room.userId || !data.session) {
    // Never expected (one email is one account), but nobody else may be signed in from here
    await signInClient.auth.signOut({ scope: 'local' }).catch(() => {})
    return refuse()
  }
  await db.from('login_failures').delete().eq('key', key)
  return { status: 'ok', accessToken: data.session.access_token, refreshToken: data.session.refresh_token }
}
