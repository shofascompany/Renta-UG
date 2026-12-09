// The QR code / 8-digit code on a house or room (database/70). Shared by Express and Netlify Functions.
//
//   POST /api/room/open { code } → { status, room? }
//     ok        the room is free: { name, house, location, type, rent, landlord }
//     reserved  the landlord already added a tenant there who has no account yet (same details shown)
//     taken     a tenant with an account lives there: nobody else can use the code until they leave
//     invalid   no such code       locked  too many wrong codes from this connection (+ minutes)
//     blank     a QR sticker the main admin hasn't given a room yet (database/71)
//     retired   a QR sticker that was replaced or deleted: it never works again
//
// Anyone can open it (they have no account yet), so wrong codes are counted per connection: 12 wrong ones lock it for
// 15 minutes. A right code never resets the count. Only a hash of the address is kept (login_failures, database/44).
import { createHash } from 'node:crypto'
import { HttpError } from './admin.js'

const MAX_FAILS = 12
const LOCK_MINUTES = 15
const NEEDS_DB = 'This needs a database update: run database/update_existing.sql in Supabase.'

const keyFor = (ip) => `room-ip:${createHash('sha256').update(`renta-room:${ip || 'unknown'}`).digest('hex').slice(0, 32)}`
const firstName = (name) => String(name ?? '').trim().split(/\s+/)[0] || null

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

async function wrongCode(db, key) {
  const { data } = await db.from('login_failures').select('fails, locked_until').eq('key', key).maybeSingle()
  const expired = data?.locked_until && new Date(data.locked_until).getTime() <= Date.now()
  const fails = (expired ? 0 : (data?.fails ?? 0)) + 1
  const locked = fails >= MAX_FAILS
  await db.from('login_failures').upsert({
    key,
    fails: locked ? 0 : fails,
    locked_until: locked ? new Date(Date.now() + LOCK_MINUTES * 60_000).toISOString() : null,
    updated_at: new Date().toISOString(),
  })
  return locked ? { status: 'locked', minutes: LOCK_MINUTES } : { status: 'invalid' }
}

export async function openRoom(db, body, ip) {
  const key = keyFor(ip)
  const minutes = await lockedFor(db, key)
  if (minutes) return { status: 'locked', minutes }

  const code = String(body?.code ?? '').replace(/\D/g, '')
  if (!/^[1-9]\d{7}$/.test(code)) return wrongCode(db, key)

  const { data: p, error } = await db
    .from('properties')
    .select('id, landlord_id, name, location, type, rent, rental_id')
    .eq('room_code', code)
    .maybeSingle()
  fail(error)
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
    db.from('tenants').select('user_id').eq('property_id', p.id).order('created_at').limit(1).maybeSingle(),
  ])
  for (const r of [landlord, rental, tenant]) fail(r.error)
  if (landlord.data?.role !== 'landlord' || !landlord.data.active) return wrongCode(db, key)

  return {
    status: !tenant.data ? 'ok' : tenant.data.user_id ? 'taken' : 'reserved',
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
