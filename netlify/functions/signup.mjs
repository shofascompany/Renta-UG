// Netlify Function: sign up. Same as POST /api/signup/create in server/index.js.
//   POST /api/signup/create  { email, password } → creates the account at once (no emailed code); the app then signs in
// Needs (Netlify → Environment variables, scope: Functions): SUPABASE_SERVICE_ROLE_KEY
import { createClient } from '@supabase/supabase-js'
import { HttpError } from '../../server/admin.js'
import { create } from '../../server/signup.js'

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
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405)
  const step = new URL(req.url).pathname.split('/').filter(Boolean).at(-1)
  // Older versions of the app asked for an emailed code: there is none any more
  if (step !== 'create') return json({ error: 'Sign-up has changed. Reload the page and try again.' }, 410)

  const key = process.env.SUPABASE_SERVICE_ROLE_KEY
  const url = process.env.SUPABASE_URL || process.env.VITE_SUPABASE_URL || (key && urlFromKey(key))
  if (!key || !url) return json({ error: 'Sign-up is not set up yet. Add SUPABASE_SERVICE_ROLE_KEY to the Netlify environment variables.' }, 500)
  const db = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } })

  try {
    const body = await req.json().catch(() => ({}))
    return json(await create(db, body))
  } catch (e) {
    if (!(e instanceof HttpError)) console.error(e)
    return json({ error: e.message || 'Server error' }, e.status || 500)
  }
}
