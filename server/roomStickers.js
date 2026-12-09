// QR stickers (database/71 + 73). Only the main admin, and each time only with a code emailed to the owner.
// Shared by the Express server and the Netlify Function.
//   Make 200 blank stickers (10-digit code):
//     POST /api/admin/room-codes/stickers-request                              → { sentTo, expiresAt, minutes }
//     POST /api/admin/room-codes/stickers-confirm { code }                     → { batch, createdAt, codes }
//   Download one registered sticker (10-digit code):
//     POST /api/admin/room-codes/download-request { sticker }                  → { sentTo, expiresAt, minutes }
//     POST /api/admin/room-codes/download-confirm { sticker, code }            → { sticker, place }
//   Move a sticker to another room (8-digit code, for that sticker and that room only):
//     POST /api/admin/room-codes/move-request { sticker, propertyId }          → { sentTo, expiresAt, minutes }
//     POST /api/admin/room-codes/move-confirm { sticker, propertyId, code }    → { roomCode, roomCodeAt, propertyId, fromId }
//   Take the room off a sticker (6-digit code, database/74 + 76). The code is checked first; then the admin says WHY
//   and whether the sticker can still be used (yes: it is blank again · no: it is deleted and never works again):
//     POST /api/admin/room-codes/unassign-request { sticker }                  → { sentTo, expiresAt, minutes }
//     POST /api/admin/room-codes/unassign-verify  { sticker, code }            → { sticker, place, pass, expiresAt, minutes, reasons }
//     POST /api/admin/room-codes/unassign-confirm { sticker, pass, reason, keep } → { sticker, fromId, place, reason, kept }
// Each code works once, for 15 minutes, only for the admin who asked; 5 wrong tries and it is gone. Only its hash is
// kept (the pass between "verify" and "confirm" too). The browser draws the PDFs itself.
import { HttpError } from './admin.js'
import { sendMail } from './mailer.js'
import { stickerBatchEmail, stickerDownloadEmail, stickerMoveEmail, stickerUnassignEmail } from './emailTemplates.js'
import { ownerEmail, maskEmail, randomDigits, hashCode, sameHash, fail, findPlace, MAX_TRIES, RESEND_AFTER_S } from './roomCodes.js'

export const BATCH_SIZE = 200
export const BATCH_DIGITS = 10
export const BATCH_MINUTES = 15
const HOURLY_LIMIT = 6 // codes asked for in the last hour

const hashFor = (adminId, code, env) => hashCode('renta-sticker-batch', adminId, code, env)
const forget = (db, adminId) => db.from('room_sticker_requests').delete().eq('requested_by', adminId)

export async function requestBatch(db, me, _body, { env = process.env, send = sendMail } = {}) {
  const { data: waiting, error } = await db.from('room_sticker_requests').select('created_at').eq('requested_by', me.id).maybeSingle()
  fail(error)
  const wait = waiting ? RESEND_AFTER_S - Math.floor((Date.now() - new Date(waiting.created_at).getTime()) / 1000) : 0
  if (wait > 0) throw new HttpError(429, `A code was just sent. You can ask for a new one in ${wait} seconds.`)
  const { count, error: cErr } = await db
    .from('room_sticker_batches')
    .select('id', { count: 'exact', head: true })
    .gt('created_at', new Date(Date.now() - 3_600_000).toISOString())
  fail(cErr)
  if ((count ?? 0) >= HOURLY_LIMIT) throw new HttpError(429, 'Many stickers were made in the last hour. Please try again later.')

  const code = randomDigits(BATCH_DIGITS)
  const expiresAt = new Date(Date.now() + BATCH_MINUTES * 60_000).toISOString()
  const { error: uErr } = await db.from('room_sticker_requests').upsert({
    requested_by: me.id,
    code_hash: hashFor(me.id, code, env),
    expires_at: expiresAt,
    attempts: 0,
    created_at: new Date().toISOString(),
  })
  fail(uErr)

  const to = ownerEmail(env)
  const { data: admin } = await db.from('profiles').select('full_name').eq('id', me.id).maybeSingle()
  try {
    await send({ to, ...stickerBatchEmail({ code, count: BATCH_SIZE, admin: admin?.full_name, minutes: BATCH_MINUTES }) }, env)
  } catch (e) {
    await forget(db, me.id) // nothing was sent: they can ask again straight away
    throw e
  }
  return { sentTo: maskEmail(to), expiresAt, minutes: BATCH_MINUTES }
}

export async function confirmBatch(db, me, body, { env = process.env } = {}) {
  const code = String(body?.code ?? '').replace(/\D/g, '')
  if (code.length !== BATCH_DIGITS) throw new HttpError(400, 'Enter all 10 digits of the code from the email.')

  const { data: row, error } = await db.from('room_sticker_requests').select('code_hash, expires_at, attempts').eq('requested_by', me.id).maybeSingle()
  fail(error)
  if (!row || new Date(row.expires_at).getTime() <= Date.now()) {
    if (row) await forget(db, me.id)
    throw new HttpError(400, 'This code has expired, or none was sent. Ask for a new one.')
  }
  if (!sameHash(row.code_hash, hashFor(me.id, code, env))) {
    const tries = (row.attempts ?? 0) + 1
    if (tries >= MAX_TRIES) {
      await forget(db, me.id)
      throw new HttpError(429, 'Too many wrong codes. Ask for a new one.')
    }
    await db.from('room_sticker_requests').update({ attempts: tries }).eq('requested_by', me.id)
    const left = MAX_TRIES - tries
    throw new HttpError(400, `That code is not right. ${left} ${left === 1 ? 'try' : 'tries'} left.`)
  }

  await forget(db, me.id) // works once
  const { data, error: rErr } = await db.rpc('admin_make_stickers', { p_count: BATCH_SIZE, p_actor: me.id })
  fail(rErr)
  return { batch: data.batch, createdAt: data.createdAt, codes: data.codes }
}

// ── One sticker: download it, move it to another room, or take its room off ──
export const DOWNLOAD_DIGITS = 10
export const MOVE_DIGITS = 8
export const UNASSIGN_DIGITS = 6
export const CHECK_MINUTES = 15
const STICKER_CODE = /^[1-9]\d{7}$/

const checkHash = (purpose, adminId, target, code, env) => hashCode(`renta-sticker-${purpose}`, `${adminId}:${target}`, code, env)
const dropCheck = (db, adminId, purpose) => db.from('room_sticker_checks').delete().eq('requested_by', adminId).eq('purpose', purpose)
const moveTarget = (sticker, propertyId) => `${sticker}>${propertyId}`

function stickerOf(body) {
  const sticker = String(body?.sticker ?? '').replace(/\D/g, '')
  if (!STICKER_CODE.test(sticker)) throw new HttpError(400, 'That is not a sticker code.')
  return sticker
}

// The room a working, registered sticker is on
async function stickerRoom(db, sticker) {
  const { data: s, error } = await db.from('room_stickers').select('code, retired_at').eq('code', sticker).maybeSingle()
  fail(error)
  if (!s) throw new HttpError(404, 'This QR code is not a Renta sticker.')
  if (s.retired_at) throw new HttpError(400, 'This sticker was replaced and no longer works.')
  const { data: p, error: pErr } = await db.from('properties').select('id').eq('room_code', sticker).maybeSingle()
  fail(pErr)
  if (!p) throw new HttpError(400, 'This sticker has no room yet. Scan it to register it.')
  return findPlace(db, p.id)
}

// Emails a new code for this admin and purpose (it replaces one that was waiting)
async function sendCheck(db, me, { purpose, target, digits, email }, { env, send }) {
  const { data: waiting, error } = await db
    .from('room_sticker_checks')
    .select('target, created_at')
    .eq('requested_by', me.id)
    .eq('purpose', purpose)
    .maybeSingle()
  fail(error)
  // The same thing asked again straight away: the code already sent still works
  const wait = waiting?.target === target ? RESEND_AFTER_S - Math.floor((Date.now() - new Date(waiting.created_at).getTime()) / 1000) : 0
  if (wait > 0) throw new HttpError(429, `A code was just sent. You can ask for a new one in ${wait} seconds.`)

  const code = randomDigits(digits)
  const expiresAt = new Date(Date.now() + CHECK_MINUTES * 60_000).toISOString()
  const { error: uErr } = await db.from('room_sticker_checks').upsert({
    requested_by: me.id,
    purpose,
    target,
    code_hash: checkHash(purpose, me.id, target, code, env),
    expires_at: expiresAt,
    attempts: 0,
    created_at: new Date().toISOString(),
  })
  fail(uErr)

  const to = ownerEmail(env)
  const { data: admin } = await db.from('profiles').select('full_name').eq('id', me.id).maybeSingle()
  try {
    await send({ to, ...email(code, admin?.full_name) }, env)
  } catch (e) {
    await dropCheck(db, me.id, purpose) // nothing was sent: they can ask again straight away
    throw e
  }
  return { sentTo: maskEmail(to), expiresAt, minutes: CHECK_MINUTES }
}

// Throws unless `given` is the code that was emailed for exactly this target. Right: it is used up.
async function useCheck(db, me, { purpose, target, digits, given }, { env }) {
  const code = String(given ?? '').replace(/\D/g, '')
  if (code.length !== digits) throw new HttpError(400, `Enter all ${digits} digits of the code from the email.`)
  const { data: row, error } = await db
    .from('room_sticker_checks')
    .select('target, code_hash, expires_at, attempts')
    .eq('requested_by', me.id)
    .eq('purpose', purpose)
    .maybeSingle()
  fail(error)
  if (!row || new Date(row.expires_at).getTime() <= Date.now()) {
    if (row) await dropCheck(db, me.id, purpose)
    throw new HttpError(400, 'This code has expired, or none was sent. Ask for a new one.')
  }
  if (row.target !== target) {
    throw new HttpError(400, `That code was sent for another ${purpose === 'move' ? 'room' : 'sticker'}. Ask for a new one.`)
  }
  if (!sameHash(row.code_hash, checkHash(purpose, me.id, target, code, env))) {
    const tries = (row.attempts ?? 0) + 1
    if (tries >= MAX_TRIES) {
      await dropCheck(db, me.id, purpose)
      throw new HttpError(429, 'Too many wrong codes. Ask for a new one.')
    }
    await db.from('room_sticker_checks').update({ attempts: tries }).eq('requested_by', me.id).eq('purpose', purpose)
    const left = MAX_TRIES - tries
    throw new HttpError(400, `That code is not right. ${left} ${left === 1 ? 'try' : 'tries'} left.`)
  }
  await dropCheck(db, me.id, purpose) // works once
}

export async function requestDownload(db, me, body, { env = process.env, send = sendMail } = {}) {
  const sticker = stickerOf(body)
  const place = await stickerRoom(db, sticker)
  return sendCheck(
    db,
    me,
    {
      purpose: 'download',
      target: sticker,
      digits: DOWNLOAD_DIGITS,
      email: (code, admin) => stickerDownloadEmail({ code, sticker, place: place.title, admin, minutes: CHECK_MINUTES }),
    },
    { env, send },
  )
}

export async function confirmDownload(db, me, body, { env = process.env } = {}) {
  const sticker = stickerOf(body)
  const place = await stickerRoom(db, sticker)
  await useCheck(db, me, { purpose: 'download', target: sticker, digits: DOWNLOAD_DIGITS, given: body?.code }, { env })
  // In the activity log (the download itself happens in the browser)
  await db.from('admin_audit').insert({
    actor: me.id,
    action: 'room_stickers.download',
    target_type: 'property',
    target_id: place.id,
    summary: `Downloaded the QR sticker of ${place.title}`,
  })
  return { sticker, place: place.title }
}

export async function requestMove(db, me, body, { env = process.env, send = sendMail } = {}) {
  const sticker = stickerOf(body)
  const from = await stickerRoom(db, sticker)
  const to = await findPlace(db, body?.propertyId)
  if (to.id === from.id) throw new HttpError(400, `The sticker is already on ${to.title}.`)
  if (to.room_code) throw new HttpError(400, `${to.title} already has a QR sticker.`)
  return sendCheck(
    db,
    me,
    {
      purpose: 'move',
      target: moveTarget(sticker, to.id),
      digits: MOVE_DIGITS,
      email: (code, admin) => stickerMoveEmail({ code, sticker, from: from.title, to: to.title, admin, minutes: CHECK_MINUTES }),
    },
    { env, send },
  )
}

export async function confirmMove(db, me, body, { env = process.env } = {}) {
  const sticker = stickerOf(body)
  const to = await findPlace(db, body?.propertyId)
  await useCheck(db, me, { purpose: 'move', target: moveTarget(sticker, to.id), digits: MOVE_DIGITS, given: body?.code }, { env })
  const { data, error } = await db.rpc('admin_move_sticker', { p_code: sticker, p_property_id: to.id, p_actor: me.id })
  fail(error)
  return data
}

// The room comes off the sticker: the room keeps everything else, the sticker is blank and can be registered again
export async function requestUnassign(db, me, body, { env = process.env, send = sendMail } = {}) {
  const sticker = stickerOf(body)
  const place = await stickerRoom(db, sticker)
  return sendCheck(
    db,
    me,
    {
      purpose: 'unassign',
      target: sticker,
      digits: UNASSIGN_DIGITS,
      email: (code, admin) => stickerUnassignEmail({ code, sticker, place: place.title, admin, minutes: CHECK_MINUTES }),
    },
    { env, send },
  )
}

// The reasons to choose from: the most used first, then the list's own order, then the typed ones A–Z
async function removeReasons(db) {
  const { data, error } = await db.from('room_sticker_reasons').select('label, custom, position, uses')
  fail(error)
  return (data ?? [])
    .sort(
      (a, b) =>
        (b.uses ?? 0) - (a.uses ?? 0) ||
        Number(a.custom) - Number(b.custom) ||
        (a.position ?? 1e9) - (b.position ?? 1e9) ||
        a.label.localeCompare(b.label),
    )
    .map((r) => r.label)
}

export const PASS_DIGITS = 24
export const REASON_MAX = 120
const cleanReason = (v) => String(v ?? '').replace(/\s+/g, ' ').trim()

// 1. The emailed code is right → a one-time pass (15 minutes) and the reasons to choose from. Nothing changes yet.
export async function verifyUnassign(db, me, body, { env = process.env } = {}) {
  const sticker = stickerOf(body)
  const place = await stickerRoom(db, sticker)
  const reasons = await removeReasons(db) // before the code is used up: a database without 76 says so first
  await useCheck(db, me, { purpose: 'unassign', target: sticker, digits: UNASSIGN_DIGITS, given: body?.code }, { env })

  const pass = randomDigits(PASS_DIGITS)
  const expiresAt = new Date(Date.now() + CHECK_MINUTES * 60_000).toISOString()
  const { error } = await db.from('room_sticker_checks').upsert({
    requested_by: me.id,
    purpose: 'unassign_ok',
    target: sticker,
    code_hash: checkHash('unassign_ok', me.id, sticker, pass, env),
    expires_at: expiresAt,
    attempts: 0,
    created_at: new Date().toISOString(),
  })
  fail(error)
  return { sticker, place: place.title, pass, expiresAt, minutes: CHECK_MINUTES, reasons }
}

// 2. Why, and can the sticker still be used? keep true: the sticker is blank again · false: it is deleted for good.
// The room itself is never deleted: it keeps its tenants and payments, it just has no sticker.
export async function confirmUnassign(db, me, body, { env = process.env } = {}) {
  const sticker = stickerOf(body)
  const reason = cleanReason(body?.reason)
  if (reason.length < 3 || reason.length > REASON_MAX) {
    throw new HttpError(400, `Choose why the room is coming off, or type the reason (3 to ${REASON_MAX} characters).`)
  }
  if (typeof body?.keep !== 'boolean') throw new HttpError(400, 'Choose whether the sticker can still be used.')
  const place = await stickerRoom(db, sticker)
  try {
    await useCheck(db, me, { purpose: 'unassign_ok', target: sticker, digits: PASS_DIGITS, given: body?.pass }, { env })
  } catch (e) {
    if (e instanceof HttpError && e.status !== 500) {
      throw new HttpError(400, 'This check has run out. Close this window and start again: a new code will be emailed.')
    }
    throw e
  }
  const { data, error } = await db.rpc('admin_remove_sticker_room', { p_code: sticker, p_actor: me.id, p_reason: reason, p_keep: body.keep })
  fail(error)
  return { sticker, fromId: data?.fromId ?? place.id, place: place.title, reason, kept: body.keep }
}
