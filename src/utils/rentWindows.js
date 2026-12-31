// The rental time each rent payment bought, for receipts, the payment pages and the General report alike. Plain data in,
// plain data out (no store), so the tests check exactly what the receipts print.
import { isoDay, addDays, daysBetween, daysFor, monthLength, shownStart } from './rentCycle.js'
import { rentEnds, ugandaDay } from './exactTime.js'
import { paymentKey } from './paymentGroups.js'

// Oldest first; two payments of the same day in the order they were saved (confirmed)
const byReceived = (a, b) =>
  String(a.receivedAt).localeCompare(String(b.receivedAt)) || String(a.createdAt ?? '').localeCompare(String(b.createdAt ?? ''))

/**
 * Every payment towards one rent month, oldest first: amount, running total and the days each one bought.
 *   charge    the rent month ({ amount, amountPaid, period, creditedDays, monthCredited, monthDays })
 *   tenant    its tenant ({ leaseEnd, leaseStart, rentAnchor }): how many days the month is (monthLength)
 *   receipts  the payments towards it ({ id, receivedAt, method, amount, reference, note })
 * → { period, rent, paid, balance, days, len, rows: [{ id, n, at, method, amount, days, totalAfter, reference, note }] }
 * len: how many days the month is (a calendar month, 28 to 31: 30 November → 30 December is 30 days)
 */
export function instalmentsOf(charge, tenant, receipts) {
  if (!charge) return null
  const len = monthLength(charge, tenant)
  const list = (receipts ?? []).slice().sort(byReceived)
  let total = 0
  let given = 0
  const rows = list.map((r, i) => {
    total += r.amount
    // Paid in full → the whole month. (Months that counted under the old 60% rule did so at 60%.)
    const full = total >= charge.amount || (charge.monthCredited && !charge.creditedDays && total * 10 >= charge.amount * 6)
    const upTo = full ? len : daysFor(total, charge.amount, len)
    const days = Math.max(0, upTo - given)
    given = Math.max(given, upTo)
    return { id: r.id, n: i + 1, at: r.receivedAt, method: r.method, amount: r.amount, days, totalAfter: total, reference: r.reference, note: r.note }
  })
  const paid = Math.max(charge.amountPaid, total)
  return { period: charge.period, rent: charge.amount, paid, balance: Math.max(0, charge.amount - paid), days: Math.min(len, given), len, rows }
}

/**
 * The rental time each payment of a tenant bought. Rent months run on from each other, so working back from the day
 * the rent ends now, every payment's time sits right after the one before it: each one runs on from the day the time
 * before it ended (from) to the day it ends, the same date the dashboard shows. Shown, it starts the day after the time
 * before it ended (start); the first one of the rental time starts on its own day: "1 December 2026 – 1 January 2027"
 * for a month paid on 1 December, the next month "2 January – 1 February 2027".
 *   tenant     { leaseEnd, leaseStart, … }
 *   receipts   every payment of that tenant
 *   chargeOf   (paymentId) → its rent month
 *   receiptsOf (paymentId) → every payment towards that month
 * → Map(receiptId → { from, start, to, days, len, first }) (from: where it runs on from; start: the first day it is
 *   shown to pay for, rentCycle.js shownStart)
 */
export function rentWindows(tenant, receipts, chargeOf, receiptsOf) {
  const out = new Map()
  if (!tenant?.leaseEnd) return out
  const plans = new Map()
  const periodOf = (r) => chargeOf(r.paymentId)?.period ?? ''
  const planOf = (r) => {
    if (!plans.has(r.paymentId)) plans.set(r.paymentId, instalmentsOf(chargeOf(r.paymentId), tenant, receiptsOf(r.paymentId)))
    return plans.get(r.paymentId)
  }
  const daysOf = (r) => planOf(r)?.rows.find((x) => x.id === r.id)?.days ?? 0
  const list = (receipts ?? [])
    .slice()
    // One payment covering several months has the same time on each: the earlier rent month comes first
    .sort((a, b) => byReceived(a, b) || periodOf(a).localeCompare(periodOf(b)) || String(a.id).localeCompare(String(b.id)))
  let end = String(tenant.leaseEnd).slice(0, 10)
  for (let i = list.length - 1; i >= 0; i--) {
    const days = daysOf(list[i])
    const from = isoDay(addDays(new Date(`${end}T12:00:00`), -days))
    // len: how many days its rent month is (all its days → "1 month", partsText)
    // (no first day saved: the first payment's time starts on its own day)
    const start = !tenant.leaseStart && i === 0 ? from : shownStart(from, tenant.leaseStart, days)
    out.set(list[i].id, { from, start, to: end, days, len: planOf(list[i])?.len ?? 0, first: i === 0 })
    end = from
  }
  return out
}

/**
 * One rent month in the General report: when it was paid (every payment towards it, oldest first) and the rental
 * time those payments bought, as on their receipts: the day it starts and the day it ends.
 *   receipts  the payments towards that month
 *   windows   rentWindows() of its tenant
 * → { paidAt: [receivedAt…], from, start, to, days } (from / start / to null when it bought no time yet; start: the
 *   day it is shown to start on, the day after the time before it ended)
 */
export function monthTime(receipts, windows) {
  const list = (receipts ?? []).slice().sort(byReceived)
  const ws = list.map((r) => windows?.get(r.id)).filter((w) => w && w.days > 0)
  const earliest = ws.slice().sort((a, b) => a.from.localeCompare(b.from))[0] ?? null
  return {
    paidAt: list.map((r) => r.receivedAt).filter(Boolean),
    from: earliest?.from ?? null,
    start: earliest ? earliest.start ?? earliest.from : null,
    to: ws.length ? ws.map((w) => w.to).sort().at(-1) : null,
    days: ws.reduce((s, w) => s + w.days, 0),
  }
}

/**
 * The rental time of each WHOLE payment (utils/paymentGroups.js: money that paid two months is one payment), oldest
 * first, and the one running now. A payment's time starts on the day its first month starts and ends on the day its
 * last month ends. One made while the time before it was still running (paid ahead) starts when that one ends: the
 * day after (rentWindows). The same count as the database's rent_payment_times (database/91), which tells the tenant
 * the day a payment made ahead starts.
 *   tenant    { leaseEnd, leaseStart, leaseClock, … }
 *   receipts  every receipt of that tenant ({ id, tenantId, createdAt, receivedAt, amount })
 *   windows   rentWindows() of that tenant
 *   now       the time now (ms)
 * → { list, current, ahead }
 *   list     [{ key, tenantId, createdAt, receipts, total, paidOn, from, start, to, days, parts, first, late }], from /
 *            start / to as in rentWindows (start: the first day shown); paidOn: the day it was paid (in Uganda); parts:
 *            one per rent month ({ days, len }, for partsText); first: the first payment of the rental time; late: days
 *            of it that had passed before it was paid (the time before it had ended: debt days), from the dates
 *   current  the payment whose time is running now (once every one has ended: the last); null when none bought time
 *   ahead    the payments after it, each starting the day after the one before it ends
 */
export function paymentSpans(tenant, receipts, windows, now = Date.now()) {
  const groups = new Map()
  for (const r of receipts ?? []) {
    const key = paymentKey(r)
    if (!groups.has(key)) groups.set(key, [])
    groups.get(key).push(r)
  }
  const list = []
  for (const [key, rs] of groups) {
    // (time of no days does not decide where it starts)
    const ws = rs
      .map((r) => windows?.get(r.id))
      .filter((w) => w && w.days > 0)
      .sort((a, b) => a.from.localeCompare(b.from))
    if (!ws.length) continue
    const first = ws[0]
    const days = ws.reduce((s, w) => s + w.days, 0)
    const paidOn = rs[0].receivedAt ? ugandaDay(Date.parse(rs[0].receivedAt)) : null
    list.push({
      key,
      tenantId: rs[0].tenantId,
      createdAt: rs[0].createdAt ?? null,
      receipts: rs,
      total: rs.reduce((s, r) => s + (Number(r.amount) || 0), 0),
      paidOn,
      from: first.from,
      start: first.start ?? first.from,
      to: ws.map((w) => w.to).sort().at(-1),
      days,
      parts: ws.map((w) => ({ days: w.days, len: w.len })),
      first: first.first,
      late: !first.first && paidOn && paidOn > first.from ? Math.min(days, daysBetween(first.from, paidOn)) : 0,
    })
  }
  list.sort((a, b) => a.from.localeCompare(b.from) || a.to.localeCompare(b.to))
  // Running now: the first one whose exact end (at the time of day the rent ends) has not passed yet
  let i = list.findIndex((s) => rentEnds({ ...tenant, leaseEnd: s.to }) > now)
  if (i < 0) i = list.length - 1
  return { list, current: list[i] ?? null, ahead: i >= 0 ? list.slice(i + 1) : [] }
}
