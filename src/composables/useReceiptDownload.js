import { ref } from 'vue'
import { useRentalStore } from '@/stores/rental'
import { useAuthStore } from '@/stores/auth'
import { downloadReceipt, shareReceiptImage, canShareReceiptImage } from '@/lib/receiptImage'
import { isoDay, addDays, daysBetween, daysFor, monthLength } from '@/utils/rentCycle'
import { cashRecordOf } from '@/utils/paymentGroups'
import { formatPeriod } from '@/utils/format'
import { receiptMethod } from '@/lib/payMethods'
import { utilityReceiptMethod, showsMethod, coverText, rangesOf, paymentDuration } from '@/utils/utilityMonths'

// Save a payment receipt as a landscape image (PNG), for landlords and tenants alike.
//   saveRevenue(r)  one amount received ({ id, paymentId, tenantId, propertyId, period, amount, method, reference, note, at })
//   saveCash(c)     a confirmed cash / mobile money payment (may cover several months)
//   savePayment(p)  a whole payment (utils/paymentGroups.js paymentOf): its total and every month it paid
//   instalmentsFor(paymentId)  every payment made towards one rent month, in order, with the days each bought
//   windowsFor(tenantId)       for each payment of a tenant: the rental time it bought (from, to, days), worked back
//                              from the day their rent ends now. start = the first day it pays for, as written on the
//                              receipt: the day after the time before it ended (the first payment: its own day)
//   saveUtility(p) / shareUtility(p)  a confirmed utility payment (database/79): "UTILITY PAYMENT RECEIPT"
//   utilityReceipt(p)          what goes on that receipt (drawReceipt({ id, ...it }) draws it, e.g. to show it on a page)
//   shareRevenue(r) / shareCash(c)  the same PNG receipts, saved and then sent as an image (WhatsApp) through the share sheet
//   canShare                   true on devices that can send the picture; the WhatsApp buttons only show then
// When a month was paid in several turns, the receipt lists every instalment, the total, the balance and
// the days covered.
const nextDay = (d) => isoDay(addDays(new Date(`${d}T12:00:00`), 1))

export function useReceiptDownload() {
  const rental = useRentalStore()
  const auth = useAuthStore()
  const saving = ref(null)

  const landlordName = (landlordId) =>
    auth.isLandlord
      ? auth.user?.name || 'Landlord'
      : (auth.isSuperadmin && rental.landlords.find((l) => l.id === landlordId)?.name) ||
        rental.owner?.full_name ||
        rental.payAccountsOf(landlordId)[0]?.accountName ||
        'Your landlord'

  const base = (tenantId, propertyId) => {
    const t = rental.tenantById(tenantId)
    const pid = propertyId ?? t?.propertyId ?? t?.lastPropertyId
    return {
      tenantName: t?.name ?? 'Tenant',
      tenantPhone: t?.phone,
      property: pid && rental.propertyById(pid) ? rental.placeName(pid) : '—',
      landlordName: landlordName(t?.landlordId),
    }
  }

  // All payments towards one rent month, oldest first: amount, running total and the days each one bought.
  // len: how many days the month is (a calendar month, 28 to 31; one counted before calendar months: 30)
  function instalmentsFor(paymentId) {
    const charge = rental.paymentById(paymentId)
    if (!charge) return null
    const len = monthLength(charge, rental.tenantById(charge.tenantId))
    const list = (rental.receiptsByPayment.get(paymentId) ?? [])
      .slice()
      .sort((a, b) => String(a.receivedAt).localeCompare(String(b.receivedAt)))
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
    return {
      period: charge.period,
      rent: charge.amount,
      paid,
      balance: Math.max(0, charge.amount - paid),
      days: Math.min(len, given),
      len,
      rows,
    }
  }

  // Rental time each payment of a tenant bought. Rent months run on from each other, so working back from the
  // day the rent ends now, every payment's time sits right after the one before it.
  function windowsFor(tenantId) {
    const out = new Map()
    const tenant = rental.tenantById(tenantId)
    if (!tenant?.leaseEnd) return out
    const plans = new Map()
    const periodOf = (r) => rental.paymentById(r.paymentId)?.period ?? ''
    const planOf = (r) => {
      if (!plans.has(r.paymentId)) plans.set(r.paymentId, instalmentsFor(r.paymentId))
      return plans.get(r.paymentId)
    }
    const daysOf = (r) => planOf(r)?.rows.find((x) => x.id === r.id)?.days ?? 0
    const list = (rental.receiptsByTenant.get(tenantId) ?? [])
      .slice()
      // One payment covering several months has the same time on each: the earlier rent month comes first
      .sort((a, b) => String(a.receivedAt).localeCompare(String(b.receivedAt)) || periodOf(a).localeCompare(periodOf(b)) || String(a.id).localeCompare(String(b.id)))
    let end = String(tenant.leaseEnd).slice(0, 10)
    for (let i = list.length - 1; i >= 0; i--) {
      const days = daysOf(list[i])
      const from = isoDay(addDays(new Date(`${end}T12:00:00`), -days))
      // A top-up runs on from the time before it: it starts the day after that time ended, and its days end on the
      // day the rent ends (the date the dashboard shows). The first payment starts on its own day.
      const first = i === 0
      // len: how many days its rent month is (all its days → "1 month", partsText)
      out.set(list[i].id, { from, to: end, days, len: planOf(list[i])?.len ?? 0, first, start: first ? from : nextDay(from) })
      end = from
    }
    return out
  }

  // Window for one receipt, or the combined window of several (a payment spread over months)
  const windowOf = (tenantId, receiptIds) => {
    const map = windowsFor(tenantId)
    const parts = receiptIds.map((id) => map.get(id)).filter(Boolean)
    if (!parts.length) return null
    const earliest = parts.slice().sort((a, b) => a.from.localeCompare(b.from))[0]
    return {
      from: earliest.from,
      start: earliest.start,
      first: earliest.first,
      to: parts.map((p) => p.to).sort().at(-1),
      days: parts.reduce((s, p) => s + p.days, 0),
      parts: parts.map((p) => ({ days: p.days, len: p.len })), // one per rent month
    }
  }

  // Paid late: the rental time had already ended before this payment. The days in between are days the tenant
  // stayed without paying; the payment covers them first, since its month runs on from the old end. The number
  // saved when the payment was confirmed (database/68) is used when there is one, otherwise it is worked out from
  // the dates. → { days, from, to } (from / to: the first and last of those days) or null
  function lateOf(window, paidOn, saved = 0) {
    if (!window || window.first) return null
    const payDay = paidOn ? isoDay(String(paidOn).length === 10 ? `${paidOn}T12:00:00` : paidOn) : null
    const worked = payDay && window.from < payDay ? daysBetween(window.from, payDay) : 0
    const days = Math.min(window.days, saved > 0 ? saved : worked)
    if (!(days > 0)) return null
    return { days, from: window.start, to: isoDay(addDays(new Date(`${window.from}T12:00:00`), days)) }
  }

  // receiptId: one receipt of the payment, so the database remembers the receipt was downloaded (database/77)
  async function save(id, data, receiptId = null) {
    if (saving.value) return false
    saving.value = id
    try {
      await downloadReceipt({ id, ...data })
    } finally {
      saving.value = null
    }
    await rental.markReceiptSaved(receiptId).catch(() => {})
    return true
  }
  // The receipt behind a confirmed cash / mobile money / bank record: saved in the moment it was confirmed
  const receiptOfCash = (c) =>
    c?.reviewedAt ? (rental.receiptsByTenant.get(c.tenantId) ?? []).find((r) => r.createdAt && Date.parse(r.createdAt) === Date.parse(c.reviewedAt))?.id ?? null : null

  // WhatsApp: only opens the share list with the picture. Nothing is downloaded, and nothing on the page says so.
  let sharing = false
  async function share(id, data) {
    if (sharing) return
    sharing = true
    try {
      await shareReceiptImage({ id, ...data })
    } finally {
      sharing = false
    }
  }

  // Debt days the payment paid first (saved when it was confirmed, database/68), from the cash / mobile money / bank
  // record it came from
  const debtOf = (cash) => (cash?.debtDays > 0 ? cash.debtDays : 0)

  function revenueReceipt(r) {
    const plan = r.paymentId ? instalmentsFor(r.paymentId) : null
    const saved = rental.receiptIndex.get(r.id)
    const cash = cashRecordOf({ tenantId: r.tenantId, createdAt: saved?.createdAt }, rental.cash_payments)
    const window = windowOf(r.tenantId, [r.id])
    return {
      ...base(r.tenantId, r.propertyId),
      late: lateOf(window, r.at, debtOf(cash)),
      amount: r.amount,
      method: /cash/i.test(r.method ?? '') ? 'Cash' : r.method || 'Mobile money',
      paidOn: r.at,
      confirmedOn: r.at,
      confirmedBy: 'Landlord',
      months: r.period ? [formatPeriod(r.period)] : [],
      window,
      // Paid in turns (or not finished yet): list every instalment on the receipt
      instalments: plan && (plan.rows.length > 1 || plan.balance > 0) ? { ...plan, period: formatPeriod(plan.period), current: r.id } : null,
    }
  }
  const saveRevenue = (r) => save(r.id, revenueReceipt(r), rental.receiptIndex.has(r.id) ? r.id : null)
  const shareRevenue = (r) => share(r.id, revenueReceipt(r))

  function cashReceipt(c) {
    const parts = (rental.receiptsByTenant.get(c.tenantId) ?? []).filter(
      (r) => (r.note ?? null) === (c.note ?? null) && isoDay(r.receivedAt) === c.paidOn,
    )
    const paymentIds = [...new Set(parts.map((r) => r.paymentId))]
    const periods = paymentIds.map((id) => rental.paymentById(id)?.period).filter(Boolean)
    const plan = paymentIds.length === 1 ? instalmentsFor(paymentIds[0]) : null
    const window = windowOf(c.tenantId, parts.map((x) => x.id))
    return {
      ...base(c.tenantId),
      late: lateOf(window, c.paidOn, debtOf(c)),
      amount: c.confirmedAmount ?? c.amount,
      method: receiptMethod(c),
      paidOn: c.paidOn,
      confirmedOn: c.reviewedAt ?? c.paidOn,
      confirmedBy: c.reviewedRole === 'superadmin' ? 'Renta UG' : 'Landlord',
      months: [...new Set(periods)].sort().map(formatPeriod),
      window,
      instalments: plan && (plan.rows.length > 1 || plan.balance > 0) ? { ...plan, period: formatPeriod(plan.period), current: parts[0]?.id } : null,
    }
  }
  const saveCash = (c) => save(c.id, cashReceipt(c), receiptOfCash(c))
  const shareCash = (c) => share(c.id, cashReceipt(c))

  // A whole payment (utils/paymentGroups.js): its total, every month it paid and the rental time it bought
  function paymentReceipt(p) {
    const cash = cashRecordOf(p, rental.cash_payments)
    const first = p.receipts[0]
    const charge = first?.paymentId ? rental.paymentById(first.paymentId) : undefined
    const periods = p.receipts.map((r) => rental.paymentById(r.paymentId)?.period).filter(Boolean)
    const plan = p.receipts.length === 1 && first?.paymentId ? instalmentsFor(first.paymentId) : null
    const window = windowOf(p.tenantId, p.receipts.map((r) => r.id))
    return {
      ...base(p.tenantId, charge?.propertyId),
      late: lateOf(window, p.at, debtOf(cash)),
      amount: p.total,
      method: /cash/i.test(p.method ?? '') ? 'Cash' : p.method || 'Mobile money',
      paidOn: p.at,
      confirmedOn: cash?.reviewedAt ?? p.at,
      confirmedBy: cash?.reviewedRole === 'superadmin' ? 'Renta UG' : 'Landlord',
      months: [...new Set(periods)].sort().map(formatPeriod),
      window,
      instalments: plan && (plan.rows.length > 1 || plan.balance > 0) ? { ...plan, period: formatPeriod(plan.period), current: first.id } : null,
    }
  }
  const savePayment = (p) => save(p.id, paymentReceipt(p), p.receipts?.[0]?.id ?? null)
  const sharePayment = (p) => share(p.id, paymentReceipt(p))

  // A confirmed utility payment (database/79): same receipt, with the utility, how long it pays for and the days, in full
  // ("For · 1 month 15 days", "1 December 2026 – 14 January 2027"). How it was paid shows only for mobile money and bank.
  function utilityReceipt(p) {
    const has = rangesOf(p).length > 0
    return {
      kind: 'utility',
      ...base(p.tenantId),
      utility: p.utilityName,
      amount: p.amount,
      method: showsMethod(p) ? utilityReceiptMethod(p) : null,
      paidOn: p.paidOn,
      confirmedOn: p.reviewedAt ?? p.createdAt,
      confirmedBy: 'Landlord',
      forLabel: has ? `For · ${paymentDuration(p, rental.utilityById(p.utilityId))}` : 'For',
      months: has ? [coverText(p)] : [],
    }
  }
  async function saveUtility(p) {
    if (saving.value) return false
    saving.value = p.id
    try {
      await downloadReceipt({ id: p.id, ...utilityReceipt(p) })
    } finally {
      saving.value = null
    }
    await rental.markUtilityReceiptSaved(p.id).catch(() => {})
    return true
  }
  const shareUtility = (p) => share(p.id, utilityReceipt(p))

  const canShare = canShareReceiptImage()
  return { saving, saveRevenue, saveCash, savePayment, shareRevenue, shareCash, sharePayment, saveUtility, shareUtility, utilityReceipt, canShare, instalmentsFor, windowsFor }
}
