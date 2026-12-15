// Netlify Function: a room's QR code / 8-digit code. Same as POST /api/room/open and /api/room/enter in server/index.js.
//   POST /api/room/open  { code } → { status, room?, mine? }
//   POST /api/room/enter { code, password } → { status: 'ok', accessToken, refreshToken } | { status: 'changed' }
//     (a room that already has a tenant: only the password of their account opens it)
// Logic in server/room.js.
// Needs SUPABASE_SERVICE_ROLE_KEY in Netlify → Site configuration → Environment variables (scope: Functions).
import { createClient } from '@supabase/supabase-js'
import { HttpError } from '../../server/admin.js'
import { openRoom, enterRoom } from '../../server/room.js'

const json = (body, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' } })

function urlFromKey(key) {
  try {
    const { ref } = JSON.parse(Buffer.from(key.split('.')[1], 'base64url').toString())
    return ref ? `https://${ref}.supabase.co` : null
  } catch {
    return null
  }
}

export default async (req, context) => {
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405)
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY
  const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL || (key && urlFromKey(key))
  if (!key || !url) return json({ error: 'Not set up yet. Add SUPABASE_SERVICE_ROLE_KEY to the Netlify environment variables.' }, 500)
  const opts = { auth: { persistSession: false, autoRefreshToken: false } }
  const db = createClient(url, key, opts)
  // Netlify gives the visitor's own address (it can't be faked with a header)
  const ip = context?.ip || req.headers.get('x-nf-client-connection-ip') || ''
  const step = new URL(req.url).pathname.split('/').filter(Boolean).at(-1)
  try {
    const body = await req.json().catch(() => ({}))
    if (step === 'enter') {
      // Second, throwaway client only for the password check, so the admin client never holds a user session
      return json(await enterRoom(db, createClient(url, key, opts), body, ip))
    }
    if (step !== 'open' && step !== 'room') return json({ error: 'Not found' }, 404)
    return json(await openRoom(db, body, ip, req.headers.get('authorization')))
  } catch (e) {
    if (!(e instanceof HttpError)) console.error(e)
    return json({ error: e instanceof HttpError ? e.message : 'Something went wrong. Please try again.' }, e.status || 500)
  }
}
