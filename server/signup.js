// Sign-up, shared by the Express server and the Netlify Function. No emailed code: the account is made at once.
//   create  { email, password }  → creates the account (email marked confirmed); the browser then signs in with it
// Everyone who signs up is a tenant (landlords are registered by the main admin). The name starts as a guess from
// the email ("john.doe92@gmail.com" → "John Doe"); they can change it in Settings → Account.
import { HttpError } from './admin.js'
import { strongPassword, PASSWORD_MESSAGE } from './password.js'
import { checkDeliverable } from './emailCheck.js'

const HOURLY_LIMIT = 150 // new accounts per hour, across everyone: stops someone filling the database
const normalEmail = (v) => String(v ?? '').trim().toLowerCase()

export function nameFromEmail(email) {
  const local = String(email ?? '').split('@')[0]
  const words = local.replace(/\d+/g, ' ').split(/[._\-+\s]+/).filter((w) => w.length > 1)
  const name = words.map((w) => w[0].toUpperCase() + w.slice(1).toLowerCase()).join(' ')
  return (name || local).slice(0, 60)
}

export async function create(db, body) {
  const email = normalEmail(body?.email)
  const password = String(body?.password ?? '')
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email) || email.length > 254) throw new HttpError(400, 'Enter a valid email address.')
  if (!strongPassword(password, email)) throw new HttpError(400, PASSWORD_MESSAGE)
  await checkDeliverable(email) // typos like gmial.com: they could never get a password reset email

  const { data: taken, error: tErr } = await db.from('profiles').select('id').ilike('email', email.replace(/[\\%_]/g, '\\$&')).limit(1).maybeSingle() // any letter case
  if (tErr) throw tErr
  if (taken) throw new HttpError(409, 'An account with this email already exists. Please log in instead.')

  const since = new Date(Date.now() - 3_600_000).toISOString()
  const { count } = await db.from('profiles').select('id', { count: 'exact', head: true }).gte('created_at', since)
  if ((count ?? 0) >= HOURLY_LIMIT) throw new HttpError(429, 'Too many sign-ups right now. Please try again in a few minutes.')

  const created = await db.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { full_name: nameFromEmail(email) },
  })
  if (created.error) {
    if (/already|registered|exists/i.test(created.error.message)) {
      throw new HttpError(409, 'An account with this email already exists. Please log in instead.')
    }
    throw new HttpError(400, created.error.message)
  }
  return { ok: true }
}
