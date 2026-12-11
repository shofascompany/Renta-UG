// Utilities (database/79): who pays one, and where a tenant stands with it, month by month. Worked out exactly as
// the database does, so a page never says a month is owed when the database would refuse to take it.
// Months are 'YYYY-MM', counted in Kampala time (public.kampala_today).

const KAMPALA = new Intl.DateTimeFormat('en-CA', { timeZone: 'Africa/Kampala', year: 'numeric', month: '2-digit', day: '2-digit' })
export const kampalaDay = (t = Date.now()) => KAMPALA.format(new Date(t))
export const kampalaMonth = (t = Date.now()) => kampalaDay(t).slice(0, 7)

export function addMonths(month, n) {
  const [y, m] = String(month).split('-').map(Number)
  const total = y * 12 + (m - 1) + n
  return `${Math.floor(total / 12)}-${String((total % 12) + 1).padStart(2, '0')}`
}
// Every month from a to b, both included (none if a is after b)
export function monthsBetween(a, b) {
  const out = []
  for (let m = a; m <= b && out.length < 600; m = addMonths(m, 1)) out.push(m)
  return out
}
const monthDate = (m) => {
  const [y, mo] = String(m).split('-').map(Number)
  return new Date(y, mo - 1, 1)
}
export const monthLong = (m) => (m ? monthDate(m).toLocaleDateString('en-GB', { month: 'long', year: 'numeric' }) : '—')
export const monthShort = (m) => (m ? monthDate(m).toLocaleDateString('en-GB', { month: 'short', year: 'numeric' }) : '—')

// "January 2027" · "Jan 2027 – Mar 2027" (months in a row) · "Jan 2027, Mar 2027"
export function monthsText(periods) {
  const list = [...new Set(periods ?? [])].sort()
  if (!list.length) return '—'
  if (list.length === 1) return monthLong(list[0])
  const inRow = list.every((m, i) => i === 0 || addMonths(list[i - 1], 1) === m)
  return inRow ? `${monthShort(list[0])} – ${monthShort(list.at(-1))}` : list.map(monthShort).join(', ')
}
export const monthCount = (n) => `${n} month${n === 1 ? '' : 's'}`

// ── Full dates: day, month and year ──
const LONG = { day: 'numeric', month: 'long', year: 'numeric' }
const SHORT = { day: 'numeric', month: 'short', year: 'numeric' }
// "11 December 2026" (short: "11 Dec 2026"). A plain day ('YYYY-MM-DD') stays that day anywhere; a moment is read
// in Kampala time.
export function fullDate(d, short = false) {
  if (!d) return '—'
  const s = String(d)
  const opts = short ? SHORT : LONG
  if (/^\d{4}-\d{2}-\d{2}$/.test(s)) return new Date(`${s}T12:00:00Z`).toLocaleDateString('en-GB', { ...opts, timeZone: 'UTC' })
  const t = new Date(s)
  return Number.isNaN(t.getTime()) ? '—' : t.toLocaleDateString('en-GB', { ...opts, timeZone: 'Africa/Kampala' })
}
// The first and the last day of a month: '2026-12' → '2026-12-01', '2026-12-31'
export const monthStart = (m) => `${m}-01`
export function monthEnd(m) {
  const [y, mo] = String(m).split('-').map(Number)
  return `${m}-${String(new Date(Date.UTC(y, mo, 0)).getUTCDate()).padStart(2, '0')}`
}
// The days a payment covers: "1 December 2026 – 31 January 2027" (months in a row);
// months apart: "1 Oct 2026 – 31 Oct 2026, 1 Dec 2026 – 31 Dec 2026".
// short: true = "1 Dec 2026", false = "1 December 2026", 'auto' (default) = long for one stretch, short for several
export function periodRuns(periods) {
  const list = [...new Set(periods ?? [])].sort()
  const runs = []
  for (const m of list) {
    const last = runs.at(-1)
    if (last && addMonths(last.to, 1) === m) last.to = m
    else runs.push({ from: m, to: m })
  }
  return runs.map((r) => ({ from: monthStart(r.from), to: monthEnd(r.to) }))
}
export function periodDates(periods, short = 'auto') {
  const runs = periodRuns(periods)
  if (!runs.length) return '—'
  const brief = short === 'auto' ? runs.length > 1 : Boolean(short)
  return runs.map((r) => `${fullDate(r.from, brief)} – ${fullDate(r.to, brief)}`).join(', ')
}
// The last day of a month, in full: '2026-12' → "31 December 2026"
export const monthEndText = (m, short = false) => (m ? fullDate(monthEnd(m), short) : '—')
// The first day of a month, in full: '2026-12' → "1 December 2026"
export const monthStartText = (m, short = false) => (m ? fullDate(monthStart(m), short) : '—')

// ── Who pays a utility ──
// Mirrors public.utility_applies: no rentals and no houses chosen = every tenant
export function utilityApplies(u, property) {
  if (!u || !property) return false
  const rentals = u.rentalIds ?? []
  const houses = u.propertyIds ?? []
  if (!rentals.length && !houses.length) return true
  return houses.includes(property.id) || (property.rentalId != null && rentals.includes(property.rentalId))
}
// "Every tenant" · "Kira Rentals, Room 4" · "Kira Rentals, Room 4 and 2 more" (names from the caller)
export function payersText(u, { rentalName, placeName }) {
  const rentals = (u.rentalIds ?? []).map(rentalName).filter(Boolean)
  const houses = (u.propertyIds ?? []).map(placeName).filter((n) => n && n !== '—')
  const all = [...rentals, ...houses]
  if (!all.length) return 'Every tenant'
  return all.length <= 2 ? all.join(', ') : `${all.slice(0, 2).join(', ')} and ${all.length - 2} more`
}

// ── A tenant and one utility ──
// The first month they owe it: the month it started, or the month they moved in, whichever is later
// (public.utility_first_month)
export function firstMonthFor(u, tenant) {
  const start = String(u?.startsOn ?? '').slice(0, 10)
  const movedIn = tenant?.leaseStart ? String(tenant.leaseStart).slice(0, 10) : tenant?.createdAt ? kampalaDay(tenant.createdAt) : ''
  const day = start > movedIn ? start : movedIn
  return (day || kampalaDay()).slice(0, 7)
}

// Where a tenant stands with one utility right now. payments: their payments of this utility (any status).
// → { first, month, paid: Set, waiting: Set, owed: [months up to this one, not paid or waiting],
//     thisMonth: 'paid' | 'waiting' | 'due' | 'later' (not owed yet) | 'off' (paused), ahead: months paid after this one }
export function utilityState(u, tenant, payments = [], t = Date.now()) {
  const month = kampalaMonth(t)
  const first = firstMonthFor(u, tenant)
  const paid = new Set()
  const waiting = new Set()
  for (const p of payments) {
    if (p.status === 'confirmed') p.periods.forEach((m) => paid.add(m))
    else if (p.status === 'pending') p.periods.forEach((m) => waiting.add(m))
  }
  const off = u?.active === false
  const owed = off ? [] : monthsBetween(first, month).filter((m) => !paid.has(m) && !waiting.has(m))
  const thisMonth = off ? 'off' : paid.has(month) ? 'paid' : waiting.has(month) ? 'waiting' : first > month ? 'later' : 'due'
  const ahead = [...paid].filter((m) => m > month).length
  return { first, month, paid, waiting, owed, thisMonth, ahead }
}

// The months the next payment of `count` months pays for: the oldest not paid (or waiting) yet, from the first
// month, never more than 12 months ahead (public.utility_free_months). Fewer than count = that goes too far ahead.
export function nextMonths(u, tenant, payments = [], count = 1, t = Date.now()) {
  const { first, paid, waiting } = utilityState(u, tenant, payments, t)
  const last = addMonths(kampalaMonth(t), 12)
  const out = []
  for (let m = first; m <= last && out.length < count; m = addMonths(m, 1)) {
    if (!paid.has(m) && !waiting.has(m)) out.push(m)
  }
  return out
}
// How many months can still be paid now (the most is 12 per payment)
export const monthsLeftToPay = (u, tenant, payments = [], t = Date.now()) => Math.min(12, nextMonths(u, tenant, payments, 24, t).length)

// ── A payment ──
export const PAYMENT_STATUS = {
  pending: { label: 'Waiting', tone: 'amber' },
  confirmed: { label: 'Confirmed', tone: 'emerald' },
  rejected: { label: 'Not confirmed', tone: 'red' },
  cancelled: { label: 'Cancelled', tone: 'slate' },
}
// "Mobile money · MTN", "Bank", "Cash"
export function utilityMethodText(p) {
  if (p?.method === 'mobile_money') return `Mobile money${p.network ? ` · ${{ mtn: 'MTN', airtel: 'Airtel' }[p.network] ?? p.network}` : ''}`
  return p?.method === 'bank' ? 'Bank' : 'Cash'
}
// As written on the receipt: "MTN Mobile Money", "Bank transfer", "Cash"
export function utilityReceiptMethod(p) {
  if (p?.method === 'mobile_money') return { mtn: 'MTN Mobile Money', airtel: 'Airtel Money' }[p.network] ?? 'Mobile money'
  return p?.method === 'bank' ? 'Bank transfer' : 'Cash'
}
// A payment's own full page (views/UtilityPaymentView.vue), for 'tenant' | 'landlord' | 'superadmin'
export function utilityPaymentLink(id, role, query) {
  const base = role === 'tenant' ? '/tenant/utilities' : role === 'superadmin' ? '/admin2026/utilities' : '/landlord/utilities'
  return query ? { path: `${base}/payment/${id}`, query } : `${base}/payment/${id}`
}
// How it was paid is shown only for mobile money and bank; anything else shows nothing
export const showsMethod = (p) => p?.method === 'mobile_money' || p?.method === 'bank'
// "Mobile money · MTN", "Bank", or '' (in a list)
export const utilityPaidWith = (p) => (showsMethod(p) ? utilityMethodText(p) : '')
