// Replacing a room's QR sticker (database/70 + 71). The main admin gives each room its sticker ONCE; taking it off (so
// the room can get a new one) needs a 20-digit code that is emailed to the owner and entered here. Shared by the
// Express server and the Netlify Function (main admin only).
//   POST /api/admin/room-codes/request { propertyId }        → emails the 20-digit code → { sentTo, expiresAt, minutes }
//   POST /api/admin/room-codes/confirm { propertyId, code }  → right code: the old sticker stops working → { roomCode: null }
// Each 20-digit code is for one place, works once, for 15 minutes; 5 wrong tries and it is gone. Only its hash is kept.
import { createHash, randomInt, timingSafeEqual } from 'node:crypto'
import { HttpError } from './admin.js'
import { sendMail } from './mailer.js'
import { roomCodeChangeEmail } from './emailTemplates.js'

// Where the codes are sent (this file and roomStickers.js: replace 20 digits, make a batch 10, download 10, move 8). ROOM_CODE_EMAIL in the server's environment replaces it.
export const ROOM_CODE_OWNER = 'manyaabraham123@gmail.com'
export const CHANGE_MINUTES = 15
export const CHANGE_DIGITS = 20
export const MAX_TRIES = 5
export const RESEND_AFTER_S = 60
const HOURLY_LIMIT = 10 // codes asked for, across all places

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
const NEEDS_DB = 'This needs a database update: run database/update_existing.sql in Supabase.'

export const ownerEmail = (env) => String(env.ROOM_CODE_EMAIL || ROOM_CODE_OWNER).trim().toLowerCase()
export const randomDigits = (n) => Array.from({ length: n }, () => randomInt(10)).join('')
// Only a hash is kept; the service key in it means a copy of the table alone can't be used to guess codes
export const hashCode = (purpose, target, code, env) =>
  createHash('sha256').update(`${purpose}:${target}:${code}:${env.SUPABASE_SERVICE_ROLE_KEY || ''}`).digest('hex')
export function sameHash(savedHex, givenHex) {
  const a = Buffer.from(String(savedHex), 'hex')
  const b = Buffer.from(String(givenHex), 'hex')
  return a.length === b.length && timingSafeEqual(a, b)
}
const hashFor = (propertyId, code, env) => hashCode('renta-room-change', propertyId, code, env)

// "ma••••••@gmail.com": enough to recognise, without showing the whole address on the page
export function maskEmail(email) {
  const [name = '', domain = ''] = String(email).split('@')
  return `${name.slice(0, 2)}${'•'.repeat(Math.min(8, Math.max(3, name.length - 2)))}@${domain}`
}

export function fail(error) {
  if (!error) return
  if (/room_code|room_sticker|admin_release_room_code|admin_make_stickers|admin_move_sticker|admin_remove_sticker_room|schema cache|does not exist/i.test(error.message)) throw new HttpError(500, NEEDS_DB)
  throw new HttpError(400, error.message)
}

// A house or room with its full name ("Room 3 · Kira Rentals") and its landlord, for the emails
export async function findPlace(db, propertyId) {
  if (!UUID.test(String(propertyId ?? ''))) throw new HttpError(400, 'Choose a house or room.')
  const { data: p, error } = await db.from('properties').select('id, name, room_code, rental_id, landlord_id').eq('id', propertyId).maybeSingle()
  fail(error)
  if (!p) throw new HttpError(404, 'House or room not found.')
  const [rental, landlord] = await Promise.all([
    p.rental_id ? db.from('rentals').select('name').eq('id', p.rental_id).maybeSingle() : { data: null },
    db.from('profiles').select('full_name, email').eq('id', p.landlord_id).maybeSingle(),
  ])
  const house = rental.data?.name
  return {
    ...p,
    title: house && house !== p.name ? `${p.name} · ${house}` : p.name,
    landlord: landlord.data?.full_name || landlord.data?.email || '',
  }
}

const forget = (db, propertyId) => db.from('room_code_changes').delete().eq('property_id', propertyId)

export async function requestChange(db, me, body, { env = process.env, send = sendMail } = {}) {
  const p = await findPlace(db, body?.propertyId)
  if (!p.room_code) throw new HttpError(400, 'This place has no QR sticker yet. Scan a blank sticker to give it one.')

  const { data: waiting, error } = await db.from('room_code_changes').select('created_at').eq('property_id', p.id).maybeSingle()
  fail(error)
  const wait = waiting ? RESEND_AFTER_S - Math.floor((Date.now() - new Date(waiting.created_at).getTime()) / 1000) : 0
  if (wait > 0) throw new HttpError(429, `A code was just sent. You can ask for a new one in ${wait} seconds.`)
  const { count, error: cErr } = await db
    .from('room_code_changes')
    .select('property_id', { count: 'exact', head: true })
    .gt('created_at', new Date(Date.now() - 3_600_000).toISOString())
  fail(cErr)
  if ((count ?? 0) >= HOURLY_LIMIT) throw new HttpError(429, 'Too many codes were asked for in the last hour. Please try again later.')

  const code = randomDigits(CHANGE_DIGITS)
  const expiresAt = new Date(Date.now() + CHANGE_MINUTES * 60_000).toISOString()
  const { error: uErr } = await db.from('room_code_changes').upsert({
    property_id: p.id,
    code_hash: hashFor(p.id, code, env),
    expires_at: expiresAt,
    attempts: 0,
    requested_by: me.id,
    created_at: new Date().toISOString(),
  })
  fail(uErr)

  const to = ownerEmail(env)
  const { data: admin } = await db.from('profiles').select('full_name').eq('id', me.id).maybeSingle()
  try {
    await send({ to, ...roomCodeChangeEmail({ code, place: p.title, landlord: p.landlord, admin: admin?.full_name, minutes: CHANGE_MINUTES }) }, env)
  } catch (e) {
    await forget(db, p.id) // nothing was sent: they can ask again straight away
    throw e
  }
  return { sentTo: maskEmail(to), expiresAt, minutes: CHANGE_MINUTES }
}

export async function confirmChange(db, me, body, { env = process.env } = {}) {
  const p = await findPlace(db, body?.propertyId)
  const code = String(body?.code ?? '').replace(/\D/g, '')
  if (code.length !== CHANGE_DIGITS) throw new HttpError(400, 'Enter all 20 digits of the code from the email.')

  const { data: row, error } = await db.from('room_code_changes').select('code_hash, expires_at, attempts').eq('property_id', p.id).maybeSingle()
  fail(error)
  if (!row || new Date(row.expires_at).getTime() <= Date.now()) {
    if (row) await forget(db, p.id)
    throw new HttpError(400, 'This code has expired, or none was sent for this place. Ask for a new one.')
  }
  if (!sameHash(row.code_hash, hashFor(p.id, code, env))) {
    const tries = (row.attempts ?? 0) + 1
    if (tries >= MAX_TRIES) {
      await forget(db, p.id)
      throw new HttpError(429, 'Too many wrong codes. Ask for a new one.')
    }
    await db.from('room_code_changes').update({ attempts: tries }).eq('property_id', p.id)
    const left = MAX_TRIES - tries
    throw new HttpError(400, `That code is not right. ${left} ${left === 1 ? 'try' : 'tries'} left.`)
  }

  await forget(db, p.id) // works once
  const { error: rErr } = await db.rpc('admin_release_room_code', { p_property_id: p.id, p_actor: me.id })
  fail(rErr)
  return { roomCode: null, roomCodeAt: null } // the room can now be given a new blank sticker
}
