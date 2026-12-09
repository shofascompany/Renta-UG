import test from 'node:test'
import assert from 'node:assert/strict'
import {
  requestBatch,
  confirmBatch,
  BATCH_SIZE,
  requestDownload,
  confirmDownload,
  requestMove,
  confirmMove,
  requestUnassign,
  verifyUnassign,
  confirmUnassign,
} from '../server/roomStickers.js'
import { ROOM_CODE_OWNER, maskEmail } from '../server/roomCodes.js'

const ME = { id: '99999999-9999-4999-8999-999999999999' }
const OTHER = { id: '88888888-8888-4888-8888-888888888888' }
const env = { SUPABASE_SERVICE_ROLE_KEY: 'test-secret' }

// A small stand-in for the database (only what server/roomStickers.js uses)
function fakeDb() {
  const tables = { room_sticker_requests: [], room_sticker_batches: [], profiles: [{ id: ME.id, full_name: 'Main Admin' }] }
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
        tables[t] = tables[t].filter((r) => r.requested_by !== row.requested_by)
        tables[t].push({ ...row })
        return { error: null }
      },
      update: (patch) => where(t, (rows) => rows.forEach((r) => Object.assign(r, patch))),
      delete: () => where(t, (rows) => (tables[t] = tables[t].filter((r) => !rows.includes(r)))),
    }),
    rpc: async (name, args) => {
      calls.push([name, args])
      const batch = tables.room_sticker_batches.length + 1
      tables.room_sticker_batches.push({ id: batch, created_at: new Date().toISOString() })
      const codes = Array.from({ length: args.p_count }, (_, i) => String(60000000 + batch * 1000 + i))
      return { data: { batch, createdAt: '2026-12-08T10:00:00Z', codes }, error: null }
    },
  }
}

async function requestFor(db, who = ME) {
  let mail
  const res = await requestBatch(db, who, {}, { env, send: async (m) => (mail = m) })
  const code = mail.text.match(/Code: ([\d ]+)/)[1].replace(/\s/g, '')
  return { res, mail, code }
}

test('making stickers: a 10-digit code goes to the owner by email, only its hash is kept, no quick resends', async () => {
  const db = fakeDb()
  const { res, mail, code } = await requestFor(db)
  assert.equal(mail.to, ROOM_CODE_OWNER)
  assert.match(code, /^\d{10}$/)
  assert.match(mail.subject, /200 new QR stickers/)
  assert.equal(res.sentTo, maskEmail(ROOM_CODE_OWNER))
  assert.ok(!JSON.stringify(db.tables.room_sticker_requests).includes(code))
  await assert.rejects(requestBatch(db, ME, {}, { env, send: async () => {} }), /just sent/)
})

test('the right code makes one batch of 200 stickers, once, and only for the admin who asked', async () => {
  const db = fakeDb()
  const { code } = await requestFor(db)
  await assert.rejects(confirmBatch(db, OTHER, { code }, { env }), /expired, or none was sent/)
  const done = await confirmBatch(db, ME, { code: code.replace(/(\d{5})/g, '$1 ') }, { env })
  assert.equal(done.batch, 1)
  assert.equal(done.codes.length, BATCH_SIZE)
  assert.deepEqual(db.calls, [['admin_make_stickers', { p_count: 200, p_actor: ME.id }]])
  await assert.rejects(confirmBatch(db, ME, { code }, { env }), /expired, or none was sent/) // used up
})

test('wrong codes: 5 tries, then it is gone; short codes are refused; a failed email keeps nothing', async () => {
  const db = fakeDb()
  const { code } = await requestFor(db)
  const wrong = code.replace(/^\d/, (d) => String((Number(d) + 1) % 10))
  for (let left = 4; left >= 1; left--) await assert.rejects(confirmBatch(db, ME, { code: wrong }, { env }), new RegExp(`${left} tr`))
  await assert.rejects(confirmBatch(db, ME, { code: wrong }, { env }), /Too many wrong codes/)
  await assert.rejects(confirmBatch(db, ME, { code }, { env }), /expired, or none was sent/)
  await assert.rejects(confirmBatch(db, ME, { code: '12345' }, { env }), /all 10 digits/)
  assert.equal(db.calls.length, 0)

  const db2 = fakeDb()
  await assert.rejects(requestBatch(db2, ME, {}, { env, send: async () => { throw new Error('mail down') } }), /mail down/)
  assert.equal(db2.tables.room_sticker_requests.length, 0)
})

// ── One sticker: download it (10 digits) or move it to another room (8 digits) ──
const ROOM_A = '11111111-1111-4111-8111-111111111111'
const ROOM_B = '22222222-2222-4222-8222-222222222222'
const ROOM_C = '33333333-3333-4333-8333-333333333333'
const STICKER = '11542391'

function stickerDb() {
  const tables = {
    room_sticker_checks: [],
    admin_audit: [],
    room_stickers: [{ code: STICKER, retired_at: null }, { code: '70000001', retired_at: '2026-12-08T18:27:48Z' }, { code: '70000002', retired_at: null }],
    properties: [
      { id: ROOM_A, name: 'Bamuda', room_code: STICKER, rental_id: null, landlord_id: 'l1' },
      { id: ROOM_B, name: 'Room 2', room_code: null, rental_id: 'r1', landlord_id: 'l1' },
      { id: ROOM_C, name: 'Room 3', room_code: '70000002', rental_id: 'r1', landlord_id: 'l1' },
    ],
    rentals: [{ id: 'r1', name: 'Kira Rentals' }],
    profiles: [{ id: ME.id, full_name: 'Main Admin' }, { id: 'l1', full_name: 'John Mukasa' }],
    room_sticker_reasons: [
      { label: 'Stolen', custom: false, position: 5, uses: 0 },
      { label: 'Torn or damaged', custom: false, position: 1, uses: 0 },
      { label: 'Gate key box fell on it', custom: true, position: null, uses: 0 },
      { label: 'Lost or missing', custom: false, position: 4, uses: 3 },
    ],
  }
  const calls = []
  // select / update / delete with any number of .eq()
  const where = (t, run) => {
    const conds = []
    const q = {
      eq: (c, v) => (conds.push([c, v]), q),
      rows: () => tables[t].filter((r) => conds.every(([c, v]) => r[c] === v)),
      maybeSingle: async () => ({ data: q.rows()[0] ?? null, error: null }),
      then: (ok, bad) => Promise.resolve(run ? (run(q.rows()), { error: null }) : { data: q.rows(), error: null }).then(ok, bad),
    }
    return q
  }
  return {
    tables,
    calls,
    from: (t) => ({
      select: () => where(t),
      upsert: async (row) => {
        tables[t] = tables[t].filter((r) => !(r.requested_by === row.requested_by && r.purpose === row.purpose))
        tables[t].push({ ...row })
        return { error: null }
      },
      insert: async (row) => (tables[t].push({ ...row }), { error: null }),
      update: (patch) => where(t, (rows) => rows.forEach((r) => Object.assign(r, patch))),
      delete: () => where(t, (rows) => (tables[t] = tables[t].filter((r) => !rows.includes(r)))),
    }),
    rpc: async (name, args) => {
      calls.push([name, args])
      return { data: { roomCode: args.p_code, roomCodeAt: '2026-12-08T19:00:00Z', propertyId: args.p_property_id, fromId: ROOM_A }, error: null }
    },
  }
}

async function ask(fn, db, body) {
  let mail
  const res = await fn(db, ME, body, { env, send: async (m) => (mail = m) })
  return { res, mail, code: mail.text.match(/Code: ([\d ]+)/)[1].replace(/\s/g, '') }
}

test('downloading a sticker: a 10-digit code by email, for that sticker only, once', async () => {
  const db = stickerDb()
  const { mail, code } = await ask(requestDownload, db, { sticker: STICKER })
  assert.equal(mail.to, ROOM_CODE_OWNER)
  assert.match(code, /^\d{10}$/)
  assert.match(mail.subject, /download the QR sticker of Bamuda/)
  assert.ok(!JSON.stringify(db.tables.room_sticker_checks).includes(code), 'only a hash is kept')
  await assert.rejects(requestDownload(db, ME, { sticker: STICKER }, { env, send: async () => {} }), /just sent/)

  await assert.rejects(confirmDownload(db, OTHER, { sticker: STICKER, code }, { env }), /expired, or none was sent/)
  await assert.rejects(confirmDownload(db, ME, { sticker: STICKER, code: '123' }, { env }), /all 10 digits/)
  assert.deepEqual(await confirmDownload(db, ME, { sticker: STICKER, code }, { env }), { sticker: STICKER, place: 'Bamuda' })
  assert.equal(db.tables.admin_audit.at(-1).action, 'room_stickers.download')
  await assert.rejects(confirmDownload(db, ME, { sticker: STICKER, code }, { env }), /expired, or none was sent/) // used up
})

test('only a working sticker that is on a room can be downloaded', async () => {
  const db = stickerDb()
  const send = async () => {}
  await assert.rejects(requestDownload(db, ME, { sticker: '12345678' }, { env, send }), /not a Renta sticker/)
  await assert.rejects(requestDownload(db, ME, { sticker: '70000001' }, { env, send }), /no longer works/)
  db.tables.room_stickers.push({ code: '70000003', retired_at: null })
  await assert.rejects(requestDownload(db, ME, { sticker: '70000003' }, { env, send }), /no room yet/)
  await assert.rejects(requestDownload(db, ME, { sticker: '0123' }, { env, send }), /not a sticker code/)
})

test('changing a sticker’s room: an 8-digit code for that sticker and that new room only', async () => {
  const db = stickerDb()
  const send = async () => {}
  await assert.rejects(requestMove(db, ME, { sticker: STICKER, propertyId: ROOM_A }, { env, send }), /already on Bamuda/)
  await assert.rejects(requestMove(db, ME, { sticker: STICKER, propertyId: ROOM_C }, { env, send }), /Room 3 · Kira Rentals already has a QR sticker/)

  const { mail, code } = await ask(requestMove, db, { sticker: STICKER, propertyId: ROOM_B })
  assert.match(code, /^\d{8}$/)
  assert.match(mail.subject, /move a QR sticker to Room 2 · Kira Rentals/)
  assert.match(mail.text, /from Bamuda to Room 2 · Kira Rentals/)

  // The code only moves it to the room it was sent for
  await assert.rejects(confirmMove(db, ME, { sticker: STICKER, propertyId: ROOM_C, code }, { env }), /sent for another room/)
  const wrong = code.replace(/^\d/, (d) => String((Number(d) + 1) % 10))
  await assert.rejects(confirmMove(db, ME, { sticker: STICKER, propertyId: ROOM_B, code: wrong }, { env }), /4 tries left/)
  const done = await confirmMove(db, ME, { sticker: STICKER, propertyId: ROOM_B, code: code.replace(/(\d{4})/, '$1 ') }, { env })
  assert.equal(done.propertyId, ROOM_B)
  assert.deepEqual(db.calls, [['admin_move_sticker', { p_code: STICKER, p_property_id: ROOM_B, p_actor: ME.id }]])
  await assert.rejects(confirmMove(db, ME, { sticker: STICKER, propertyId: ROOM_B, code }, { env }), /expired, or none was sent/) // used up
})

test('asking to move it to a different room sends a new code at once (the old one stops working)', async () => {
  const db = stickerDb()
  db.tables.properties.push({ id: ROOM_C.replace(/3/g, '4'), name: 'Room 4', room_code: null, rental_id: null, landlord_id: 'l1' })
  const first = await ask(requestMove, db, { sticker: STICKER, propertyId: ROOM_B })
  const second = await ask(requestMove, db, { sticker: STICKER, propertyId: ROOM_C.replace(/3/g, '4') })
  assert.notEqual(first.code, second.code)
  assert.equal(db.tables.room_sticker_checks.length, 1)
  await assert.rejects(confirmMove(db, ME, { sticker: STICKER, propertyId: ROOM_B, code: first.code }, { env }), /sent for another room/)
})

test('removing the room from a sticker: the 6-digit code is checked first, and nothing changes yet', async () => {
  const db = stickerDb()
  const { mail, code } = await ask(requestUnassign, db, { sticker: STICKER })
  assert.equal(mail.to, ROOM_CODE_OWNER)
  assert.match(code, /^\d{6}$/)
  assert.match(mail.subject, /remove Bamuda from its QR sticker/)
  assert.match(mail.text, /keeps its tenants and payments/)
  assert.match(mail.text, /whether the sticker can still be used/)
  assert.ok(!JSON.stringify(db.tables.room_sticker_checks).includes(code), 'only a hash is kept')

  await assert.rejects(verifyUnassign(db, OTHER, { sticker: STICKER, code }, { env }), /expired, or none was sent/)
  await assert.rejects(verifyUnassign(db, ME, { sticker: STICKER, code: '123' }, { env }), /all 6 digits/)
  const checked = await verifyUnassign(db, ME, { sticker: STICKER, code: code.replace(/(\d{3})/, '$1 ') }, { env })
  assert.equal(checked.place, 'Bamuda')
  assert.match(checked.pass, /^\d{24}$/)
  // the most used first, then the list's own order, then the typed ones
  assert.deepEqual(checked.reasons, ['Lost or missing', 'Torn or damaged', 'Stolen', 'Gate key box fell on it'])
  assert.deepEqual(db.calls, [], 'nothing changed yet')
  assert.ok(!JSON.stringify(db.tables.room_sticker_checks).includes(checked.pass), 'only a hash of the pass is kept')
  await assert.rejects(verifyUnassign(db, ME, { sticker: STICKER, code }, { env }), /expired, or none was sent/) // used up
})

test('then why, and whether the sticker can still be used: kept blank or deleted, once, with the pass', async () => {
  const db = stickerDb()
  const { code } = await ask(requestUnassign, db, { sticker: STICKER })
  const { pass } = await verifyUnassign(db, ME, { sticker: STICKER, code }, { env })

  // Wrong answers are refused before the pass is used
  await assert.rejects(confirmUnassign(db, ME, { sticker: STICKER, pass, reason: ' x ', keep: true }, { env }), /3 to 120 characters/)
  await assert.rejects(confirmUnassign(db, ME, { sticker: STICKER, pass, reason: 'y'.repeat(121), keep: true }, { env }), /3 to 120 characters/)
  await assert.rejects(confirmUnassign(db, ME, { sticker: STICKER, pass, reason: 'Stolen', keep: 'no' }, { env }), /can still be used/)
  await assert.rejects(confirmUnassign(db, ME, { sticker: STICKER, pass, reason: 'Stolen' }, { env }), /can still be used/)
  // Only with the pass, and only for the admin who got it; the 6-digit code itself is not enough
  await assert.rejects(confirmUnassign(db, ME, { sticker: STICKER, reason: 'Stolen', keep: false }, { env }), /run out/)
  await assert.rejects(confirmUnassign(db, ME, { sticker: STICKER, pass: code, reason: 'Stolen', keep: false }, { env }), /run out/)
  await assert.rejects(confirmUnassign(db, OTHER, { sticker: STICKER, pass, reason: 'Stolen', keep: false }, { env }), /run out/)
  assert.deepEqual(db.calls, [])

  const done = await confirmUnassign(db, ME, { sticker: STICKER, pass, reason: '  Sticker   melted in the sun ', keep: false }, { env })
  assert.deepEqual(done, { sticker: STICKER, fromId: ROOM_A, place: 'Bamuda', reason: 'Sticker melted in the sun', kept: false })
  assert.deepEqual(db.calls, [
    ['admin_remove_sticker_room', { p_code: STICKER, p_actor: ME.id, p_reason: 'Sticker melted in the sun', p_keep: false }],
  ])
  assert.ok(db.tables.properties.some((r) => r.id === ROOM_A), 'the room itself stays')
  await assert.rejects(confirmUnassign(db, ME, { sticker: STICKER, pass, reason: 'Stolen', keep: true }, { env }), /run out/) // used up

  // Kept: the same steps with keep = true
  const db2 = stickerDb()
  const again = await ask(requestUnassign, db2, { sticker: STICKER })
  const ok = await verifyUnassign(db2, ME, { sticker: STICKER, code: again.code }, { env })
  const kept = await confirmUnassign(db2, ME, { sticker: STICKER, pass: ok.pass, reason: 'Torn or damaged', keep: true }, { env })
  assert.equal(kept.kept, true)
  assert.equal(db2.calls[0][1].p_keep, true)
})

test('a code to remove the room does not download or move the sticker, and only a sticker on a room can be emptied', async () => {
  const db = stickerDb()
  const send = async () => {}
  const { code } = await ask(requestUnassign, db, { sticker: STICKER })
  await assert.rejects(confirmDownload(db, ME, { sticker: STICKER, code }, { env }), /expired, or none was sent|all 10 digits/)
  await assert.rejects(confirmMove(db, ME, { sticker: STICKER, propertyId: ROOM_B, code }, { env }), /expired, or none was sent|all 8 digits/)
  const { pass } = await verifyUnassign(db, ME, { sticker: STICKER, code }, { env })
  await assert.rejects(confirmDownload(db, ME, { sticker: STICKER, code: pass }, { env }), /all 10 digits/)
  await assert.rejects(requestUnassign(db, ME, { sticker: '70000001' }, { env, send }), /no longer works/)
  db.tables.room_stickers.push({ code: '70000003', retired_at: null })
  await assert.rejects(requestUnassign(db, ME, { sticker: '70000003' }, { env, send }), /no room yet/)
  assert.deepEqual(db.calls, [])
})
