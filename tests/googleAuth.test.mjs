// Continue with Google (server/googleAuth.js). No network and no real Google account: tokens are signed here with a
// throwaway RSA key that a test-only Google client trusts, so the real google-auth-library signature check runs.
import test from 'node:test'
import assert from 'node:assert/strict'
import { generateKeyPairSync, createSign } from 'node:crypto'
import { OAuth2Client } from 'google-auth-library'
import { googleAuth, verifyCredential, checkPayload, checkOrigin, makeTicket, readTicket } from '../server/googleAuth.js'

const CLIENT_ID = 'test-client.apps.googleusercontent.com'
const ORIGIN = 'https://rentaug.store'
const ENV = { GOOGLE_CLIENT_ID: CLIENT_ID, SUPABASE_SERVICE_ROLE_KEY: 'test-secret' }
const now = () => Math.floor(Date.now() / 1000)

// ── A test "Google": its own key pair ──
const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 })
const PEM = publicKey.export({ type: 'spki', format: 'pem' })
const b64 = (v) => Buffer.from(JSON.stringify(v)).toString('base64url')
function sign(claims, key = privateKey) {
  const data = `${b64({ alg: 'RS256', kid: 'test', typ: 'JWT' })}.${b64(claims)}`
  const sig = createSign('RSA-SHA256').update(data).sign(key).toString('base64url')
  return `${data}.${sig}`
}
const claims = (over = {}) => ({
  iss: 'https://accounts.google.com',
  aud: CLIENT_ID,
  sub: '1098765432101234567',
  email: 'Amina.Nakato@gmail.com',
  email_verified: true,
  name: 'Amina Nakato',
  picture: 'https://lh3.googleusercontent.com/a/abc',
  iat: now() - 10,
  exp: now() + 3600,
  jti: Math.random().toString(36).slice(2),
  ...over,
})
class TestGoogle extends OAuth2Client {
  async getFederatedSignonCertsAsync() {
    return { certs: { test: PEM }, format: 'PEM' }
  }
}
const testVerify = (credential) => verifyCredential(credential, CLIENT_ID, new TestGoogle())

// ── An in-memory stand-in for the Supabase service client (only what googleAuth.js uses) ──
function fakeDb({ profiles = [], identities = [], passwords = [] } = {}) {
  const old = new Date(Date.now() - 86_400_000).toISOString()
  const tables = {
    profiles: profiles.map((p) => ({ role: 'tenant', active: true, must_change_password: false, avatar_url: null, created_at: old, ...p })),
    google_identities: identities.map((i) => ({ ...i })),
    google_token_uses: [],
    login_failures: [],
  }
  const created = []
  const deleted = []
  const tokens = {} // access token → user
  let n = 0
  function from(name) {
    let op = 'select'
    let payload = null
    let head = false
    let single = false
    let limit = null
    let orderBy = null
    const filters = []
    const run = () => {
      const rows = (tables[name] ??= [])
      const match = (r) => filters.every((f) => f(r))
      if (op === 'insert') {
        for (const v of [payload].flat()) {
          const dup =
            (name === 'google_identities' && rows.some((r) => r.google_sub === v.google_sub || r.user_id === v.user_id)) ||
            (name === 'google_token_uses' && rows.some((r) => r.token_hash === v.token_hash))
          if (dup) return { error: { code: '23505', message: 'duplicate key value' } }
          rows.push({ ...v })
        }
        return { error: null }
      }
      if (op === 'upsert') {
        const i = rows.findIndex((r) => r.key === payload.key)
        if (i >= 0) rows[i] = { ...payload }
        else rows.push({ ...payload })
        return { error: null }
      }
      if (op === 'update') {
        rows.filter(match).forEach((r) => Object.assign(r, payload))
        return { error: null }
      }
      if (op === 'delete') {
        tables[name] = rows.filter((r) => !match(r))
        return { error: null }
      }
      let found = rows.filter(match)
      if (head) return { count: found.length, error: null }
      if (orderBy) found = [...found].sort((a, b) => String(a[orderBy]).localeCompare(String(b[orderBy])))
      if (limit) found = found.slice(0, limit)
      return single ? { data: found[0] ?? null, error: null } : { data: found, error: null }
    }
    const b = {
      select: (_c, o) => ((head = Boolean(o?.head)), b),
      insert: (v) => ((op = 'insert'), (payload = v), b),
      update: (v) => ((op = 'update'), (payload = v), b),
      upsert: (v) => ((op = 'upsert'), (payload = v), b),
      delete: () => ((op = 'delete'), b),
      eq: (c, v) => (filters.push((r) => r[c] === v), b),
      is: (c, v) => (filters.push((r) => (r[c] ?? null) === v), b),
      ilike: (c, v) => {
        const want = v.replace(/\\(.)/g, '$1').toLowerCase()
        filters.push((r) => String(r[c] ?? '').toLowerCase() === want)
        return b
      },
      like: (c, v) => (filters.push((r) => String(r[c] ?? '').startsWith(v.replace(/%$/, ''))), b),
      lt: (c, v) => (filters.push((r) => r[c] < v), b),
      gte: (c, v) => (filters.push((r) => r[c] >= v), b),
      limit: (x) => ((limit = x), b),
      order: (c) => ((orderBy = c), b),
      maybeSingle: () => ((single = true), b),
      then: (resolve, reject) => {
        try {
          resolve(run())
        } catch (e) {
          reject(e)
        }
      },
    }
    return b
  }
  const db = {
    tables,
    created,
    deleted,
    from,
    signInAs(userId) {
      const token = `access-${userId}`
      tokens[token] = { id: userId }
      return `Bearer ${token}`
    },
    rpc: async (fn, { p_user }) => {
      assert.equal(fn, 'sign_in_methods')
      const g = tables.google_identities.find((i) => i.user_id === p_user)
      return { data: { password: passwords.includes(p_user), google: g ? { email: g.google_email } : null }, error: null }
    },
    auth: {
      getUser: async (token) => (tokens[token] ? { data: { user: tokens[token] }, error: null } : { data: { user: null }, error: { message: 'invalid JWT' } }),
      admin: {
        createUser: async ({ email, password, user_metadata }) => {
          const id = `new-${++n}`
          created.push({ id, email, password, user_metadata })
          tables.profiles.push({ id, email, full_name: user_metadata.full_name, role: 'tenant', active: true, must_change_password: false, avatar_url: null, auth_provider: 'email', created_at: new Date().toISOString() })
          return { data: { user: { id } }, error: null }
        },
        generateLink: async ({ type, email }) => ({ data: { properties: { hashed_token: `${type}:${email}` } }, error: null }),
        deleteUser: async (id) => {
          deleted.push(id)
          tables.profiles = tables.profiles.filter((p) => p.id !== id)
          return { error: null }
        },
      },
    },
  }
  return db
}
const call = (db, step, req = {}) => googleAuth(db, step, { origin: ORIGIN, ip: '203.0.113.7', env: ENV, verify: testVerify, ...req })

// ── The token itself ──

test('google: a properly signed token is accepted and only the needed fields are kept', async () => {
  const g = await testVerify(sign(claims()))
  assert.equal(g.sub, '1098765432101234567')
  assert.equal(g.email, 'amina.nakato@gmail.com') // lower case
  assert.equal(g.name, 'Amina Nakato')
  assert.equal(g.picture, 'https://lh3.googleusercontent.com/a/abc')
})

test('google: forged, expired, wrong-audience, wrong-issuer and unverified tokens are refused', async () => {
  const other = generateKeyPairSync('rsa', { modulusLength: 2048 }).privateKey
  await assert.rejects(testVerify(sign(claims(), other)), { status: 401 }) // not signed by "Google"
  await assert.rejects(testVerify(sign(claims({ exp: now() - 3600, iat: now() - 7200 }))), { status: 401 })
  await assert.rejects(testVerify(sign(claims({ aud: 'someone-else.apps.googleusercontent.com' }))), { status: 401 })
  await assert.rejects(testVerify(sign(claims({ iss: 'https://evil.example.com' }))), { status: 401 })
  await assert.rejects(testVerify(sign(claims({ email_verified: false }))), { status: 403 })
  await assert.rejects(testVerify('not-a-token'), { status: 400 })
  await assert.rejects(verifyCredential(sign(claims()), ''), { status: 503 }) // not set up
})

test('google: only Google\'s two issuers pass (the library also allows "googleapis.com"; we do not)', async () => {
  await assert.rejects(testVerify(sign(claims({ iss: 'googleapis.com' }))), { status: 401 })
  assert.equal((await testVerify(sign(claims({ iss: 'accounts.google.com' })))).sub, '1098765432101234567')
  assert.throws(() => checkPayload(claims({ sub: '' }), CLIENT_ID), { status: 401 })
  assert.equal(checkPayload(claims({ picture: 'http://lh3.googleusercontent.com/x' }), CLIENT_ID).picture, null) // https only
  assert.equal(checkPayload(claims({ picture: 'https://evil.example.com/x.png' }), CLIENT_ID).picture, null)
})

test('google: the error never contains the token', async () => {
  const token = sign(claims({ aud: 'wrong' }))
  await assert.rejects(testVerify(token), (e) => !String(e.message).includes(token.split('.')[1]))
})

test('google: only this website may ask', async () => {
  assert.doesNotThrow(() => checkOrigin('https://rentaug.store', {}))
  assert.doesNotThrow(() => checkOrigin('http://localhost:5173', {}))
  assert.throws(() => checkOrigin('https://evil.example.com', {}), { status: 403 })
  assert.throws(() => checkOrigin(undefined, {}), { status: 403 })
  await assert.rejects(call(fakeDb(), 'sign-in', { origin: 'https://evil.example.com', body: { credential: sign(claims()) } }), { status: 403 })
})

// ── Accounts ──

test('google: a new Google user gets a new tenant account with no password, named from Google', async () => {
  const db = fakeDb()
  const res = await call(db, 'sign-in', { body: { credential: sign(claims()) } })
  assert.equal(res.status, 'created')
  assert.equal(res.tokenHash, 'magiclink:amina.nakato@gmail.com')
  assert.equal(db.created.length, 1)
  assert.equal(db.created[0].password, undefined)
  assert.equal(db.created[0].user_metadata.full_name, 'Amina Nakato')
  const profile = db.tables.profiles[0]
  assert.equal(profile.role, 'tenant')
  assert.equal(profile.auth_provider, 'google')
  assert.equal(db.tables.google_identities[0].google_sub, '1098765432101234567')
})

test('google: signing in again finds the same account by Google id: no duplicate', async () => {
  const db = fakeDb()
  await call(db, 'sign-in', { body: { credential: sign(claims()) } })
  const again = await call(db, 'sign-in', { body: { credential: sign(claims({ email: 'new.address@gmail.com' })) } }) // email changed at Google
  assert.equal(again.status, 'signed_in')
  assert.equal(again.tokenHash, 'magiclink:amina.nakato@gmail.com') // still the same Renta account
  assert.equal(db.created.length, 1)
  assert.equal(db.tables.profiles.length, 1)
})

test('google: the same token can not be used twice', async () => {
  const db = fakeDb()
  const credential = sign(claims())
  await call(db, 'sign-in', { body: { credential } })
  await assert.rejects(call(db, 'sign-in', { body: { credential } }), { status: 401 })
})

test('google: an existing email/password account is NOT merged: password login first, then linked', async () => {
  const db = fakeDb({ profiles: [{ id: 'amina', email: 'amina.nakato@gmail.com', full_name: 'Amina N. (edited)' }], passwords: ['amina'] })
  const res = await call(db, 'sign-in', { body: { credential: sign(claims()) } })
  assert.equal(res.status, 'link_required')
  assert.equal(res.tokenHash, undefined) // no session without the password
  assert.equal(db.created.length, 0)
  assert.equal(db.tables.google_identities.length, 0)

  // Without logging in, the ticket is useless
  await assert.rejects(call(db, 'link', { body: { ticket: res.ticket } }), { status: 401 })
  // Logged in to a DIFFERENT account: refused
  db.tables.profiles.push({ id: 'other', email: 'other@gmail.com', role: 'tenant', active: true })
  await assert.rejects(call(db, 'link', { body: { ticket: res.ticket }, authorization: db.signInAs('other') }), { status: 403 })
  // Logged in to that account with its password: linked
  const linked = await call(db, 'link', { body: { ticket: res.ticket }, authorization: db.signInAs('amina') })
  assert.equal(linked.ok, true)
  assert.equal(db.tables.google_identities[0].user_id, 'amina')
  const amina = db.tables.profiles.find((p) => p.id === 'amina')
  assert.equal(amina.full_name, 'Amina N. (edited)') // name never overwritten
  assert.equal(amina.avatar_url, 'https://lh3.googleusercontent.com/a/abc') // empty picture filled once

  // Next time: straight in
  const next = await call(db, 'sign-in', { body: { credential: sign(claims()) } })
  assert.equal(next.status, 'signed_in')
})

test('google: a picture the person already has is never replaced', async () => {
  const db = fakeDb({ profiles: [{ id: 'amina', email: 'amina.nakato@gmail.com', avatar_url: 'https://x.supabase.co/me.png' }], identities: [{ user_id: 'amina', google_sub: '1098765432101234567', google_email: 'amina.nakato@gmail.com' }] })
  await call(db, 'sign-in', { body: { credential: sign(claims()) } })
  assert.equal(db.tables.profiles[0].avatar_url, 'https://x.supabase.co/me.png')
})

test('google: a tampered or expired link ticket is refused', () => {
  const g = { sub: '1', email: 'a@gmail.com' }
  const t = makeTicket(g, 'secret')
  assert.equal(readTicket(t, 'secret').email, 'a@gmail.com')
  const [data, mac] = t.split('.')
  const forged = Buffer.from(JSON.stringify({ v: 1, sub: '1', email: 'victim@gmail.com', exp: Date.now() + 60_000 })).toString('base64url')
  assert.throws(() => readTicket(`${forged}.${mac}`, 'secret'), { status: 400 })
  assert.throws(() => readTicket(`${data}.${mac}`, 'other-secret'), { status: 400 })
  assert.throws(() => readTicket(makeTicket(g, 'secret', Date.now() - 11 * 60_000), 'secret'), { status: 400 })
})

test('google: the main admin, suspended accounts and unfinished first sign-ins are refused', async () => {
  const admin = fakeDb({ profiles: [{ id: 'boss', email: 'amina.nakato@gmail.com', role: 'superadmin' }] })
  await assert.rejects(call(admin, 'sign-in', { body: { credential: sign(claims()) } }), { status: 403 })
  const suspended = fakeDb({ profiles: [{ id: 'l1', email: 'amina.nakato@gmail.com', role: 'landlord', active: false }] })
  await assert.rejects(call(suspended, 'sign-in', { body: { credential: sign(claims()) } }), { status: 403 })
  const firstTime = fakeDb({ profiles: [{ id: 'l2', email: 'amina.nakato@gmail.com', role: 'landlord', must_change_password: true }] })
  await assert.rejects(call(firstTime, 'sign-in', { body: { credential: sign(claims()) } }), { status: 409 })
  for (const db of [admin, suspended, firstTime]) assert.equal(db.created.length, 0)
})

test('google: one Google account can not be linked to two Renta accounts', async () => {
  const db = fakeDb({
    profiles: [
      { id: 'a', email: 'amina.nakato@gmail.com' },
      { id: 'b', email: 'amina.nakato@gmail.com.other' },
    ],
    identities: [{ user_id: 'b', google_sub: '1098765432101234567', google_email: 'amina.nakato@gmail.com' }],
  })
  await assert.rejects(call(db, 'link', { body: { credential: sign(claims()) }, authorization: db.signInAs('a') }), { status: 409 })
})

// ── A tenant finishing the account their landlord set up: "Continue with Google" gives the email ──
const STAND_IN = 'tenant-t1@phone-signin.example.com'

test('google: a tenant finishing their account gets their Google email; nothing changes until it is finished', async () => {
  const db = fakeDb({ profiles: [{ id: 'mia', email: STAND_IN, must_change_password: true }] })
  const authorization = db.signInAs('mia')
  const res = await call(db, 'capture', { body: { credential: sign(claims()) }, authorization })
  assert.equal(res.email, 'amina.nakato@gmail.com')
  assert.equal(typeof res.ticket, 'string')
  assert.equal(db.tables.google_identities.length, 0) // not linked yet
  assert.equal(db.created.length, 0)
  assert.equal(db.tables.profiles[0].email, STAND_IN) // nothing saved

  // Finished with that email and a password (admin.js completeTenantAccount), then Google is linked with the ticket
  Object.assign(db.tables.profiles[0], { email: 'amina.nakato@gmail.com', must_change_password: false })
  assert.equal((await call(db, 'link', { body: { ticket: res.ticket }, authorization })).ok, true)
  assert.equal(db.tables.google_identities[0].user_id, 'mia')
  // From then on, Continue with Google goes straight into that account
  const next = await call(db, 'sign-in', { body: { credential: sign(claims()) } })
  assert.equal(next.status, 'signed_in')
  assert.equal(next.tokenHash, 'magiclink:amina.nakato@gmail.com')
})

test('google: the ticket from that step links only the account finished with the same email', async () => {
  const db = fakeDb({ profiles: [{ id: 'mia', email: STAND_IN, must_change_password: true }] })
  const authorization = db.signInAs('mia')
  const { ticket } = await call(db, 'capture', { body: { credential: sign(claims()) }, authorization })
  Object.assign(db.tables.profiles[0], { email: 'typed.another@gmail.com', must_change_password: false }) // typed a different one
  await assert.rejects(call(db, 'link', { body: { ticket }, authorization }), { status: 403 })
  assert.equal(db.tables.google_identities.length, 0)
})

test('google: that step refuses an email or Google account of someone else, finished accounts, and strangers', async () => {
  const me = { id: 'mia', email: STAND_IN, must_change_password: true }
  const taken = fakeDb({ profiles: [me, { id: 'amina', email: 'amina.nakato@gmail.com' }] })
  await assert.rejects(call(taken, 'capture', { body: { credential: sign(claims()) }, authorization: taken.signInAs('mia') }), { status: 409 })

  const linkedElsewhere = fakeDb({
    profiles: [me, { id: 'b', email: 'other@gmail.com' }],
    identities: [{ user_id: 'b', google_sub: '1098765432101234567', google_email: 'other@gmail.com' }],
  })
  await assert.rejects(call(linkedElsewhere, 'capture', { body: { credential: sign(claims()) }, authorization: linkedElsewhere.signInAs('mia') }), { status: 409 })

  const finished = fakeDb({ profiles: [{ id: 'mia', email: 'mia@gmail.com' }] })
  await assert.rejects(call(finished, 'capture', { body: { credential: sign(claims()) }, authorization: finished.signInAs('mia') }), { status: 400 })
  const landlord = fakeDb({ profiles: [{ ...me, role: 'landlord' }] })
  await assert.rejects(call(landlord, 'capture', { body: { credential: sign(claims()) }, authorization: landlord.signInAs('mia') }), { status: 400 })

  await assert.rejects(call(fakeDb(), 'capture', { body: { credential: sign(claims()) } }), { status: 401 }) // not signed in
  for (const db of [taken, linkedElsewhere, finished, landlord]) assert.equal(db.tables.google_identities.length, db === linkedElsewhere ? 1 : 0)
})

test('google: unlinking needs a password on the account, so nobody is locked out', async () => {
  const id = { user_id: 'g', google_sub: '1098765432101234567', google_email: 'amina.nakato@gmail.com' }
  const googleOnly = fakeDb({ profiles: [{ id: 'g', email: 'amina.nakato@gmail.com' }], identities: [id] })
  await assert.rejects(call(googleOnly, 'unlink', { authorization: googleOnly.signInAs('g') }), { status: 409 })
  assert.equal(googleOnly.tables.google_identities.length, 1)
  const both = fakeDb({ profiles: [{ id: 'g', email: 'amina.nakato@gmail.com' }], identities: [id], passwords: ['g'] })
  assert.deepEqual(await call(both, 'unlink', { authorization: both.signInAs('g') }), { ok: true })
  assert.equal(both.tables.google_identities.length, 0)
})

test('google: too many tries from one connection are slowed down', async () => {
  const db = fakeDb()
  for (let i = 0; i < 20; i++) await assert.rejects(call(db, 'sign-in', { body: { credential: 'bad' } }), { status: 400 })
  await assert.rejects(call(db, 'sign-in', { body: { credential: 'bad' } }), { status: 429 })
  // Another connection is not affected
  await assert.rejects(call(db, 'sign-in', { ip: '198.51.100.9', body: { credential: 'bad' } }), { status: 400 })
})

// ── A room's sign-in page (RoomSignInView): only the tenant who lives there ──
const ROOM = '48213907'
const AMINA_GOOGLE = { user_id: 'amina', google_sub: '1098765432101234567', google_email: 'amina.nakato@gmail.com' }
const BRIAN_SUB = '2223334445556667778'
// Amina lives in the room with code ROOM; Brian is another tenant; John is the landlord
function roomDb({ identities = [], amina = {}, landlord = {}, livesThere = 'amina' } = {}) {
  const db = fakeDb({
    profiles: [
      { id: 'john', email: 'john@gmail.com', role: 'landlord', ...landlord },
      { id: 'amina', email: 'amina.nakato@gmail.com', ...amina },
      { id: 'brian', email: 'brian@gmail.com' },
    ],
    identities,
  })
  db.tables.properties = [{ id: 'p1', landlord_id: 'john', name: 'Room 3', room_code: ROOM, rental_id: null, location: '', type: 'Room', rent: 300000 }]
  db.tables.tenants = [{ property_id: 'p1', user_id: livesThere, created_at: '2026-01-01T00:00:00Z' }]
  return db
}
const room = (db, over = {}, req = {}) => call(db, 'room', { body: { code: ROOM, credential: sign(claims(over)) }, ...req })
const roomIpFails = (db) => db.tables.login_failures.filter((r) => r.key.startsWith('room-ip:')).reduce((n, r) => n + r.fails, 0)

test('google room: the tenant who lives there, with their linked Google account, is signed in', async () => {
  const db = roomDb({ identities: [AMINA_GOOGLE] })
  const res = await room(db)
  assert.equal(res.status, 'signed_in')
  assert.equal(res.tokenHash, 'magiclink:amina.nakato@gmail.com')
  assert.equal(db.created.length, 0) // never a new account from here
  assert.ok(db.tables.google_identities[0].last_login_at)
  // Google's email changed since: still found by Google's id
  assert.equal((await room(db, { email: 'amina.new@gmail.com' })).status, 'signed_in')
})

test('google room: the tenant\'s own email but Google not linked yet → their password first, then it is linked', async () => {
  const db = roomDb()
  const res = await room(db)
  assert.equal(res.status, 'link_required')
  assert.equal(res.email, 'amina.nakato@gmail.com')
  assert.equal(res.tokenHash, undefined) // no session without the password
  assert.equal(db.tables.google_identities.length, 0)
  // After the password sign-in on the same page, the ticket links Google to her account
  assert.equal((await call(db, 'link', { body: { ticket: res.ticket }, authorization: db.signInAs('amina') })).ok, true)
  assert.equal(db.tables.google_identities[0].user_id, 'amina')
  assert.equal((await room(db)).status, 'signed_in') // next time Google alone is enough
})

test('google room: any other Google account is refused and nobody is signed in', async () => {
  const notHer = /not the account of this room's tenant/
  // Brian's own Google account, linked to his Renta account
  const linkedElsewhere = roomDb({ identities: [AMINA_GOOGLE, { user_id: 'brian', google_sub: BRIAN_SUB, google_email: 'brian@gmail.com' }] })
  await assert.rejects(room(linkedElsewhere, { sub: BRIAN_SUB, email: 'brian@gmail.com' }), (e) => e.status === 403 && notHer.test(e.message))
  // A Google account nobody has linked, with another email
  const stranger = roomDb()
  await assert.rejects(room(stranger, { sub: '999', email: 'someone@gmail.com' }), (e) => e.status === 403 && notHer.test(e.message))
  // A Google account linked to nobody that says it is Amina's address only if Google verified it (checked in checkPayload)
  await assert.rejects(room(stranger, { sub: '998', email: 'amina.nakato@gmail.com', email_verified: false }), { status: 403 })
  for (const db of [linkedElsewhere, stranger]) {
    assert.equal(db.created.length, 0)
    assert.equal(db.tables.google_identities.length, db === linkedElsewhere ? 2 : 0) // nothing linked
  }
  // The refusal never names the tenant
  await assert.rejects(room(roomDb(), { sub: '997', email: 'x@gmail.com' }), (e) => !/amina/i.test(e.message))
})

test('google room: strangers\' Google tries never lock the tenant out', async () => {
  const db = roomDb({ identities: [AMINA_GOOGLE] })
  for (let i = 0; i < 8; i++) await assert.rejects(room(db, { sub: `90${i}`, email: `someone${i}@gmail.com` }), { status: 403 })
  assert.equal((await room(db)).status, 'signed_in')
})

test('google room: a wrong code counts against the connection; a room nobody with an account lives in → changed', async () => {
  const db = roomDb({ identities: [AMINA_GOOGLE] })
  assert.deepEqual(await call(db, 'room', { body: { code: '11112222', credential: sign(claims()) } }), { status: 'changed' })
  assert.deepEqual(await call(db, 'room', { body: { code: 'abc', credential: sign(claims()) } }), { status: 'changed' })
  assert.equal(roomIpFails(db), 2)
  assert.deepEqual(await room(roomDb({ identities: [AMINA_GOOGLE], livesThere: null })), { status: 'changed' }) // reserved, no account
  assert.deepEqual(await room(roomDb({ identities: [AMINA_GOOGLE], landlord: { active: false } })), { status: 'changed' })
})

test('google room: a suspended tenant, an account not set up yet, or one linked to another Google account', async () => {
  await assert.rejects(room(roomDb({ identities: [AMINA_GOOGLE], amina: { active: false } })), { status: 403, message: /suspended/ })
  await assert.rejects(room(roomDb({ amina: { must_change_password: true } })), { status: 409, message: /not set up yet/ })
  const otherGoogle = roomDb({ identities: [{ ...AMINA_GOOGLE, google_sub: '5555' }] })
  await assert.rejects(room(otherGoogle), { status: 409, message: /different Google account/ })
})

test('google room: only this website may ask, each Google token works once, and a missing token is refused', async () => {
  const db = roomDb({ identities: [AMINA_GOOGLE] })
  await assert.rejects(room(db, {}, { origin: 'https://evil.example.com' }), { status: 403 })
  const credential = sign(claims())
  assert.equal((await call(db, 'room', { body: { code: ROOM, credential } })).status, 'signed_in')
  await assert.rejects(call(db, 'room', { body: { code: ROOM, credential } }), { status: 401 })
  await assert.rejects(call(db, 'room', { body: { code: ROOM } }), { status: 400 })
})

test('google: not set up (no client ID) gives a friendly answer, not a crash', async () => {
  await assert.rejects(call(fakeDb(), 'sign-in', { env: { SUPABASE_SERVICE_ROLE_KEY: 'x' }, body: { credential: sign(claims()) } }), {
    status: 503,
    message: /not set up/,
  })
})
