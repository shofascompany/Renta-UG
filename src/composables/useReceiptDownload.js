import { ref } from 'vue'
import { useRentalStore } from '@/stores/rental'
import { useAuthStore } from '@/stores/auth'
import { downloadReceipt, shareReceiptImage, canShareReceiptImage } from '@/lib/receiptImage'
import { isoDay, addDays, daysBetween } from '@/utils/rentCycle'
import { instalmentsOf, rentWindows } from '@/utils/rentWindows'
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
//                              from the day their rent ends now (utils/rentWindows.js). start = from = the first day it
//                              pays for: the day the time before it ended (the first payment: its own day)
//   saveUtility(p) / shareUtility(p)  a confirmed utility payment (database/79): "UTILITY PAYMENT RECEIPT"
//   utilityReceipt(p)          what goes on that receipt (drawReceipt({ id, ...it }) draws it, e.g. to show it on a page)
//   shareRevenue(r) / shareCash(c)  the same PNG receipts, saved and then sent as an image (WhatsApp) through the share sheet
//   canShare                   true on devices that can send the picture; the WhatsApp buttons only show then
// When a month was paid in several turns, the receipt lists every instalment, the total, the balance and
// the days covered.
// Two moments are the same when they are the same instant (the database writes the receipt and the confirmed record
// in one go, so they carry the same time)
const sameMoment = (a, b) => !!a && !!b && Date.parse(a) === Date.parse(b)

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

  // All payments towards one rent month, oldest first: amount, running total and the days each one bought
  // (utils/rentWindows.js instalmentsOf)
  function instalmentsFor(paymentId) {
    const charge = rental.paymentById(paymentId)
    if (!charge) return null
    return instalmentsOf(charge, rental.tenantById(charge.tenantId), rental.receiptsByPayment.get(paymentId))
  }

  // Rental time each payment of a tenant bought (utils/rentWindows.js rentWindows): every payment's time starts on
  // the day the time before it ended and ends on the day the dashboard shows
  function windowsFor(tenantId) {
    return rentWindows(
      rental.tenantById(tenantId),
      rental.receiptsByTenant.get(tenantId),
      (paymentId) => rental.paymentById(paymentId),
      (paymentId) => rental.receiptsByPayment.get(paymentId),
    )
  }

  // Window for one receipt, or the combined window of several (a payment spread over months)
  const windowOf = (tenantId, receiptIds) => {
    const map = windowsFor(tenantId)
    const parts = receiptIds.map((id) => map.get(id)).filter(Boolean)
    if (!parts.length) return null
    // (time of no days does not decide where it starts)
    const timed = parts.filter((p) => p.days > 0)
    const earliest = (timed.length ? timed : parts).slice().sort((a, b) => a.from.localeCompare(b.from))[0]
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
  // the dates. → { days, from, to } (from: the first day not paid for, the day after the rent had ended; to: the day the
  // rent had ended + those days, written like a rent range: "1 Jan – 5 Jan 2027" for 5 days after 31 Dec 2026) or null
  function lateOf(window, paidOn, saved = 0) {
    if (!window || window.first) return null
    const payDay = paidOn ? isoDay(String(paidOn).length === 10 ? `${paidOn}T12:00:00` : paidOn) : null
    const worked = payDay && window.from < payDay ? daysBetween(window.from, payDay) : 0
    const days = Math.min(window.days, saved > 0 ? saved : worked)
    if (!(days > 0)) return null
    const ended = new Date(`${window.from}T12:00:00`)
    return { days, from: isoDay(addDays(ended, 1)), to: isoDay(addDays(ended, days)) }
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
      ...base(r.tenantId, r.propertyId ?? rental.paymentById(r.paymentId)?.propertyId),
      late: lateOf(window, r.at, debtOf(cash)),
      amount: r.amount,
      method: /cash/i.test(r.method ?? '') ? 'Cash' : r.method || 'Mobile money',
      paidOn: r.at,
      // Confirmed when the tenant's record was confirmed (and by whom); a payment the landlord recorded: when it was saved
      confirmedOn: cash?.reviewedAt ?? saved?.createdAt ?? r.at,
      confirmedBy: cash?.reviewedRole === 'superadmin' ? 'Renta UG' : 'Landlord',
      months: r.period ? [formatPeriod(r.period)] : [],
      window,
      // Paid in turns (or not finished yet): list every instalment on the receipt
      instalments: plan && (plan.rows.length > 1 || plan.balance > 0) ? { ...plan, period: formatPeriod(plan.period), current: r.id } : null,
    }
  }
  const saveRevenue = (r) => save(r.id, revenueReceipt(r), rental.receiptIndex.has(r.id) ? r.id : null)
  const shareRevenue = (r) => share(r.id, revenueReceipt(r))

  function cashReceipt(c) {
    const mine = rental.receiptsByTenant.get(c.tenantId) ?? []
    // The payments this record made: saved in the same moment it was confirmed. (Older records: same day and note.)
    const exact = mine.filter((r) => sameMoment(r.createdAt, c.reviewedAt))
    const parts = exact.length
      ? exact
      : mine.filter((r) => (r.note ?? null) === (c.note ?? null) && isoDay(r.receivedAt) === c.paidOn)
    const paymentIds = [...new Set(parts.map((r) => r.paymentId))]
    const periods = paymentIds.map((id) => rental.paymentById(id)?.period).filter(Boolean)
    const plan = paymentIds.length === 1 ? instalmentsFor(paymentIds[0]) : null
    const window = windowOf(c.tenantId, parts.map((x) => x.id))
    return {
      // The room the rent was for (a tenant who changed rooms since keeps the old room on old receipts)
      ...base(c.tenantId, rental.paymentById(paymentIds[0])?.propertyId),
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

  // A tenant who has not paid (with the app or without a smartphone): a "Rent not paid" notice, the same picture
  // as a receipt, to save or send on WhatsApp. Its figures are the ones the app shows (payState): what they owe,
  // what for, the day their rental time ended and the days since. → null when they owe nothing.
  function unpaidNotice(tenantId) {
    const t = rental.tenantById(tenantId)
    const pay = t ? rental.payStateFor(t.id) : null
    if (!t?.propertyId || !pay || !(pay.owed > 0) || pay.key === 'paid') return null
    return {
      kind: 'unpaid',
      ...base(t.id),
      rent: rental.propertyById(t.propertyId)?.rent ?? 0,
      owed: pay.owed,
      part: pay.key === 'part',
      how: pay.how,
      endedOn: t.leaseEnd ? String(t.leaseEnd).slice(0, 10) : null,
      daysWithout: pay.ended && pay.daysLeft < 0 ? -pay.daysLeft : 0,
    }
  }
  async function saveNotice(tenantId) {
    const n = unpaidNotice(tenantId)
    if (!n || saving.value) return false
    saving.value = `notice-${tenantId}`
    try {
      await downloadReceipt({ id: `notice-${tenantId}`, ...n })
    } finally {
      saving.value = null
    }
    return true
  }
  const shareNotice = (tenantId) => {
    const n = unpaidNotice(tenantId)
    return n ? share(`notice-${tenantId}`, n) : undefined
  }

  const canShare = canShareReceiptImage()
  return {
    saving, saveRevenue, saveCash, savePayment, shareRevenue, shareCash, sharePayment, saveUtility, shareUtility, utilityReceipt, canShare,
    instalmentsFor, windowsFor, unpaidNotice, saveNotice, shareNotice,
  }
}
