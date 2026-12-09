// Netlify Function: the main admin's landlord / account management on the live site.
//   POST   /api/admin/landlords       → register a landlord (first sign-in without a password)
//   PATCH  /api/admin/landlords/:id   → edit, reset password, suspend / reactivate
//   DELETE /api/admin/users/:id       → delete an account ({ force: true } = any account, Danger zone)
//   POST   /api/admin/clear           → archive everything, then delete every landlord + tenant
//   POST   /api/admin/health          → run every system check now
//   POST   /api/admin/room-codes/request | confirm → replace a room's QR sticker with the emailed 20-digit code
//   POST   /api/admin/room-codes/stickers-request | stickers-confirm → 200 blank QR stickers with the emailed 10-digit code
//   POST   /api/admin/room-codes/download-request | download-confirm → download one sticker with the emailed 10-digit code
//   POST   /api/admin/room-codes/move-request | move-confirm → move a sticker to another room with the emailed 8-digit code
//   POST   /api/admin/room-codes/unassign-request | unassign-verify | unassign-confirm → take the room off a sticker with
//          the emailed 6-digit code, then say why and whether the sticker is kept (blank) or deleted
// Same rules as the Express server (both use server/admin.js, server/roomCodes.js and server/roomStickers.js).
// Needs SUPABASE_SERVICE_ROLE_KEY in Netlify → Site configuration → Environment variables (scope: Functions).
import { createClient } from '@supabase/supabase-js'
import { HttpError, requireSuperadmin, createLandlord, updateLandlord, deleteUser, archiveAndClear } from '../../server/admin.js'
import { runHealthCheck, reportServerError } from '../../server/health.js'
import { requestChange, confirmChange } from '../../server/roomCodes.js'
import {
  requestBatch,
  confirmBatch,
  requestDownload,
  confirmDownload,
  requestMove,
  confirmMove,
  requestUnassign,
  verifyUnassign,
  confirmUnassign,
} from '../../server/roomStickers.js'

const ROOM_CODE_STEPS = {
  request: requestChange,
  confirm: confirmChange,
  'stickers-request': requestBatch,
  'stickers-confirm': confirmBatch,
  'download-request': requestDownload,
  'download-confirm': confirmDownload,
  'move-request': requestMove,
  'move-confirm': confirmMove,
  'unassign-request': requestUnassign,
  'unassign-verify': verifyUnassign,
  'unassign-confirm': confirmUnassign,
}

const json = (body, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } })

function urlFromKey(key) {
  try {
    const { ref } = JSON.parse(Buffer.from(key.split('.')[1], 'base64url').toString())
    return ref ? `https://${ref}.supabase.co` : null
  } catch {
    return null
  }
}

export default async (req) => {
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY
  const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL || (key && urlFromKey(key))
  if (!key || !url) {
    return json({ error: 'Admin actions are not set up yet. Add SUPABASE_SERVICE_ROLE_KEY to the Netlify environment variables.' }, 500)
  }
  const db = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } })

  // Works with both the original path (/api/admin/...) and the rewritten one (/.netlify/functions/admin/...)
  const route = new URL(req.url).pathname.match(/\/(landlords|users|clear|health|room-codes)(?:\/([^/]+))?\/?$/)
  const [, resource, id] = route ?? []

  try {
    const me = await requireSuperadmin(db, req.headers.get('authorization'))
    const body = await req.json().catch(() => ({}))

    if (req.method === 'POST' && resource === 'landlords' && !id) return json(await createLandlord(db, body))
    if (req.method === 'PATCH' && resource === 'landlords' && id) return json(await updateLandlord(db, id, body))
    if (req.method === 'DELETE' && resource === 'users' && id) return json(await deleteUser(db, me.id, id, body))
    if (req.method === 'POST' && resource === 'clear') return json(await archiveAndClear(db, me.id, body))
    if (req.method === 'POST' && resource === 'health') return json(await runHealthCheck(db, process.env, 'manual'))
    if (req.method === 'POST' && resource === 'room-codes' && Object.hasOwn(ROOM_CODE_STEPS, id)) return json(await ROOM_CODE_STEPS[id](db, me, body))
    return json({ error: 'Not found' }, 404)
  } catch (e) {
    if (!(e instanceof HttpError)) {
      console.error(e)
      await reportServerError(db, `admin ${req.method} ${resource ?? ''}`, e)
    }
    return json({ error: e.message || 'Server error' }, e.status || 500)
  }
}
