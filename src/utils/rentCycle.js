// Rent cycles: one month at a time. The first month starts on the day of the first payment (chosen by
// the landlord). Each next month runs on from the day the last one ended. Days after the end that are
// not paid for yet are DEBT DAYS: when the tenant pays, they are taken from that next month.
import { DAY_MS, daysLeftAt, rentEnds, ugandaDay } from './exactTime.js'

const DAY = 86_400_000

export const isoDay = (d) => {
  const x = new Date(d)
  return `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}`
}
const at = (s) => new Date(`${String(s).slice(0, 10)}T00:00:00`)
const day = (s) => String(s).slice(0, 10)
export const daysBetween = (from, to) => Math.round((at(to) - at(from)) / DAY) // to − from

export function addDays(d, n) {
  const x = new Date(d)
  x.setDate(x.getDate() + n)
  return x
}
const plusDays = (iso, n) => isoDay(addDays(at(iso), n))

// ── A rent month is a calendar month, never shorter than 30 days (the same as the database, database/90) ──
// It runs to the same date of the next month: paid on 30 June 2026 for 1 month → paid up to 30 July 2026; for 6 months
// → 30 December 2026. A month through February would be shorter, so it is 30 days and runs into March: 10 February →
// 12 March (2027), and the months after run on from there (12 March → 12 April). A month that starts on a date the next
// month does not have ends on that month's last day, and the one after it is back on the day the rental time started:
// 31 March → 30 April → 31 May.
// Shown, each month starts the day after the one before it ended (ended on 10 February → the next starts on
// 11 February); the first month of the rental time starts on the day it started (shownStart).
// Months counted before calendar months (30 days each) keep the time they gave: OLD_MONTH_DAYS.
export const OLD_MONTH_DAYS = 30
export const SHORTEST_MONTH = 30
const pad = (n) => String(n).padStart(2, '0')
const daysInMonth = (y, m) => new Date(Date.UTC(y, m, 0)).getUTCDate() // m: 1–12
// A day plus n calendar months, kept within the month it lands in (31 Jan + 1 month = 28 Feb), as the database does
export function plusMonths(iso, n) {
  const [y, m, d] = day(iso).split('-').map(Number)
  const t = y * 12 + (m - 1) + n
  const yy = Math.floor(t / 12)
  const mm = t - yy * 12 + 1
  return `${yy}-${pad(mm)}-${pad(Math.min(d, daysInMonth(yy, mm)))}`
}
// Whole calendar months from one day to another (0 when `to` is before `from`)
export function monthsBetween(from, to) {
  if (!from || !to || day(to) < day(from)) return 0
  const [y1, m1] = day(from).split('-').map(Number)
  const [y2, m2] = day(to).split('-').map(Number)
  const n = (y2 - y1) * 12 + (m2 - m1)
  return plusMonths(from, n) > day(to) ? n - 1 : n
}
// Is `d` one of the dates the months run on from `anchor` (anchor plus whole months, kept within the month)?
export const onAnchor = (d, anchor) => Boolean(d && anchor) && day(anchor) <= day(d) && plusMonths(anchor, monthsBetween(anchor, d)) === day(d)
// The date a tenant's months run on from (database/82): their rent date (rentAnchor, set when their paid-up-to date was
// not on their start date's), or the day their rental time started. No paid time yet: their start day.
export const anchorOf = (tenant) =>
  tenant?.leaseEnd && tenant?.rentAnchor ? day(tenant.rentAnchor) : tenant?.leaseStart ? day(tenant.leaseStart) : null
// The anchor of a new month that starts on `from`: the tenant's, or, when `from` is off its dates, `from` itself (the
// months after it keep that date, as the database does)
export const anchorFor = (from, anchor) => (onAnchor(from, anchor) ? day(anchor) : day(from))

// The day a rent month that starts on `start` ends. anchor: the date the months run on from (anchorOf), so a month that
// had to end early is followed by one back on its date. A start that is not one of those dates: simply one month later.
// Never less than 30 days (a month through February: 30 days, into March).
export function monthEnd(start, anchor = null) {
  const s = day(start)
  const e = calendarEnd(s, anchor)
  return daysBetween(s, e) < SHORTEST_MONTH ? plusDays(s, SHORTEST_MONTH) : e
}
// The same date of the next month (on from the anchor's dates when `start` is one of them), before the 30-day rule
function calendarEnd(start, anchor) {
  const s = day(start)
  if (anchor && day(anchor) <= s) {
    const n = monthsBetween(anchor, s)
    if (plusMonths(anchor, n) === s) return plusMonths(anchor, n + 1)
  }
  return plusMonths(s, 1)
}
// The day the rent month that ends on `end` began: one of the anchor's dates (also a month through February saved
// before the 30-day rule), or 30 days before (a month through February), or else simply one month before
export function monthStart(end, anchor = null) {
  const e = day(end)
  if (anchor && day(anchor) < e) {
    const n = monthsBetween(anchor, e)
    if (n >= 1 && plusMonths(anchor, n) === e) {
      const s = plusMonths(anchor, n - 1)
      if (monthEnd(s, anchor) === e || calendarEnd(s, anchor) === e) return s
    }
  }
  const short = plusDays(e, -SHORTEST_MONTH)
  if (daysBetween(short, calendarEnd(short, anchorFor(short, anchor))) < SHORTEST_MONTH) return short
  return plusMonths(e, -1)
}
// The day a month (or the rental time a payment bought) is shown to start on: the day after the time before it ended,
// so a month that ended on 10 February is followed by one that starts on 11 February. The first one of the rental time
// starts on its own day (firstDay: the day the rental time started), and time of no days stays on its day.
export const shownStart = (from, firstDay = null, days = 1) =>
  !from ? from : days > 0 && day(from) !== (firstDay ? day(firstDay) : null) ? plusDays(day(from), 1) : day(from)
// d + n rent months, as a Date (n months on from d's own date)
export function addMonths(d, n) {
  return at(plusMonths(isoDay(d), n))
}

// How many days one rent month is (database/82). Fixed once it has given rental time (monthDays); one counted before
// calendar months: 30 days; one that has given nothing yet starts at `from` (where the paid time ends).
export function lengthAt(c, from, anchor = null) {
  if (c?.monthDays > 0) return c.monthDays
  if (c?.monthCredited || (c?.creditedDays ?? 0) > 0) return OLD_MONTH_DAYS
  return daysBetween(from, monthEnd(from, anchor ?? from))
}
// The same for a rent month of a tenant ({ leaseStart, leaseEnd }): one still to give time starts where their paid time
// ends (less the days it has given), or today for a tenant who has not paid yet
export function monthLength(c, tenant, today = isoDay(new Date())) {
  const end = tenant?.leaseEnd ? day(tenant.leaseEnd) : today
  const from = plusDays(end, -(c?.creditedDays ?? 0))
  return lengthAt(c, from, anchorOf(tenant))
}

// tenant: { leaseStart, leaseEnd }; lastPaidOn: day of their latest payment ('YYYY-MM-DD'), if any
export function rentCycle(tenant, lastPaidOn = null, now = Date.now()) {
  if (!tenant?.leaseEnd) return { started: false, debtDays: 0, daysLeft: null }
  const end = day(tenant.leaseEnd)
  const start = monthStart(end, anchorOf(tenant)) // the day the current month began
  const daysLeft = daysLeftAt(rentEnds(tenant), now) // 0 or less = ended
  const debtDays = daysLeft < 0 ? -daysLeft : 0 // complete unpaid days since the month ended
  // Paid late for this month? Those days were taken from it.
  const paidOn = lastPaidOn && lastPaidOn > start && lastPaidOn <= end ? lastPaidOn : null
  const lateDays = paidOn ? daysBetween(start, paidOn) : 0
  return {
    started: true,
    start,
    // shown: the day after the month before it ended (that month's end is this one's start); the first month of their
    // rental time starts on its own day
    startsOn: shownStart(start, tenant.leaseStart),
    end,
    paidOn: paidOn ?? start,
    daysLeft,
    ended: daysLeft <= 0,
    debtDays,
    lateDays,
    fullDays: daysBetween(start, end), // a whole rent month: 28 to 31 days
    paidDays: daysBetween(paidOn ?? start, end), // days actually paid for in this month
  }
}

// Part payments buy days (same rule as the database, database/82): money paid on a month ÷ its rent × the days in that
// month (len), rounded down. Once a month is paid in full it gives the whole month instead (minus the days it already
// gave). Money is used on unpaid months first (oldest first), then months ahead.
export const daysFor = (paid, rent, len = OLD_MONTH_DAYS) => (rent > 0 ? Math.floor((Math.max(0, paid) * len) / rent) : 0)

// Debt days on a day: today they are complete 24 hours since the exact end, another day is counted by its date
const debtOn = (tenant, payDay) => {
  if (!tenant?.leaseEnd) return 0
  const now = Date.now()
  return payDay === ugandaDay(now) ? Math.max(0, Math.floor((now - rentEnds(tenant)) / DAY_MS)) : Math.max(0, daysBetween(tenant.leaseEnd, payDay))
}

// Money paid, step by step, the same as the database does it (database/82): what is left of each unpaid month first,
// then whole months ahead, then the days a part of a month buys. Each month is as long as its calendar month.
// → { end, pieces: [{ from, to, days, len, kind: 'due' | 'month' | 'part', period, whole, paid, of }] }
//   len: how many days that rent month is
function walk({ tenant, dues, rent, money, payDay }) {
  const started = Boolean(tenant?.leaseEnd)
  let end = started ? day(tenant.leaseEnd) : payDay
  // The date the months run on from (a first payment starts them on the day paid). A new month that starts off its
  // dates makes its own start the anchor once it gives time, as the database does.
  let anchor = started ? anchorOf(tenant) : payDay
  const pieces = []
  const add = (days, piece) => {
    if (days <= 0) return false
    const from = end
    end = plusDays(end, days)
    pieces.push({ ...piece, from, to: end, days })
    return true
  }
  let left = money
  for (const c of dues) {
    if (left <= 0) break
    const owed = Math.max(0, c.amount - c.amountPaid)
    const take = Math.min(left, owed)
    left -= take
    if (c.monthCredited || c.amount <= 0 || !take) continue
    const credited = c.creditedDays ?? 0
    const from = plusDays(end, -credited)
    const fresh = !(c.monthDays > 0) && !credited
    const a = fresh ? anchorFor(from, anchor) : anchor
    const len = lengthAt(c, from, a)
    const whole = c.amountPaid + take >= c.amount
    if (add((whole ? len : daysFor(c.amountPaid + take, c.amount, len)) - credited, { kind: 'due', period: c.period, whole, paid: take, of: owed, len })) anchor = a
  }
  while (left > 0 && rent > 0) {
    const take = Math.min(left, rent)
    left -= take
    const a = anchorFor(end, anchor)
    const len = daysBetween(end, monthEnd(end, a))
    if (add(take >= rent ? len : daysFor(take, rent, len), { kind: take >= rent ? 'month' : 'part', paid: take, of: rent, len })) anchor = a
  }
  return { end, pieces }
}

// What a payment would do to the tenant's rental time.
//   tenant   { leaseStart, leaseEnd }
//   dues     unpaid rent months, oldest first: { amount, amountPaid, creditedDays, monthCredited, monthDays }
//   rent     the monthly rent (for months ahead)
//   amount   money being paid now
//   before   money already sent and still waiting for the landlord (counted first)
// → { from, end, days, parts, debtDays, endsBeforeToday, daysFromToday, firstPayment }
//   parts: the rent months it gives time to, [{ days, len }] (for partsText: a month given in full reads "1 month")
export function coverage({ tenant, dues = [], rent = 0, amount = 0, before = 0, payDay = isoDay(new Date()) }) {
  const from = walk({ tenant, dues, rent, money: before, payDay }).end // after anything already waiting
  const { end, pieces } = walk({ tenant, dues, rent, money: before + amount, payDay })
  return {
    from,
    end,
    days: Math.max(0, daysBetween(from, end)), // rental time this payment adds
    parts: pieces.filter((p) => p.to > from).map((p) => ({ days: p.from < from ? daysBetween(from, p.to) : p.days, len: p.len })),
    debtDays: debtOn(tenant, payDay),
    endsBeforeToday: end < payDay, // still behind after paying
    daysFromToday: daysBetween(payDay, end),
    firstPayment: !tenant?.leaseEnd,
  }
}

// What a payment pays for, piece by piece and in order, each with its dates (the same rules as coverage() above and
// the database): what is left of each unpaid month first, then whole months, then the days a part of a month buys.
// Only this payment's own time: money already waiting (before) comes first, so its time is cut off.
//   → [{ from, to, days, len, kind: 'due' | 'month' | 'part', period, whole, paid, of, cut, passed }]
//     cut     the piece started with the money already waiting (its first days are that money's)
//     passed  the whole piece is time that had already run out (unpaid time) by the pay day
export function coverageParts({ tenant, dues = [], rent = 0, amount = 0, before = 0, payDay = isoDay(new Date()) }) {
  const { pieces } = walk({ tenant, dues, rent, money: before + amount, payDay })
  const { from } = coverage({ tenant, dues, rent, amount, before, payDay })
  return pieces
    .filter((p) => p.to > from)
    .map((p) => (p.from < from ? { ...p, from, days: daysBetween(from, p.to), cut: true } : { ...p, cut: false }))
    .map((p) => ({ ...p, passed: p.to <= payDay }))
}

// A tenant whose paid time has run out has debt days. Money they pay covers those days first; only the rest is added
// (the same as the database: the new time runs on from the old end, database/52 + 63).
//   cover   coverage() of the payment
//   tenant  { leaseEnd }
// → { debtPaid, added, behind, from, to }   debt days this payment pays (from → to), days added after them, and the
//                                           debt days still unpaid after it
export function debtSplit(cover, tenant) {
  const days = cover?.days ?? 0
  if (!cover || !tenant?.leaseEnd || !cover.debtDays) return { debtPaid: 0, added: days, behind: 0, from: null, to: null }
  const debtTo = plusDays(day(tenant.leaseEnd), cover.debtDays) // where the debt days end
  const to = cover.end < debtTo ? cover.end : debtTo
  const debtPaid = Math.min(days, Math.max(0, daysBetween(cover.from, to)))
  return { debtPaid, added: days - debtPaid, behind: Math.max(0, daysBetween(cover.end, debtTo)), from: debtPaid ? cover.from : null, to: debtPaid ? to : null }
}

const monthsDaysText = (m, d) => {
  const months = m ? `${m} month${m === 1 ? '' : 's'}` : ''
  const rest = d ? `${d} day${d === 1 ? '' : 's'}` : ''
  return months && rest ? `${months} and ${rest}` : months || rest || '0 days'
}

// Days as rent months and days: "2 months and 15 days", "1 month", "15 days". from: the day the time starts, so the
// months are rent months from it (30 June + 30 days = "1 month"; 31 July + 31 days = "1 month"; 10 February + 30 days,
// a month through February, = "1 month"). Without it a month is counted as 30 days.
export function durationText(days, from = null) {
  const n = Math.max(0, Math.round(Number(days) || 0))
  if (!from) return monthsDaysText(Math.floor(n / OLD_MONTH_DAYS), n % OLD_MONTH_DAYS)
  const { months, days: rest } = monthsIn(from, n)
  return monthsDaysText(months, rest)
}
// n days from `from` as whole rent months (each as monthEnd counts it: a month through February is 30 days) and the
// days left over → { months, days }
export function monthsIn(from, n) {
  const last = plusDays(day(from), Math.max(0, n))
  let cur = day(from)
  let anchor = cur
  let months = 0
  for (;;) {
    anchor = anchorFor(cur, anchor) // a month off the dates makes its start the dates the next ones run on from
    const next = monthEnd(cur, anchor)
    if (next > last) break
    months += 1
    cur = next
  }
  return { months, days: daysBetween(cur, last) }
}

// Rental time of rent months: each month given in full is one month, whatever its length (28 to 31 days, or 30 for a
// month counted before calendar months); days of a month not given in full stay days.
//   parts: [{ days, len }] — the days given to each rent month, and how many days that month is
// → { months, days }
export function monthParts(parts) {
  let months = 0
  let days = 0
  for (const p of parts ?? []) {
    const n = Math.max(0, Math.round(Number(p?.days) || 0))
    if (p?.len > 0 && n >= p.len) {
      months += 1
      days += n - p.len
    } else days += n
  }
  return { months, days }
}
// The same as text: "2 months and 15 days", "1 month", "15 days"
export function partsText(parts) {
  const { months, days } = monthParts(parts)
  return monthsDaysText(months, days)
}

// After paying one month now: when it ends and how many days it really gives
export function nextCycle(tenant, payDay = isoDay(new Date())) {
  if (!tenant?.leaseEnd) {
    const end = monthEnd(payDay, payDay)
    return { from: payDay, end, debtDays: 0, days: daysBetween(payDay, end) }
  }
  const oldEnd = day(tenant.leaseEnd)
  const end = monthEnd(oldEnd, anchorOf(tenant))
  const debtDays = debtOn(tenant, payDay)
  return { from: oldEnd, end, debtDays, days: daysBetween(oldEnd < payDay ? payDay : oldEnd, end) }
}
