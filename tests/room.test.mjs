import test from 'node:test'
import assert from 'node:assert/strict'
import { openRoom } from '../server/room.js'
import { codeFromScan, cleanRoomCode, isRoomCode, formatRoomCode, claimProblem } from '../src/lib/roomCode.js'

const CODE = '48213907'

// A small stand-in for the database
function fakeDb({ tenant = null, landlordActive = true } = {}) {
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
    }),
  }
}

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
