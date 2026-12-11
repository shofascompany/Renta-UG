// Text messages (SMS) to tenants through Africa's Talking: direct routes to MTN and Airtel in Uganda.
// Which notices are texted: payment receipts and answers ('payment'), rent reminders ('reminder', 'rent_due') and
// rental-time changes ('status'). Messages from the landlord ('general') are not texted, to keep costs down.
// Each notice is claimed once (sms_sent_at set first), so nobody is ever texted twice, even with two servers running.
//
// Off until these are set (Netlify → Environment variables, and .env on your computer):
//   AT_USERNAME   your Africa's Talking app username ("sandbox" for testing: no real SMS is sent)
//   AT_API_KEY    the API key of that app
//   AT_SENDER_ID  optional: your approved sender name, e.g. RENTAUG (without it, the default short code is used)
//   SMS_TYPES     optional: which notice types to text, comma separated (default: payment,reminder,rent_due,status)
// Africa's Talking charges per SMS from your prepaid balance (top up with MTN or Airtel Mobile Money).

const CATCH_UP = 6 * 60 * 60 * 1000 // after a restart, still text notices from the last 6 hours (not older ones)
const MAX_CHARS = 306 // two SMS parts at most

export const smsEnabled = (env = process.env) => Boolean(env.AT_USERNAME && env.AT_API_KEY)
const typesOf = (env) => (env.SMS_TYPES || 'payment,reminder,rent_due,status').split(',').map((s) => s.trim()).filter(Boolean)

// Any Ugandan way of writing a number → +2567XXXXXXXX (others: as typed, if already international)
export function smsNumber(phone) {
  const d = String(phone ?? '').replace(/\D/g, '')
  if (/^0?7\d{8}$/.test(d)) return `+256${d.slice(-9)}`
  if (/^2567\d{8}$/.test(d)) return `+${d}`
  if (/^\d{10,15}$/.test(d) && String(phone).trim().startsWith('+')) return `+${d}`
  return null
}

// "Renta UG: <title>: <body>", cut to two SMS parts
export function smsText(n) {
  const text = `Renta UG: ${n.title}: ${n.body}`.replace(/\s+/g, ' ').trim()
  return text.length <= MAX_CHARS ? text : `${text.slice(0, MAX_CHARS - 1)}…`
}

// Sends one SMS. Returns 'sent' or a short reason it was not.
export async function sendSms(to, message, env = process.env, fetchImpl = fetch) {
  const sandbox = env.AT_USERNAME === 'sandbox'
  const url = `https://api.${sandbox ? 'sandbox.' : ''}africastalking.com/version1/messaging`
  const body = new URLSearchParams({ username: env.AT_USERNAME, to, message })
  if (env.AT_SENDER_ID && !sandbox) body.set('from', env.AT_SENDER_ID)
  const res = await fetchImpl(url, {
    method: 'POST',
    headers: { apiKey: env.AT_API_KEY, Accept: 'application/json', 'Content-Type': 'application/x-www-form-urlencoded' },
    body,
  })
  if (!res.ok) return `failed: HTTP ${res.status}`
  const data = await res.json().catch(() => null)
  const r = data?.SMSMessageData?.Recipients?.[0]
  return r?.status === 'Success' ? 'sent' : `failed: ${r?.status || data?.SMSMessageData?.Message || 'no answer'}`.slice(0, 120)
}

// One round: text every new notice of the chosen types to the tenant's phone. Returns how many were sent.
export async function sendPendingSms(db, env = process.env) {
  if (!db || !smsEnabled(env)) return 0
  const { data, error } = await db
    .from('notifications')
    .update({ sms_sent_at: new Date().toISOString(), sms_status: 'sending' })
    .is('sms_sent_at', null)
    .in('type', typesOf(env))
    .gte('created_at', new Date(Date.now() - CATCH_UP).toISOString())
    .select('id, tenant_id, title, body')
  if (error) throw new Error(`sms: ${error.message}`)
  let sent = 0
  for (const n of data ?? []) {
    const { data: t } = await db.from('tenants').select('phone').eq('id', n.tenant_id).maybeSingle()
    const to = smsNumber(t?.phone)
    let status = 'no phone number'
    if (to) {
      try {
        status = await sendSms(to, smsText(n), env)
      } catch (e) {
        status = `failed: ${e.message}`.slice(0, 120)
      }
    }
    if (status === 'sent') sent++
    await db.from('notifications').update({ sms_status: status }).eq('id', n.id)
  }
  return sent
}

// Local server (`npm run server`): agreement reminders + SMS every 30 seconds. On Netlify: push-sweep, every minute.
export function startSmsAndReminders(db, env = process.env) {
  if (!db) return
  console.log(`  sms:      ${smsEnabled(env) ? 'enabled (Africa\'s Talking)' : 'disabled (AT_USERNAME / AT_API_KEY missing)'}`)
  let running = false
  async function tick() {
    if (running) return
    running = true
    try {
      await sendAgreementReminders(db)
      await sendPendingSms(db, env)
    } catch (e) {
      console.warn(`[sms] ${e.message}`)
    } finally {
      running = false
    }
  }
  tick()
  setInterval(tick, 30_000)
}

// Tenancy agreements ending soon: reminders to the landlord and the tenant (database/65, each sent once).
// Since database/77 agreements have no typed end date (they run for the whole stay), so this sends nothing.
export async function sendAgreementReminders(db) {
  if (!db) return 0
  const { data, error } = await db.rpc('agreement_reminders')
  if (error) throw new Error(`agreements: ${error.message}`)
  return data ?? 0
}
