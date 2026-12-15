// Netlify Function: Continue with Google. Same as POST /api/auth/google/:step in server/index.js.
//   POST /api/auth/google/sign-in { credential }   → sign in / create the account / ask for the password to link
//   POST /api/auth/google/link    { ticket | credential } (signed in) → link Google to this account
//   POST /api/auth/google/unlink  (signed in)      → unlink Google
//   POST /api/auth/google/capture { credential } (signed in, first sign-in) → the Google email for finishing the account
//   POST /api/auth/google/room    { code, credential } → a room's sign-in page: only the tenant who lives there
// Logic in server/googleAuth.js. Needs (Netlify → Environment variables, scope: Functions):
//   SUPABASE_SERVICE_ROLE_KEY, GOOGLE_CLIENT_ID (the same Web client ID as VITE_GOOGLE_CLIENT_ID)
import { createClient } from '@supabase/supabase-js'
import { HttpError } from '../../server/admin.js'
import { googleAuth } from '../../server/googleAuth.js'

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
  if (!key || !url) return json({ error: 'Google sign-in is not set up yet. Use your email for now.' }, 503)
  const db = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } })

  const step = new URL(req.url).pathname.split('/').filter(Boolean).at(-1)
  try {
    const body = await req.json().catch(() => ({}))
    return json(
      await googleAuth(db, step, {
        body,
        authorization: req.headers.get('authorization'),
        origin: req.headers.get('origin'),
        // Netlify gives the visitor's own address (it can't be faked with a header)
        ip: context?.ip || req.headers.get('x-nf-client-connection-ip') || '',
      }),
    )
  } catch (e) {
    // googleAuth only throws HttpErrors with safe, friendly messages (never the token, never a stack trace)
    const status = e instanceof HttpError ? e.status : 500
    return json({ error: e instanceof HttpError ? e.message : 'Google sign-in did not work. Please try again, or use your email.' }, status)
  }
}
