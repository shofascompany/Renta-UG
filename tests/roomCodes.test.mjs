import test from 'node:test'
import assert from 'node:assert/strict'
import { requestChange, confirmChange, maskEmail, ROOM_CODE_OWNER } from '../server/roomCodes.js'

const P1 = '11111111-1111-4111-8111-111111111111'
const P2 = '22222222-2222-4222-8222-222222222222'
const ME = { id: '99999999-9999-4999-8999-999999999999' }
const env = { SUPABASE_SERVICE_ROLE_KEY: 'test-secret' }

// A small stand-in for the database (only what server/roomCodes.js uses)
function fakeDb() {
  const tables = {
    properties: [
      { id: P1, name: 'Room 3', room_code: '48213907', rental_id: 'r1', landlord_id: 'l1', room_code_at: null },
      { id: P2, name: 'Room 4', room_code: '51234567', rental_id: 'r1', landlord_id: 'l1', room_code_at: null },
    ],
    rentals: [{ id: 'r1', name: 'Kira Rentals' }],
    profiles: [{ id: 'l1', full_name: 'John Mukasa', email: 'john@example.com' }, { id: ME.id, full_name: 'Main Admin' }],
    room_code_changes: [],
  }
  const calls = []
  const query = (t, opts = {}) => {
    let rows = tables[t]
    const q = {
      eq: (c, v) => ((rows = rows.filter((r) => r[c] === v)), q),
      gt: (c, v) => ((rows = rows.filter((r) => r[c] > v)), q),
      maybeSingle: async () => ({ data: rows[0] ?? null, error: null }),
      then: (ok) => ok({ data: opts.head ? null : rows, count: rows.length, error: null }),
    }
    return q
  }
  const where = (t, fn) => ({ eq: async (c, v) => (fn(tables[t].filter((r) => r[c] === v)), { error: null }) })
  return {
    tables,
    calls,
    from: (t) => ({
      select: (_cols, opts) => query(t, opts),
      upsert: async (row) => {
        tables[t] = tables[t].filter((r) => r.property_id !== row.property_id)
        tables[t].push({ ...row })
        return { error: null }
      },
      update: (patch) => where(t, (rows) => rows.forEach((r) => Object.assign(r, patch))),
      delete: () => where(t, (rows) => (tables[t] = tables[t].filter((r) => !rows.includes(r)))),
    }),
    rpc: async (name, args) => {
      calls.push([name, args])
      const p = tables.properties.find((x) => x.id === args.p_property_id)
      p.room_code = null
      p.room_code_at = null
      return { data: null, error: null }
    },
  }
}

async function requestFor(db, propertyId) {
  let mail
  const res = await requestChange(db, ME, { propertyId }, { env, send: async (m) => (mail = m) })
  const code = mail.text.match(/Code: ([\d ]+)/)[1].replace(/\s/g, '')
  return { res, mail, code }
}

test('asking to change a QR code emails a 20-digit code to the owner, and keeps only its hash', async () => {
  const db = fakeDb()
  const { res, mail, code } = await requestFor(db, P1)
  assert.equal(mail.to, ROOM_CODE_OWNER)
  assert.match(code, /^\d{20}$/)
  assert.match(mail.subject, /Room 3 · Kira Rentals/)
  assert.equal(res.sentTo, maskEmail(ROOM_CODE_OWNER))
  assert.ok(!res.sentTo.includes('manyaabraham'))
  assert.ok(!JSON.stringify(db.tables.room_code_changes).includes(code))
  await assert.rejects(requestChange(db, ME, { propertyId: P1 }, { env, send: async () => {} }), /just sent/)
})

test('the right code takes the sticker off (the room can get a new one), once; it only works for its own place', async () => {
  const db = fakeDb()
  const { code } = await requestFor(db, P1)
  await assert.rejects(confirmChange(db, ME, { propertyId: P2, code }, { env }), /expired, or none was sent/)
  const done = await confirmChange(db, ME, { propertyId: P1, code: code.replace(/(\d{4})/g, '$1 ') }, { env })
  assert.equal(done.roomCode, null)
  assert.deepEqual(db.calls, [['admin_release_room_code', { p_property_id: P1, p_actor: ME.id }]])
  await assert.rejects(confirmChange(db, ME, { propertyId: P1, code }, { env }), /expired, or none was sent/) // used up
})

test('wrong codes: 5 tries, then the code is gone; a place without a QR code yet cannot be changed', async () => {
  const db = fakeDb()
  const { code } = await requestFor(db, P1)
  const wrong = code.replace(/^\d/, (d) => String((Number(d) + 1) % 10))
  for (let left = 4; left >= 1; left--) {
    await assert.rejects(confirmChange(db, ME, { propertyId: P1, code: wrong }, { env }), new RegExp(`${left} tr`))
  }
  await assert.rejects(confirmChange(db, ME, { propertyId: P1, code: wrong }, { env }), /Too many wrong codes/)
  await assert.rejects(confirmChange(db, ME, { propertyId: P1, code }, { env }), /expired, or none was sent/)
  assert.equal(db.calls.length, 0)

  await assert.rejects(confirmChange(db, ME, { propertyId: P1, code: '123' }, { env }), /all 20 digits/)
  db.tables.properties[1].room_code = null
  await assert.rejects(requestChange(db, ME, { propertyId: P2 }, { env, send: async () => {} }), /no QR sticker yet/)
})

test('if the email cannot be sent, nothing is kept and they can ask again at once', async () => {
  const db = fakeDb()
  await assert.rejects(
    requestChange(db, ME, { propertyId: P1 }, { env, send: async () => { throw new Error('mail down') } }),
    /mail down/,
  )
  assert.equal(db.tables.room_code_changes.length, 0)
  const { code } = await requestFor(db, P1)
  assert.match(code, /^\d{20}$/)
})
