// Utilities (database/79): who pays one, how often, what an amount pays for, and where a tenant stands with it, day by
// day. Worked out exactly as the database does, so a page never shows days the database would not give.
// Days are 'YYYY-MM-DD' and months 'YYYY-MM', counted in Kampala time (public.kampala_today).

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
// Whole months as days, months in a row joined: {2026-10, 2026-12, 2027-01} →
// [{ from: '2026-10-01', to: '2026-10-31' }, { from: '2026-12-01', to: '2027-01-31' }] (first and last day, both paid)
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
// Those days in full, like rent (rangesText): "1 December 2026 – 1 February 2027" (December and January);
// months apart: "1 Oct 2026 – 1 Nov 2026, 1 Dec 2026 – 1 Jan 2027"
export const periodDates = (periods, short = 'auto') => rangesText(periodRuns(periods), short)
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

// ── How often a utility is paid (utilities.frequency) ──
// The amount is for one period. A month is always 31 days and a year 12 of them (372 days), as for rent (database/85).
const MONTH_DAYS = 31
export const FREQUENCIES = [
  { value: 'daily', label: 'Every day', days: 1, per: 'a day' },
  { value: 'weekly', label: 'Every week', days: 7, per: 'a week' },
  { value: 'monthly', label: 'Every month', days: MONTH_DAYS, per: 'a month' },
  { value: 'quarterly', label: 'Every 3 months', days: 3 * MONTH_DAYS, per: 'every 3 months' },
  { value: 'half_yearly', label: 'Every 6 months', days: 6 * MONTH_DAYS, per: 'every 6 months' },
  { value: 'yearly', label: 'Every year', days: 12 * MONTH_DAYS, per: 'a year' },
]
const FREQ = Object.fromEntries(FREQUENCIES.map((f) => [f.value, f]))
// A utility's frequency (none saved yet = every month)
export const frequencyOf = (u) => FREQ[u?.frequency] ?? FREQ.monthly
// "a month", "a week", "every 3 months"
export const perText = (u) => frequencyOf(u).per
// The least amount a utility can have: UGX 100, and at least UGX 1 a day (public.save_utility)
export const minUtilityAmount = (frequency) => Math.max(100, (FREQ[frequency] ?? FREQ.monthly).days)

// ── Days ('YYYY-MM-DD'), counted as whole days ──
const DAY_MS = 86400000
const dayNum = (s) => {
  const [y, m, d] = String(s).slice(0, 10).split('-').map(Number)
  return Math.round(Date.UTC(y, m - 1, d) / DAY_MS)
}
const dayStr = (n) => new Date(n * DAY_MS).toISOString().slice(0, 10)
export const addDays = (day, n) => dayStr(dayNum(day) + n)
// Days from a to b, both counted: '2026-12-01', '2026-12-30' → 30
export const daysBetween = (a, b) => dayNum(b) - dayNum(a) + 1
// The date shown for the end of days paid, like rent: the day after the last day paid ('2027-01-31' → '2027-02-01':
// paid from 1 January for a month → "paid up to 1 February"). None → null.
export const dayAfter = (last) => (last ? addDays(last, 1) : null)

// What an amount pays for, and the other way round (whole days; a part of a day is not counted):
// UGX 45,000 of UGX 30,000 a month → 45 days. 45 days of it → UGX 45,000.
export const daysFor = (u, amount) =>
  u?.amount > 0 && amount > 0 ? Math.floor((Math.floor(Number(amount)) * frequencyOf(u).days) / u.amount) : 0
export const amountForDays = (u, days) => (u?.amount > 0 && days > 0 ? Math.ceil((days * u.amount) / frequencyOf(u).days) : 0)

// "17 days" (every day) · "2 weeks 3 days" (every week) · "1 month 15 days" · "1 year 2 months" (every year)
export function durationText(days, u) {
  const n = Math.max(0, Math.floor(Number(days) || 0))
  const part = (k, word) => (k ? `${k} ${word}${k === 1 ? '' : 's'}` : '')
  const f = frequencyOf(u).value
  let parts
  if (f === 'daily') parts = [part(n, 'day')]
  else if (f === 'weekly') parts = [part(Math.floor(n / 7), 'week'), part(n % 7, 'day')]
  else if (f === 'yearly') {
    const year = 12 * MONTH_DAYS
    parts = [part(Math.floor(n / year), 'year'), part(Math.floor((n % year) / MONTH_DAYS), 'month'), part(n % MONTH_DAYS, 'day')]
  } else parts = [part(Math.floor(n / MONTH_DAYS), 'month'), part(n % MONTH_DAYS, 'day')]
  return parts.filter(Boolean).join(' ') || '0 days'
}

// ── The days a payment pays for ──
// covers: 'YYYY-MM-DD/YYYY-MM-DD' (first and last day, both paid). A payment made before days were counted has only
// its months (periods: whole calendar months).
export function rangesOf(p) {
  if (p?.covers?.length) {
    return p.covers
      .map((c) => String(c).split('/'))
      .filter(([a, b]) => a && b)
      .map(([from, to]) => ({ from, to }))
      .sort((x, y) => (x.from < y.from ? -1 : 1))
  }
  return periodRuns(p?.periods)
}
// How many days a payment pays for
export const paymentDays = (p) => (p?.days > 0 ? p.days : rangesOf(p).reduce((s, r) => s + daysBetween(r.from, r.to), 0))
// Days in full, like rent: from the first day to the day after the last day paid (public.utility_covers_text).
// 1–31 January paid: "1 January 2027 – 1 February 2027" · one day, 13 December: "13 December 2026 – 14 December 2026" ·
// apart: "1 Oct 2026 – 1 Nov 2026, 1 Dec 2026 – 1 Jan 2027"
// short: true = "1 Dec 2026", false = "1 December 2026", 'auto' (default) = long for one stretch, short for several
export function rangesText(ranges, short = 'auto') {
  const list = (ranges ?? []).filter((r) => r?.from && r?.to)
  if (!list.length) return '—'
  const brief = short === 'auto' ? list.length > 1 : Boolean(short)
  return list.map((r) => `${fullDate(r.from, brief)} – ${fullDate(dayAfter(r.to), brief)}`).join(', ')
}
// The days one payment pays for, in full
export const coverText = (p, short = 'auto') => rangesText(rangesOf(p), short)
// How long one payment pays for: "1 month 15 days" (a payment of whole calendar months: "2 months")
export function paymentDuration(p, u) {
  if (!p?.covers?.length && p?.periods?.length) return monthCount(new Set(p.periods).size)
  return durationText(paymentDays(p), u)
}

// Ranges joined into the fewest stretches (days next to each other become one)
function merge(ranges) {
  const out = []
  for (const r of ranges.map((x) => ({ from: x.from, to: x.to })).sort((a, b) => (a.from < b.from ? -1 : 1))) {
    const last = out.at(-1)
    if (last && dayNum(r.from) <= dayNum(last.to) + 1) {
      if (r.to > last.to) last.to = r.to
    } else out.push(r)
  }
  return out
}
// The days not in `taken` from day a to day b, oldest first
function freeBetween(taken, a, b) {
  const out = []
  let at = a
  for (const r of taken) {
    if (at > b) break
    if (r.to < at) continue
    if (r.from > at) out.push({ from: at, to: r.from <= b ? addDays(r.from, -1) : b })
    if (r.to >= at) at = addDays(r.to, 1)
  }
  if (at <= b) out.push({ from: at, to: b })
  return out
}
const countDays = (ranges) => ranges.reduce((s, r) => s + daysBetween(r.from, r.to), 0)
const inside = (ranges, day) => ranges.find((r) => r.from <= day && day <= r.to) ?? null

// ── A tenant and one utility ──
// The first day they owe it: the day it started, or the day they moved in, whichever is later (public.utility_first_day)
export function firstDayFor(u, tenant) {
  const start = String(u?.startsOn ?? '').slice(0, 10)
  const movedIn = tenant?.leaseStart ? String(tenant.leaseStart).slice(0, 10) : tenant?.createdAt ? kampalaDay(tenant.createdAt) : ''
  const day = start > movedIn ? start : movedIn
  return day || kampalaDay()
}
// The last day a payment made today may pay for: one year (12 months, 372 days) from today (public.utility_take_days)
export const lastDayToPay = (t = Date.now()) => addDays(kampalaDay(t), 12 * MONTH_DAYS)

// Where a tenant stands with one utility today. payments: their payments of this utility (any status).
// Every payment pays for days, oldest unpaid days first. When the days paid run out, one more period is owed: from the
// first day not paid, as long as the utility is paid (a month: 31 days). Days missed before that are owed too.
// → { first, today, now: 'paid' | 'waiting' | 'due' | 'later' (not owed yet) | 'off' (paused),
//     paid: [ranges confirmed], waiting: [ranges waiting], owed: [ranges owed now], owedDays, owedAmount,
//     upTo: the last day paid (of the days paid that run to today, else the last before today; shown as dayAfter(upTo))
//     | null, ahead: days paid after today }
export function utilityState(u, tenant, payments = [], t = Date.now()) {
  const today = kampalaDay(t)
  const first = firstDayFor(u, tenant)
  const paid = merge(payments.filter((p) => p.status === 'confirmed').flatMap(rangesOf))
  const waiting = merge(payments.filter((p) => p.status === 'pending').flatMap(rangesOf))
  const taken = merge([...paid, ...waiting])
  const off = u?.active === false
  let now
  if (off) now = 'off'
  else if (first > today) now = 'later'
  else if (inside(paid, today)) now = 'paid'
  else if (inside(waiting, today)) now = 'waiting'
  else now = 'due'

  let owed = []
  if (now !== 'off' && now !== 'later') {
    let dueTo = today
    if (now === 'due') {
      // One period from the day the days paid ran out (or from the first day)
      const before = taken.filter((r) => r.to < today).at(-1)
      const from = before && before.to >= first ? addDays(before.to, 1) : first
      const unit = frequencyOf(u).days
      const periods = Math.floor((dayNum(today) - dayNum(from)) / unit) + 1
      dueTo = addDays(from, periods * unit - 1)
    }
    owed = freeBetween(taken, first, dueTo)
  }
  const owedDays = countDays(owed)
  const run = inside(paid, today)
  const upTo = run ? run.to : (paid.filter((r) => r.to < today).at(-1)?.to ?? null)
  const ahead = countDays(paid.filter((r) => r.to > today).map((r) => ({ from: r.from > today ? r.from : addDays(today, 1), to: r.to })))
  return { first, today, now, paid, waiting, owed, owedDays, owedAmount: amountForDays(u, owedDays), upTo, ahead }
}

// The days the next payment of `days` days pays for: the oldest days not paid (or waiting) yet, from the first day
// (public.utility_take_days). → { ranges, last, tooFar: it would pay more than a year ahead }
export function takeDays(u, tenant, payments = [], days = 1, t = Date.now()) {
  const n = Math.floor(Number(days) || 0)
  if (n < 1) return { ranges: [], last: null, tooFar: false }
  const taken = merge(payments.filter((p) => p.status === 'confirmed' || p.status === 'pending').flatMap(rangesOf))
  const ranges = []
  let left = n
  let at = firstDayFor(u, tenant)
  for (const r of taken) {
    if (!left) break
    if (r.to < at) continue
    if (r.from > at) {
      const take = Math.min(left, daysBetween(at, addDays(r.from, -1)))
      ranges.push({ from: at, to: addDays(at, take - 1) })
      left -= take
    }
    at = addDays(r.to, 1)
  }
  if (left) ranges.push({ from: at, to: addDays(at, left - 1) })
  const last = ranges.at(-1).to
  return { ranges, last, tooFar: last > lastDayToPay(t) }
}
// The most days that can be paid now (up to a year ahead), and what they cost
export function mostToPay(u, tenant, payments = [], t = Date.now()) {
  const taken = merge(payments.filter((p) => p.status === 'confirmed' || p.status === 'pending').flatMap(rangesOf))
  const days = countDays(freeBetween(taken, firstDayFor(u, tenant), lastDayToPay(t)))
  return { days, amount: amountForDays(u, days) }
}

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
