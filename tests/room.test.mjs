import test from 'node:test'
import assert from 'node:assert/strict'
import { openRoom, enterRoom, maskEmail } from '../server/room.js'
import { codeFromScan, cleanRoomCode, isRoomCode, formatRoomCode, claimProblem } from '../src/lib/roomCode.js'

const CODE = '48213907'

// A small stand-in for the database
function fakeDb({ tenant = null, landlordActive = true, users = {}, tokens = {} } = {}) {
  const tables = {
    properties: [{ id: 'p1', landlord_id: 'l1', name: 'Room 3', location: 'Kira', type: 'Room', rent: 300000, rental_id: 'r1', room_code: CODE }],
    rentals: [{ id: 'r1', name: 'Kira Rentals', location: 'Kira, Wakiso' }],
    profiles: [{ id: 'l1', full_name: 'John Mukasa', role: 'landlord', active: landlordActive }],
    tenants: tenant ? [{ property_id: 'p1', created_at: '2026-01-01', ...tenant }] : [],
    login_failures: [],
    room_stickers: [{ code: '55500001', retired_at: null }, { code: '55500002', retired_at: '2026-12-01T00:00:00Z' }],
    room_codes_retired: [{ code: '55500003' }],
  }
  const query = (t) => {
    let rows = tables[t]
    const q = {
      eq: (c, v) => ((rows = rows.filter((r) => r[c] === v)), q),
      order: () => q,
      limit: () => q,
      maybeSingle: async () => ({ data: rows[0] ?? null, error: null }),
    }
    return q
  }
  return {
    tables,
    from: (t) => ({
      select: () => query(t),
      upsert: async (row) => {
        const i = tables[t].findIndex((r) => r.key === row.key)
        if (i >= 0) tables[t][i] = row
        else tables[t].push(row)
        return { error: null }
      },
      delete: () => ({
        eq: async (c, v) => {
          tables[t] = tables[t].filter((r) => r[c] !== v)
          return { error: null }
        },
      }),
    }),
    auth: {
      // token → the signed-in user
      getUser: async (token) => (tokens[token] ? { data: { user: { id: tokens[token] } }, error: null } : { data: { user: null }, error: { message: 'bad jwt' } }),
      admin: { getUserById: async (id) => ({ data: { user: users[id] ? { id, email: users[id].email } : null }, error: null }) },
    },
  }
}

// The throwaway client that checks a password: remembers every sign-in it was asked for
function fakeSignIn(users, { banned = false } = {}) {
  const calls = []
  return {
    calls,
    auth: {
      signInWithPassword: async ({ email, password }) => {
        calls.push(email)
        if (banned) return { data: {}, error: { message: 'User is banned' } }
        const id = Object.keys(users).find((k) => users[k].email === email && users[k].password === password)
        if (!id) return { data: {}, error: { message: 'Invalid login credentials' } }
        return { data: { user: { id }, session: { access_token: `at-${id}`, refresh_token: `rt-${id}` } }, error: null }
      },
      signOut: async () => ({ error: null }),
    },
  }
}

const USERS = {
  u1: { email: 'amina@gmail.com', password: 'Secret#123' }, // lives in Room 3
  u2: { email: 'brian@gmail.com', password: 'Other#456' }, // has an account, lives somewhere else
  u3: { email: 'tenant-t3@phone-signin.example.com', password: 'Made#Up#1' }, // signs in with their phone number
}
const takenDb = () => fakeDb({ tenant: { user_id: 'u1' }, users: USERS, tokens: { 'tok-u1': 'u1', 'tok-u2': 'u2' } })
const enter = (db, client, body, ip = 'phone') => enterRoom(db, client, { code: CODE, ...body }, ip, { minMs: 0 })
const NOT_THEIRS = /not the login details of this room's tenant/

test('a free room: its welcome details, and nothing about anyone living anywhere', async () => {
  const res = await openRoom(fakeDb(), { code: CODE }, '1.2.3.4')
  assert.equal(res.status, 'ok')
  assert.deepEqual(res.room, { name: 'Room 3', house: 'Kira Rentals', location: 'Kira', type: 'Room', rent: 300000, landlord: 'John' })
})

test('a room with a registered tenant is taken; one added by the landlord without an account is reserved', async () => {
  assert.equal((await openRoom(fakeDb({ tenant: { user_id: 'u1' } }), { code: CODE }, 'a')).status, 'taken')
  assert.equal((await openRoom(fakeDb({ tenant: { user_id: null } }), { code: CODE }, 'a')).status, 'reserved')
})

test('a suspended landlord’s rooms cannot be opened', async () => {
  assert.equal((await openRoom(fakeDb({ landlordActive: false }), { code: CODE }, 'a')).status, 'invalid')
})

test('wrong codes lock that connection for a while; others are not affected', async () => {
  const db = fakeDb()
  for (let i = 0; i < 11; i++) assert.equal((await openRoom(db, { code: '12345678' }, 'attacker')).status, 'invalid')
  assert.equal((await openRoom(db, { code: '12345678' }, 'attacker')).status, 'locked')
  assert.equal((await openRoom(db, { code: CODE }, 'attacker')).status, 'locked') // even the right code
  assert.equal((await openRoom(db, { code: CODE }, 'someone-else')).status, 'ok')
  assert.ok(db.tables.login_failures.every((r) => !r.key.includes('attacker'))) // only a hash of the address is kept
})

test('a blank QR sticker (no room yet), a replaced one and a deleted one say so, and are not counted as wrong codes', async () => {
  const db = fakeDb()
  assert.deepEqual(await openRoom(db, { code: '55500001' }, 'a'), { status: 'blank' })
  assert.deepEqual(await openRoom(db, { code: '55500002' }, 'a'), { status: 'retired' })
  assert.deepEqual(await openRoom(db, { code: '55500003' }, 'a'), { status: 'retired' })
  assert.equal(db.tables.login_failures.length, 0)
})

test('a taken room tells its own tenant it is theirs, and nobody else', async () => {
  const db = takenDb()
  assert.equal((await openRoom(db, { code: CODE }, 'a', 'Bearer tok-u1')).mine, true)
  assert.equal((await openRoom(db, { code: CODE }, 'a', 'Bearer tok-u2')).mine, undefined)
  assert.equal((await openRoom(db, { code: CODE }, 'a', 'Bearer ')).mine, undefined)
  assert.equal((await openRoom(db, { code: CODE }, 'a', 'Bearer expired')).mine, undefined)
  assert.equal((await openRoom(db, { code: CODE }, 'a')).status, 'taken')
})

test('a taken room says whose account it is, partly hidden; a free room says nothing about anyone', async () => {
  assert.equal((await openRoom(takenDb(), { code: CODE }, 'a')).email, 'am•••••@gmail.com')
  assert.equal('email' in (await openRoom(fakeDb({ users: USERS }), { code: CODE }, 'a')), false) // free
  assert.equal('email' in (await openRoom(fakeDb({ tenant: { user_id: null }, users: USERS }), { code: CODE }, 'a')), false) // reserved
  // No email yet (signs in with their phone number): nothing to show
  assert.equal((await openRoom(fakeDb({ tenant: { user_id: 'u3' }, users: USERS }), { code: CODE }, 'a')).email, null)
})

test('hiding an email: the first letters and the domain, always five dots', () => {
  assert.equal(maskEmail('amina.nakato@gmail.com'), 'am•••••@gmail.com')
  assert.equal(maskEmail(' Amina@Gmail.com '), 'am•••••@gmail.com')
  assert.equal(maskEmail('ab@x.co'), 'a•••••@x.co')
  assert.equal(maskEmail('a@x.co'), 'a•••••@x.co')
  assert.equal(maskEmail('tenant-t3@phone-signin.example.com'), null)
  for (const bad of ['', null, 'no-at-sign', '@gmail.com', 'amina@']) assert.equal(maskEmail(bad), null)
})

test('a taken room: the page shows whose account it is, and its password alone signs the tenant in', async () => {
  const db = takenDb()
  const client = fakeSignIn(USERS)
  assert.deepEqual(await enter(db, client, { password: 'Secret#123' }), { status: 'ok', accessToken: 'at-u1', refreshToken: 'rt-u1' })
  assert.deepEqual(client.calls, ['amina@gmail.com']) // her own account, always
})

test('a taken room: a wrong password is refused, counted, and locks after 5', async () => {
  const db = takenDb()
  const client = fakeSignIn(USERS)
  // Even another account's real password signs nobody in: only the tenant's account is ever tried
  await assert.rejects(enter(db, client, { password: 'Other#456' }), (e) => e.status === 400 && /Incorrect password/.test(e.message))
  for (let i = 0; i < 3; i++) await assert.rejects(enter(db, client, { password: `guess${i}` }), /Incorrect password/)
  await assert.rejects(enter(db, client, { password: 'guess4' }), (e) => e.status === 429 && /15 minutes/.test(e.message))
  await assert.rejects(enter(db, client, { password: 'Secret#123' }), (e) => e.status === 429)
  assert.ok(client.calls.every((e) => e === 'amina@gmail.com'))
})

test('a taken room whose tenant has no email yet: no password sign-in from here', async () => {
  const client = fakeSignIn(USERS)
  const db = fakeDb({ tenant: { user_id: 'u3' }, users: USERS })
  await assert.rejects(enter(db, client, { password: 'Made#Up#1' }), (e) => e.status === 400)
  assert.deepEqual(client.calls, []) // the stand-in address is never tried
})

test('a taken room: the tenant who lives there logs in with their own email and password', async () => {
  const db = takenDb()
  const client = fakeSignIn(USERS)
  const res = await enter(db, client, { email: '  Amina@Gmail.com ', password: 'Secret#123' })
  assert.deepEqual(res, { status: 'ok', accessToken: 'at-u1', refreshToken: 'rt-u1' })
  assert.deepEqual(client.calls, ['amina@gmail.com'])
})

test('a taken room: anybody else is refused, with the same answer, and is never signed in', async () => {
  const client = fakeSignIn(USERS)
  // Someone else's real account and password
  await assert.rejects(enter(takenDb(), client, { email: 'brian@gmail.com', password: 'Other#456' }), (e) => e.status === 400 && NOT_THEIRS.test(e.message))
  // An email with no account
  await assert.rejects(enter(takenDb(), client, { email: 'nobody@gmail.com', password: 'x' }), (e) => e.status === 400 && NOT_THEIRS.test(e.message))
  assert.deepEqual(client.calls, []) // not the tenant's email: no password was even tried
  // The tenant's email with a wrong password
  await assert.rejects(enter(takenDb(), client, { email: 'amina@gmail.com', password: 'guess' }), (e) => e.status === 400 && NOT_THEIRS.test(e.message))
})

test('a taken room: 5 wrong tries lock its login for a while, even the right details', async () => {
  const db = takenDb()
  const client = fakeSignIn(USERS)
  for (let i = 0; i < 4; i++) await assert.rejects(enter(db, client, { email: 'amina@gmail.com', password: `guess${i}` }), NOT_THEIRS)
  await assert.rejects(enter(db, client, { email: 'brian@gmail.com', password: 'Other#456' }), (e) => e.status === 429 && /15 minutes/.test(e.message))
  await assert.rejects(enter(db, client, { email: 'amina@gmail.com', password: 'Secret#123' }), (e) => e.status === 429)
  // Only the room's login is locked: the welcome page still opens
  assert.equal((await openRoom(db, { code: CODE }, 'phone')).status, 'taken')
})

test('a right login clears the wrong tries counted for the room', async () => {
  const db = takenDb()
  const client = fakeSignIn(USERS)
  for (let i = 0; i < 4; i++) await assert.rejects(enter(db, client, { email: 'amina@gmail.com', password: 'nope' }), NOT_THEIRS)
  assert.equal((await enter(db, client, { email: 'amina@gmail.com', password: 'Secret#123' })).status, 'ok')
  await assert.rejects(enter(db, client, { email: 'amina@gmail.com', password: 'nope' }), (e) => e.status === 400) // not locked
})

test('a room nobody with an account lives in (or a wrong code) is not a login: the page checks it again', async () => {
  const client = fakeSignIn(USERS)
  const login = { email: 'amina@gmail.com', password: 'Secret#123' }
  assert.deepEqual(await enter(fakeDb({ users: USERS }), client, login), { status: 'changed' })
  assert.deepEqual(await enter(fakeDb({ tenant: { user_id: null }, users: USERS }), client, login), { status: 'changed' })
  assert.deepEqual(await enter(fakeDb({ tenant: { user_id: 'u1' }, landlordActive: false, users: USERS }), client, login), { status: 'changed' })
  const db = takenDb()
  assert.deepEqual(await enterRoom(db, client, { ...login, code: '12345678' }, 'phone', { minMs: 0 }), { status: 'changed' })
  assert.equal(db.tables.login_failures.length, 1) // the wrong code counts against the connection
  assert.deepEqual(client.calls, [])
})

test('a refused login always takes the same minimum time, so a wrong email looks like a wrong password', async () => {
  const started = Date.now()
  await assert.rejects(enterRoom(takenDb(), fakeSignIn(USERS), { code: CODE, email: 'x@gmail.com', password: 'x' }, 'p', { minMs: 120 }), NOT_THEIRS)
  assert.ok(Date.now() - started >= 110)
})

test('a taken room: missing details, and a suspended account', async () => {
  const db = takenDb()
  await assert.rejects(enter(db, fakeSignIn(USERS), { email: 'amina', password: 'x' }), /email of the tenant/)
  await assert.rejects(enter(db, fakeSignIn(USERS), { email: 'amina@gmail.com', password: '' }), /Enter your password/)
  await assert.rejects(enter(db, fakeSignIn(USERS), { password: '' }), /Enter your password/)
  await assert.rejects(enter(db, fakeSignIn(USERS, { banned: true }), { email: 'amina@gmail.com', password: 'Secret#123' }), (e) => e.status === 403)
  await assert.rejects(enter(db, fakeSignIn(USERS, { banned: true }), { password: 'Secret#123' }), (e) => e.status === 403)
})

test('reading a scanned QR code', () => {
  assert.equal(codeFromScan(`https://rentaug.store/r/${CODE}`), CODE)
  assert.equal(codeFromScan(`https://rentaug.store/r/${CODE}?x=1`), CODE)
  assert.equal(codeFromScan('4821 3907'), CODE)
  assert.equal(codeFromScan('https://example.com/r/123'), null)
  assert.equal(codeFromScan('WIFI:S:home;T:WPA;P:secret;;'), null)
  assert.equal(codeFromScan('01234567'), null) // codes never start with 0
  assert.equal(cleanRoomCode('48a2-1390 7999'), CODE)
  assert.ok(isRoomCode(CODE) && !isRoomCode('4821390'))
  assert.equal(formatRoomCode(CODE), '4821 3907')
  assert.match(claimProblem({ status: 'taken' }), /already has a registered tenant/)
  assert.match(claimProblem({ status: 'locked', minutes: 7 }), /7 minutes/)
})
