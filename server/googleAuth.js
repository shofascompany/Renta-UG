// Continue with Google. Shared by the Express server (server/index.js) and the Netlify Function
// (netlify/functions/google-auth.mjs), so it works locally AND on the live site.
//
//   POST /api/auth/google/sign-in { credential }        → { status: 'signed_in' | 'created', tokenHash }
//                                                        or { status: 'link_required', email, ticket }
//   POST /api/auth/google/link    { ticket | credential } + signed in → { ok: true, email }
//   POST /api/auth/google/unlink                          + signed in → { ok: true }
//   POST /api/auth/google/capture { credential }         + signed in → { email, ticket }
//        a tenant finishing the account their landlord set up: Google gives (and has verified) their email. Nothing is
//        saved here; the account is finished with that email and a password, then Google is linked with the ticket.
//   POST /api/auth/google/room    { code, credential }   → { status: 'signed_in', tokenHash }
//                                                        or { status: 'link_required', email, ticket } | { status: 'changed' }
//        a room's sign-in page (RoomSignInView): opens only for the tenant who lives in that room (see roomSignIn below).
//
// · The Google ID token ("credential") is checked HERE, never trusted from the browser: Google's signature, expiry,
//   issuer, audience (= GOOGLE_CLIENT_ID) and a verified email. Each token works once. It is never logged or stored
//   (only a hash, to refuse it a second time).
// · An account is found by Google's permanent id ("sub"), never by the email alone.
// · An email that already has a Renta account is NOT merged automatically. The person first logs in to that account
//   with its password; only then is Google linked to it. A signed "ticket" (10 minutes, no secrets inside) carries the
//   Google identity from the Google step to the password step.
// · Supabase stays the only user database and session system: a verified Google user gets the same one-time sign-in
//   token as a first-time landlord (signIn.js), which the browser exchanges for a normal Supabase session.
// · Why not Supabase's own Google provider (signInWithIdToken)? It links accounts by email automatically, and sign-up
//   here does not verify emails: someone could register a victim's Gmail with their own password first, and the
//   victim's later Google sign-in would land in that account. Here an existing account always needs its password.
import { createHash, createHmac, timingSafeEqual } from 'node:crypto'
import { OAuth2Client } from 'google-auth-library'
import { HttpError, requireUserProfile } from './admin.js'
import { nameFromEmail } from './signup.js'
import { tenantOfRoom } from './room.js'
import { isNetworkError, NETWORK_MESSAGE } from '../src/lib/retryFetch.js'

const ISSUERS = new Set(['accounts.google.com', 'https://accounts.google.com'])
const DEFAULT_ORIGINS = ['https://rentaug.store', 'https://www.rentaug.store', 'http://localhost:5173']
const TICKET_MINUTES = 10
const RATE_LIMIT = 20 // Google requests per connection…
const RATE_WINDOW_MIN = 10 // …in each 10 minutes
const HOURLY_ACCOUNTS = 150 // new accounts per hour across everyone (same as sign-up)
const CLOCK_SKEW_S = 60

const FAILED = 'Google sign-in did not work. Please try again, or use your email.'
const NOT_CONFIRMED = 'Google could not confirm your sign-in, or it has expired. Please try again.'
const NEEDS_DB = 'This needs a database update: run database/update_existing.sql in Supabase.'
const NOT_THE_TENANT = "This Google account is not the account of this room's tenant. Only the tenant who lives here can sign in here."
const normal = (v) => String(v ?? '').trim().toLowerCase()
const sha256 = (v) => createHash('sha256').update(v).digest('hex')

function dbError(error) {
  if (isNetworkError(error)) return new HttpError(503, NETWORK_MESSAGE)
  const missing = /google_identities|google_token_uses|sign_in_methods|auth_provider|avatar_url|does not exist|schema cache/i
  return missing.test(error?.message ?? '') ? new HttpError(500, NEEDS_DB) : new HttpError(500, FAILED)
}
const check = (error) => {
  if (error) throw dbError(error)
}

// The same Google "Web application" client as the browser (VITE_GOOGLE_CLIENT_ID). Not a secret.
export const googleClientId = (env = process.env) => String(env.GOOGLE_CLIENT_ID || env.VITE_GOOGLE_CLIENT_ID || '').trim()

// Only pages of this website may ask (a request from another site is refused).
export function allowedOrigins(env = process.env) {
  const extra = String(env.GOOGLE_ALLOWED_ORIGINS ?? '').split(',')
  return new Set(
    [...DEFAULT_ORIGINS, env.CLIENT_URL, env.URL, ...extra].map((o) => String(o ?? '').trim().replace(/\/+$/, '')).filter(Boolean),
  )
}
export function checkOrigin(origin, env = process.env) {
  if (!origin || !allowedOrigins(env).has(String(origin).replace(/\/+$/, ''))) {
    throw new HttpError(403, 'Google sign-in only works on the Renta UG website.')
  }
}

// ── The Google ID token ──────────────────────────────────────

// What we keep from a token that passed every check. Anything not listed here is ignored.
export function checkPayload(p, clientId, now = Date.now()) {
  if (!p || typeof p !== 'object') throw new HttpError(401, NOT_CONFIRMED)
  if (!ISSUERS.has(p.iss)) throw new HttpError(401, NOT_CONFIRMED)
  const audience = Array.isArray(p.aud) ? p.aud : [p.aud]
  if (!clientId || !audience.includes(clientId)) throw new HttpError(401, NOT_CONFIRMED)
  if (!Number.isFinite(p.exp) || p.exp * 1000 + CLOCK_SKEW_S * 1000 <= now) throw new HttpError(401, NOT_CONFIRMED)
  if (typeof p.sub !== 'string' || !/^[A-Za-z0-9_-]{1,255}$/.test(p.sub)) throw new HttpError(401, NOT_CONFIRMED)
  const email = normal(p.email)
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email) || email.length > 254) {
    throw new HttpError(400, 'Your Google account has no email address we can use. Use your email and a password instead.')
  }
  if (p.email_verified !== true && p.email_verified !== 'true') {
    throw new HttpError(403, 'Your Google email address is not verified yet. Verify it with Google first, or use your email and a password.')
  }
  const name = String(p.name ?? '').replace(/[\u0000-\u001f\u007f<>]/g, '').trim().slice(0, 60) // eslint-disable-line no-control-regex
  let picture = null
  try {
    const u = new URL(String(p.picture ?? ''))
    if (u.protocol === 'https:' && /(^|\.)googleusercontent\.com$/.test(u.hostname) && u.href.length <= 2048) picture = u.href
  } catch {
    /* no picture */
  }
  return { sub: p.sub, email, name, picture, exp: p.exp }
}

let googleClient = null
// Checks Google's signature (Google's public keys), expiry, issuer and audience, then our own rules (checkPayload).
// `client` is for tests only (Google's real keys are fetched otherwise).
export async function verifyCredential(credential, clientId, client = null) {
  if (!clientId) throw new HttpError(503, 'Google sign-in is not set up yet. Use your email for now.')
  if (typeof credential !== 'string' || credential.length > 4096 || !/^[\w-]+\.[\w-]+\.[\w-]+$/.test(credential)) {
    throw new HttpError(400, FAILED)
  }
  const verifier = client ?? (googleClient ??= new OAuth2Client())
  let payload
  try {
    const ticket = await verifier.verifyIdToken({ idToken: credential, audience: clientId })
    payload = ticket.getPayload()
  } catch (e) {
    if (isNetworkError(e) || /ENOTFOUND|ECONNRESET|ETIMEDOUT|fetch failed|certificates/i.test(e?.message ?? '')) {
      throw new HttpError(503, NETWORK_MESSAGE)
    }
    // Not logged and not shown: Google's error text can contain the token itself
    throw new HttpError(401, NOT_CONFIRMED)
  }
  return checkPayload(payload, clientId)
}

// Each token works once: a copied token (from a shared screen, a log…) can't sign anyone in again.
async function useTokenOnce(db, credential, exp) {
  const { error } = await db
    .from('google_token_uses')
    .insert({ token_hash: sha256(`renta-google:${credential}`), expires_at: new Date((exp + 300) * 1000).toISOString() })
  if (error?.code === '23505') throw new HttpError(401, 'This Google sign-in was already used. Tap Continue with Google again.')
  check(error)
  await db.from('google_token_uses').delete().lt('expires_at', new Date().toISOString()) // old ones are no use to anyone
}

// ── The link ticket (Google step → password step) ────────────
const ticketKey = (secret) => createHash('sha256').update(`renta-google-link:${secret}`).digest()
const signTicket = (data, secret) => createHmac('sha256', ticketKey(secret)).update(data).digest('base64url')

export function makeTicket(g, secret, now = Date.now()) {
  const data = Buffer.from(
    JSON.stringify({ v: 1, sub: g.sub, email: g.email, picture: g.picture ?? null, exp: now + TICKET_MINUTES * 60_000 }),
  ).toString('base64url')
  return `${data}.${signTicket(data, secret)}`
}

export function readTicket(ticket, secret, now = Date.now()) {
  const expired = new HttpError(400, 'This Google link request has expired. Tap Continue with Google again.')
  const text = String(ticket ?? '')
  const [data, mac, extra] = text.split('.')
  if (!data || !mac || extra !== undefined || text.length > 2048) throw expired
  const want = Buffer.from(signTicket(data, secret))
  const got = Buffer.from(mac)
  if (want.length !== got.length || !timingSafeEqual(want, got)) throw expired
  let t
  try {
    t = JSON.parse(Buffer.from(data, 'base64url').toString())
  } catch {
    throw expired
  }
  if (t?.v !== 1 || typeof t.sub !== 'string' || typeof t.email !== 'string' || !(t.exp > now)) throw expired
  return { sub: t.sub, email: t.email, picture: t.picture ?? null }
}

// ── Limits ───────────────────────────────────────────────────
// Per connection: RATE_LIMIT requests in each RATE_WINDOW_MIN minutes. Only a hash of the address is kept.
async function rateLimit(db, ip, now = Date.now()) {
  const bucket = Math.floor(now / (RATE_WINDOW_MIN * 60_000))
  const key = `google:${sha256(`renta-google-ip:${ip || 'unknown'}`).slice(0, 32)}:${bucket}`
  const { data, error } = await db.from('login_failures').select('fails').eq('key', key).maybeSingle()
  check(error)
  const count = (data?.fails ?? 0) + 1
  if (count > RATE_LIMIT) throw new HttpError(429, 'Too many Google sign-in attempts. Please wait a few minutes and try again.')
  const { error: upErr } = await db.from('login_failures').upsert({ key, fails: count, locked_until: null, updated_at: new Date(now).toISOString() })
  check(upErr)
  if (count === 1) {
    // A new window: forget the old ones
    await db.from('login_failures').delete().like('key', 'google:%').lt('updated_at', new Date(now - 3_600_000).toISOString())
  }
}

async function hourlyAccounts(db) {
  const since = new Date(Date.now() - 3_600_000).toISOString()
  const { count, error } = await db.from('profiles').select('id', { count: 'exact', head: true }).gte('created_at', since)
  check(error)
  if ((count ?? 0) >= HOURLY_ACCOUNTS) throw new HttpError(429, 'Too many new accounts right now. Please try again in a few minutes.')
}

// ── Lookups ──────────────────────────────────────────────────
const PROFILE = 'id, email, role, active, must_change_password, avatar_url'

async function identityBySub(db, sub) {
  const { data, error } = await db.from('google_identities').select('user_id').eq('google_sub', sub).maybeSingle()
  check(error)
  return data
}
async function identityOf(db, userId) {
  const { data, error } = await db.from('google_identities').select('google_sub').eq('user_id', userId).maybeSingle()
  check(error)
  return data
}
async function profileById(db, id) {
  const { data, error } = await db.from('profiles').select(PROFILE).eq('id', id).maybeSingle()
  check(error)
  return data
}
async function profileByEmail(db, email) {
  const { data, error } = await db
    .from('profiles')
    .select(PROFILE)
    .ilike('email', email.replace(/[\\%_]/g, '\\$&')) // any letter case
    .limit(1)
    .maybeSingle()
  check(error)
  return data
}

// Who may use Google at all
function assertAllowed(profile) {
  if (profile.role === 'superadmin') throw new HttpError(403, "This account can't use Google sign-in. Log in with your password.")
  if (profile.active === false) throw new HttpError(403, 'This account has been suspended. Please contact Renta UG.')
}

// The Google picture, only if the account has none (a picture chosen later is never replaced)
async function keepPicture(db, profile, picture) {
  if (!picture || profile.avatar_url) return
  await db.from('profiles').update({ avatar_url: picture }).eq('id', profile.id).is('avatar_url', null)
}

// A one-time token the browser exchanges for a normal Supabase session (supabase.auth.verifyOtp)
async function oneTimeToken(db, email) {
  const { data, error } = await db.auth.admin.generateLink({ type: 'magiclink', email })
  if (error || !data?.properties?.hashed_token) {
    if (error && isNetworkError(error)) throw new HttpError(503, NETWORK_MESSAGE)
    throw new HttpError(500, FAILED)
  }
  return data.properties.hashed_token
}

// ── Steps ────────────────────────────────────────────────────

async function signIn(db, body, ctx) {
  const g = await ctx.verify(body?.credential)
  await useTokenOnce(db, body.credential, g.exp)
  const now = new Date().toISOString()

  // 1. This Google account is already linked: sign in to that account (its email may differ, or have changed)
  const linked = await identityBySub(db, g.sub)
  if (linked) {
    const profile = await profileById(db, linked.user_id)
    if (!profile) throw new HttpError(500, FAILED)
    assertAllowed(profile)
    await db
      .from('google_identities')
      .update({ google_email: g.email, email_verified: true, picture_url: g.picture, last_login_at: now })
      .eq('user_id', profile.id)
    await keepPicture(db, profile, g.picture)
    return { status: 'signed_in', tokenHash: await oneTimeToken(db, profile.email) }
  }

  // 2. The email already has a Renta account: never merged automatically. They log in with its password first.
  const existing = await profileByEmail(db, g.email)
  if (existing) {
    assertAllowed(existing)
    if (existing.must_change_password) {
      throw new HttpError(409, 'Your account is not set up yet. Log in with your email first and create your password. After that you can use Google.')
    }
    if (await identityOf(db, existing.id)) {
      throw new HttpError(409, 'Your Renta account is linked to a different Google account. Use that one, or log in with your email and password.')
    }
    return { status: 'link_required', email: existing.email, ticket: makeTicket(g, ctx.secret) }
  }

  // 3. New: a tenant account (landlords are registered by the main admin), no password. The name comes from Google.
  await hourlyAccounts(db)
  const created = await db.auth.admin.createUser({
    email: g.email,
    email_confirm: true, // Google has verified it
    user_metadata: { full_name: g.name || nameFromEmail(g.email) },
  })
  if (created.error) {
    if (isNetworkError(created.error)) throw new HttpError(503, NETWORK_MESSAGE)
    if (/already|registered|exists/i.test(created.error.message)) {
      throw new HttpError(409, 'An account with this email already exists. Log in with your email and password.')
    }
    throw new HttpError(500, FAILED)
  }
  const userId = created.data.user.id
  const { error: linkError } = await db.from('google_identities').insert({
    user_id: userId,
    google_sub: g.sub,
    google_email: g.email,
    email_verified: true,
    picture_url: g.picture,
    linked_at: now,
    last_login_at: now,
  })
  if (linkError) {
    // Never leave behind the half-made account this request just created (and nothing else)
    await db.auth.admin.deleteUser(userId)
    if (linkError.code === '23505') throw new HttpError(409, 'This Google account was just linked to another Renta account. Please try again.')
    throw dbError(linkError)
  }
  await db.from('profiles').update({ auth_provider: 'google', avatar_url: g.picture }).eq('id', userId)
  return { status: 'created', tokenHash: await oneTimeToken(db, g.email) }
}

// A room's QR code, and the room already has a tenant with an account (RoomSignInView): Continue with Google opens it
// only for that tenant, the same rule as the password sign-in on that page (server/room.js enterRoom).
//   · This Google account is linked to the tenant → signed in to their account.
//   · Linked to nobody, but Google's (verified) email is the tenant's → 'link_required', as at the normal login: they
//     type their password once on the same page, then Google is linked to their account (never merged by email alone).
//   · Any other Google account → refused, and nobody is signed in. The answer says only "not the tenant".
//   · 'changed': the code is wrong (counted against the connection) or nobody with an account lives there any more.
// No per-room lock here (unlike passwords): a Google sign-in can't be guessed, and a stranger's own Google account
// must never be able to lock the tenant out.
async function roomSignIn(db, body, ip, ctx) {
  const g = await ctx.verify(body?.credential)
  await useTokenOnce(db, body.credential, g.exp)
  const room = await tenantOfRoom(db, body?.code, ip)
  if (!room) return { status: 'changed' }

  const linked = await identityBySub(db, g.sub)
  if (linked && linked.user_id !== room.userId) throw new HttpError(403, NOT_THE_TENANT)
  const profile = await profileById(db, room.userId)
  if (!profile) throw new HttpError(500, FAILED)
  if (!linked && normal(profile.email) !== g.email) throw new HttpError(403, NOT_THE_TENANT)

  // From here on it is the tenant themself
  assertAllowed(profile)
  if (linked) {
    await db
      .from('google_identities')
      .update({ google_email: g.email, email_verified: true, picture_url: g.picture, last_login_at: new Date().toISOString() })
      .eq('user_id', profile.id)
    await keepPicture(db, profile, g.picture)
    return { status: 'signed_in', tokenHash: await oneTimeToken(db, profile.email) }
  }
  if (profile.must_change_password) {
    throw new HttpError(409, 'Your account is not set up yet. Log in with your email first and create your password. After that you can use Google.')
  }
  if (await identityOf(db, profile.id)) {
    throw new HttpError(409, 'Your Renta account is linked to a different Google account. Use that one, or sign in with your email and password.')
  }
  return { status: 'link_required', email: profile.email, ticket: makeTicket(g, ctx.secret) }
}

// Signed in already (just logged in with the password, or from Settings): link Google to THIS account.
async function link(db, user, body, ctx) {
  let g
  if (body?.ticket) g = readTicket(body.ticket, ctx.secret)
  else {
    g = await ctx.verify(body?.credential)
    await useTokenOnce(db, body.credential, g.exp)
  }
  const profile = await profileById(db, user.id)
  if (!profile) throw new HttpError(401, 'Session expired. Please sign in again.')
  assertAllowed(profile)
  // One email, one person: the Google account must have the same email as the Renta account
  if (normal(profile.email) !== g.email) {
    throw new HttpError(403, `That Google account (${g.email}) is not the one for this Renta account. Choose the Google account with ${profile.email}.`)
  }
  const bySub = await identityBySub(db, g.sub)
  if (bySub && bySub.user_id !== user.id) throw new HttpError(409, 'This Google account is already linked to another Renta account.')
  if (!bySub) {
    if (await identityOf(db, user.id)) {
      throw new HttpError(409, 'Your account is already linked to a different Google account. Unlink it first (Settings → Account).')
    }
    const { error } = await db.from('google_identities').insert({
      user_id: user.id,
      google_sub: g.sub,
      google_email: g.email,
      email_verified: true,
      picture_url: g.picture,
    })
    if (error?.code === '23505') throw new HttpError(409, 'This Google account is already linked to another Renta account.')
    check(error)
  }
  await keepPicture(db, profile, g.picture)
  return { ok: true, email: g.email }
}

// A tenant whose landlord gave them app access, on their first sign-in (CompleteAccountView): "Continue with Google"
// fills in their email. Nothing is changed here. The same checks as finishing the account (admin.js
// completeTenantAccount) and linking (link above) run now, so the person hears about a problem before typing a
// password: the email and the Google account must not belong to another Renta account.
async function capture(db, user, profile, body, ctx) {
  if (!profile) throw new HttpError(401, 'Session expired. Please sign in again.')
  assertAllowed(profile)
  if (profile.role !== 'tenant' || !profile.must_change_password) throw new HttpError(400, 'Your account is already set up.')
  const g = await ctx.verify(body?.credential)
  await useTokenOnce(db, body.credential, g.exp)
  const owner = await profileByEmail(db, g.email)
  if (owner && owner.id !== user.id) {
    throw new HttpError(409, `${g.email} is already used by another Renta account. Choose a different Google account, or type another email.`)
  }
  const bySub = await identityBySub(db, g.sub)
  if (bySub && bySub.user_id !== user.id) {
    throw new HttpError(409, 'This Google account is already linked to another Renta account. Choose a different one, or type your email.')
  }
  return { email: g.email, ticket: makeTicket(g, ctx.secret) }
}

async function unlink(db, user) {
  const { data: methods, error } = await db.rpc('sign_in_methods', { p_user: user.id })
  check(error)
  if (!methods?.google) return { ok: true }
  if (!methods.password) {
    throw new HttpError(409, 'Google is the only way into this account right now. Set a password first (Settings → Change password), then you can unlink Google.')
  }
  const { error: delError } = await db.from('google_identities').delete().eq('user_id', user.id)
  check(delError)
  return { ok: true }
}

// ── Entry point for Express and Netlify ──────────────────────
// req: { body, authorization, origin, ip, env?, verify? (tests only) }
export async function googleAuth(db, step, req) {
  const env = req.env ?? process.env
  try {
    checkOrigin(req.origin, env)
    const clientId = googleClientId(env)
    if (!clientId && step !== 'unlink') throw new HttpError(503, 'Google sign-in is not set up yet. Use your email for now.')
    const secret = env.GOOGLE_LINK_SECRET || env.SUPABASE_SERVICE_ROLE_KEY
    if (!secret) throw new HttpError(503, 'Google sign-in is not set up yet. Use your email for now.')
    const ctx = { secret, verify: req.verify ?? ((credential) => verifyCredential(credential, clientId)) }

    if (step === 'sign-in') {
      await rateLimit(db, req.ip)
      return await signIn(db, req.body, ctx)
    }
    if (step === 'room') {
      await rateLimit(db, req.ip)
      return await roomSignIn(db, req.body, req.ip, ctx)
    }
    if (step === 'link' || step === 'unlink' || step === 'capture') {
      const { user, profile } = await requireUserProfile(db, req.authorization)
      if (step === 'unlink') return await unlink(db, user)
      await rateLimit(db, req.ip)
      if (step === 'capture') return await capture(db, user, profile, req.body, ctx)
      return await link(db, user, req.body, ctx)
    }
    throw new HttpError(404, 'Not found')
  } catch (e) {
    if (e instanceof HttpError) throw e
    if (isNetworkError(e)) throw new HttpError(503, NETWORK_MESSAGE)
    console.error('[google sign-in]', e?.message ?? 'unknown error') // never the token
    throw new HttpError(500, FAILED)
  }
}
