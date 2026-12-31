import { formatUGX } from '../utils/format.js' // relative, so the tests can load this file too
import { OLD_MONTH_DAYS, monthParts } from '../utils/rentCycle.js'

// A plain landscape receipt, drawn on a canvas and saved as a PNG.
// No decoration: just the facts someone may need to prove a rent payment.
const W = 1600
const H = 900
const FONT = '"Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif'
const INK = '#0f172a'
const MUTED = '#64748b'
const LINE = '#cbd5e1'

const day = (d) =>
  d ? new Date(String(d).length === 10 ? `${d}T12:00:00` : d).toLocaleDateString('en-GB', { day: 'numeric', month: 'long', year: 'numeric' }) : '—'
const shortDay = (d) =>
  d ? new Date(String(d).length === 10 ? `${d}T12:00:00` : d).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' }) : '—'

// An 8-digit receipt number, always the same for the same payment (from its id), e.g. 30591874
export const receiptNumber = (id) => {
  const hex = String(id).replace(/[^0-9a-f]/gi, '').slice(0, 12) || '0'
  return String(parseInt(hex, 16) % 100_000_000).padStart(8, '0')
}
// Text safe in a file name, each word starting with a capital
const fileWords = (s) =>
  String(s ?? '')
    .replace(/[\\/:*?"<>|]+/g, ' ') // characters files can't have
    .replace(/\s+/g, ' ')
    .trim()
    .replace(/\b\p{L}/gu, (c) => c.toUpperCase())
// File name: the tenant's name and the receipt number, e.g. "John Kamera Receipt No. 30591874.png".
// A utility payment adds the utility: "John Kamera Water Receipt No. 30591874.png"
export const receiptFileName = (r) => {
  const name = fileWords(r.tenantName)
  // A rent-not-paid notice: "John Kamera Rent Not Paid 31 Dec 2026.png"
  if (r.kind === 'unpaid') return `${name || 'Renta'} Rent Not Paid ${shortDay(new Date().toISOString())}.png`
  const utility = r.kind === 'utility' ? fileWords(r.utility) : ''
  return `${[name || 'Renta', utility].filter(Boolean).join(' ')} Receipt No. ${receiptNumber(r.id)}.png`
}

// Whole months are shown as months only ("1 month", "2 months"); less than a month is shown in days ("12 days").
// Days are added only when they are left over ("1 month 15 days"). parts: the rent months it gave time to,
// [{ days, len }]: a month given all its days is 1 month, whatever its length (a calendar month, database/82 and 89:
// 28 to 31 days; one counted before calendar months, 30). Without them a month is counted as 30 days.
export function rentalTime(days, parts = null) {
  const n = Math.max(0, Math.round(Number(days) || 0))
  if (!n) return '—'
  const split = parts?.length ? monthParts(parts) : null
  const months = split ? split.months : Math.floor(n / OLD_MONTH_DAYS)
  const rest = split ? split.days : n % OLD_MONTH_DAYS
  return [months && `${months} month${months === 1 ? '' : 's'}`, rest && `${rest} day${rest === 1 ? '' : 's'}`].filter(Boolean).join(' ')
}

// How much of one rent month is paid for: "1 month" once it has all its days (len: how many days that month is, 28 to
// 31), else "15 days" (how many days a month is is never shown)
export const coveredText = (days, len) => {
  const n = Math.max(0, Math.round(Number(days) || 0))
  return len > 0 && n >= len ? '1 month' : `${n} day${n === 1 ? '' : 's'}`
}

// "1 Jan – 30 Jan 2027", or "31 Dec 2026 – 30 Jan 2027" across two years
export function dayRange(from, to) {
  if (!from || !to) return '—'
  if (from === to) return shortDay(from)
  const sameYear = String(from).slice(0, 4) === String(to).slice(0, 4)
  const a = new Date(`${String(from).slice(0, 10)}T12:00:00`).toLocaleDateString('en-GB', sameYear ? { day: 'numeric', month: 'short' } : { day: 'numeric', month: 'short', year: 'numeric' })
  return `${a} – ${shortDay(to)}`
}

// The "Rent period" line: the day the payment's time starts, the day it ends and how long that is ("1 Dec 2026 – 1 Jan
// 2027 · 1 month"). A month runs on from the one before it: it starts the day after the time before it ended (the
// first one of the rental time: on its own day; window.start), whatever day it was paid on. Without that information
// (older payments) it stays the rent month.
function rentPeriod(r) {
  const w = r.window
  if (w?.days && w.to) return `${dayRange(w.start ?? w.from, w.to)} · ${rentalTime(w.days, w.parts)}`
  return r.months?.length ? r.months.join(', ') : '—'
}
// Paid late: the days the tenant stayed without paying (this payment covers them first)
const daysWord = (n) => `${n} day${n === 1 ? '' : 's'}`
const lateText = (late) => `${daysWord(late.days)}${late.from && late.to ? ` · ${dayRange(late.from, late.to)}` : ''}`

// Shorten text with "…" so it never runs past `max` pixels
function fit(ctx, text, max) {
  let t = String(text ?? '—')
  if (ctx.measureText(t).width <= max) return t
  while (t.length > 1 && ctx.measureText(`${t}…`).width > max) t = t.slice(0, -1)
  return `${t}…`
}
// Text too wide for one line goes on two, broken after a comma (else a space); the second line is shortened if need be
function twoLines(ctx, text, max) {
  const t = String(text ?? '—')
  if (ctx.measureText(t).width <= max) return [t]
  const cut = (sep, end) => {
    const parts = t.split(sep)
    let first = parts[0]
    let i = 1
    while (i < parts.length && ctx.measureText(`${first}${sep}${parts[i]}${end}`).width <= max) first += sep + parts[i++]
    return i < parts.length && ctx.measureText(`${first}${end}`).width <= max ? [`${first}${end}`, parts.slice(i).join(sep)] : null
  }
  const [a, b] = cut(', ', ',') ?? cut(' ', '') ?? [t, '']
  return b ? [fit(ctx, a, max), fit(ctx, b, max)] : [fit(ctx, a, max)]
}

/**
 * r = { id, amount, method, paidOn, confirmedOn, confirmedBy, months[],
 *       tenantName, tenantPhone, property, landlordName,
 *       window?: { from, to, days, start?, parts? },  the rental time it pays for (start: its first day, as written;
 *                                                parts: [{ days, len }] per rent month)
 *       late?: { days, from, to },               paid after the rental time had ended: the days without paying
 *       instalments?: { period, rent, paid, balance, days, len, current, rows: [{ id, n, at, method, amount, days, totalAfter }] } }
 * With instalments (a month paid in turns) the receipt grows a table listing every payment.
 * A utility payment (database/79): kind 'utility', utility (its name) and months (the days it pays for), forLabel
 * (the label above them, "For" when not given). Same size and look, its own title, and "Utility" / "For" in place of
 * the rent period. Its method may be left out (cash): then there is no "Payment method" line.
 */
export function drawReceipt(r) {
  const utility = r.kind === 'utility'
  const inst = !utility && r.instalments?.rows?.length ? r.instalments : null
  const ROW = 50
  const extra = inst ? 150 + inst.rows.length * ROW + 70 : 0
  const c = document.createElement('canvas')
  c.width = W
  c.height = H + extra
  const ctx = c.getContext('2d')
  ctx.fillStyle = '#fff'
  ctx.fillRect(0, 0, W, H + extra)
  ctx.textBaseline = 'alphabetic'
  const L = 90
  const R = W - 90

  // Header
  ctx.fillStyle = INK
  ctx.font = `700 40px ${FONT}`
  ctx.fillText('Renta UG', L, 120)
  ctx.fillStyle = MUTED
  ctx.font = `600 24px ${FONT}`
  ctx.fillText(utility ? 'UTILITY PAYMENT RECEIPT' : 'RENT PAYMENT RECEIPT', L, 160)

  ctx.textAlign = 'right'
  ctx.fillStyle = INK
  ctx.font = `700 28px ${FONT}`
  ctx.fillText(`Receipt No. ${receiptNumber(r.id)}`, R, 120)
  ctx.fillStyle = MUTED
  ctx.font = `400 22px ${FONT}`
  ctx.fillText(`Issued ${day(new Date().toISOString())}`, R, 160)
  ctx.textAlign = 'left'

  ctx.strokeStyle = INK
  ctx.lineWidth = 2
  ctx.beginPath()
  ctx.moveTo(L, 195)
  ctx.lineTo(R, 195)
  ctx.stroke()

  // Amount
  ctx.fillStyle = MUTED
  ctx.font = `600 22px ${FONT}`
  ctx.fillText('AMOUNT PAID', L, 255)
  ctx.fillStyle = INK
  ctx.font = `700 64px ${FONT}`
  ctx.fillText(formatUGX(r.amount), L, 330)
  ctx.textAlign = 'right'
  ctx.font = `700 26px ${FONT}`
  ctx.fillText(inst && inst.balance > 0 ? 'PART PAYMENT · CONFIRMED' : 'PAID · CONFIRMED', R, 300)
  // Paid late: the days the tenant stayed without paying, which this payment covered first
  const late = !utility && r.late?.days > 0 ? r.late : null
  if (late) {
    ctx.fillStyle = '#b45309'
    ctx.font = `600 22px ${FONT}`
    ctx.fillText(`Paid late · includes ${daysWord(late.days)} without paying`, R, 338)
    ctx.fillStyle = INK
  }
  ctx.textAlign = 'left'

  // Details: two columns of label / value. A utility payment shows how it was paid only when there is one to show
  // (mobile money or bank: no method = no line), and the days it covers last, on up to two lines.
  const rows = [
    [
      ['Received from', r.tenantName],
      ['Tenant phone', r.tenantPhone],
      ['Property', r.property],
      ['Paid to (landlord)', r.landlordName],
      utility ? ['Utility', r.utility] : ['Rent period', rentPeriod(r)],
    ],
    [
      ...(!utility || r.method ? [['Payment method', r.method]] : []),
      ['Date paid', day(r.paidOn)],
      ['Confirmed on', day(r.confirmedOn)],
      ['Confirmed by', r.confirmedBy],
      ...(utility ? [[r.forLabel || 'For', r.months?.length ? r.months.join(', ') : '—', null, true]] : []),
      ...(late ? [['Paid late: days without paying', lateText(late), '#b45309']] : []),
    ],
  ]
  const colW = (R - L - 60) / 2
  rows.forEach((col, ci) => {
    const x = L + ci * (colW + 60)
    col.forEach(([label, value, tone, wrap], ri) => {
      const y = 400 + ri * 78
      ctx.fillStyle = MUTED
      ctx.font = `400 20px ${FONT}`
      ctx.fillText(label, x, y)
      ctx.fillStyle = tone ?? INK
      ctx.font = `600 26px ${FONT}`
      const lines = wrap ? twoLines(ctx, value || '—', colW) : [fit(ctx, value || '—', colW)]
      lines.forEach((t, li) => ctx.fillText(t, x, y + 34 + li * 32))
    })
  })

  // Paid in turns: every instalment towards the month
  if (inst) {
    let y = 820
    ctx.strokeStyle = LINE
    ctx.lineWidth = 1.5
    ctx.beginPath()
    ctx.moveTo(L, y)
    ctx.lineTo(R, y)
    ctx.stroke()
    y += 50
    ctx.fillStyle = INK
    ctx.font = `700 26px ${FONT}`
    ctx.fillText(`Payments towards ${inst.period} rent (${inst.rows.length} payment${inst.rows.length === 1 ? '' : 's'})`, L, y)
    y += 46
    const cols = [L, L + 130, L + 470, L + 900, L + 1150] // No. · Date · Method · Amount · Days
    const heads = ['No.', 'Date', 'Method', 'Amount', 'Days covered']
    ctx.fillStyle = MUTED
    ctx.font = `600 19px ${FONT}`
    heads.forEach((h, i) => {
      ctx.textAlign = i >= 3 ? 'right' : 'left'
      ctx.fillText(h, i === 3 ? cols[4] - 60 : i === 4 ? R : cols[i], y)
    })
    ctx.textAlign = 'left'
    y += 14
    for (const row of inst.rows) {
      const mine = row.id === inst.current
      if (mine) {
        ctx.fillStyle = '#f1f5f9'
        ctx.fillRect(L - 14, y + 6, R - L + 28, ROW - 6)
      }
      y += ROW - 10
      ctx.fillStyle = INK
      ctx.font = `${mine ? 700 : 500} 22px ${FONT}`
      ctx.fillText(`${row.n}${mine ? ' (this receipt)' : ''}`, cols[0], y)
      ctx.fillText(day(row.at), cols[1], y)
      ctx.fillText(fit(ctx, row.method || '—', cols[3] - cols[2] - 40), cols[2], y)
      ctx.textAlign = 'right'
      ctx.fillText(formatUGX(row.amount), cols[4] - 60, y)
      // A payment that paid the whole month says "1 month", never its number of days
      ctx.fillText(coveredText(row.days, inst.len), R, y)
      ctx.textAlign = 'left'
      y += 10
    }
    y += 50
    ctx.fillStyle = INK
    ctx.font = `700 23px ${FONT}`
    ctx.fillText(
      fit(ctx, `Paid ${formatUGX(inst.paid)} of ${formatUGX(inst.rent)} · ${inst.balance > 0 ? `Balance ${formatUGX(inst.balance)}` : 'Paid in full'} · ${coveredText(inst.days, inst.len)} covered`, R - L),
      L,
      y,
    )
  }

  // Footer
  const fy = 800 + extra
  ctx.strokeStyle = LINE
  ctx.lineWidth = 1.5
  ctx.beginPath()
  ctx.moveTo(L, fy)
  ctx.lineTo(R, fy)
  ctx.stroke()
  ctx.fillStyle = MUTED
  ctx.font = `400 19px ${FONT}`
  ctx.fillText(
    fit(ctx, `This receipt records a payment confirmed by the landlord and saved in Renta UG. Quote ${receiptNumber(r.id)} for any question about it.`, R - L),
    L,
    fy + 40,
  )
  return c
}

/**
 * A notice for a tenant who has not paid (kind 'unpaid'): the same size and look as a receipt, but it says plainly
 * that nothing was paid. For any tenant, with or without the app: the landlord saves it or sends it on WhatsApp.
 * n = { kind: 'unpaid', tenantName, tenantPhone, property, landlordName, rent (a month), owed, part (paid some of it),
 *       how ('2 months × 400,000'), endedOn (the day their rental time ended, null before their first payment),
 *       daysWithout (days since it ended) }
 */
export function drawUnpaidNotice(n) {
  const RED = '#b91c1c'
  const c = document.createElement('canvas')
  c.width = W
  c.height = H
  const ctx = c.getContext('2d')
  ctx.fillStyle = '#fff'
  ctx.fillRect(0, 0, W, H)
  ctx.textBaseline = 'alphabetic'
  const L = 90
  const R = W - 90

  // Header
  ctx.fillStyle = INK
  ctx.font = `700 40px ${FONT}`
  ctx.fillText('Renta UG', L, 120)
  ctx.fillStyle = RED
  ctx.font = `600 24px ${FONT}`
  ctx.fillText('RENT NOT PAID · NOTICE', L, 160)
  ctx.textAlign = 'right'
  ctx.fillStyle = INK
  ctx.font = `700 28px ${FONT}`
  ctx.fillText('Not a receipt', R, 120)
  ctx.fillStyle = MUTED
  ctx.font = `400 22px ${FONT}`
  ctx.fillText(`Issued ${day(new Date().toISOString())}`, R, 160)
  ctx.textAlign = 'left'
  ctx.strokeStyle = INK
  ctx.lineWidth = 2
  ctx.beginPath()
  ctx.moveTo(L, 195)
  ctx.lineTo(R, 195)
  ctx.stroke()

  // What is owed
  ctx.fillStyle = MUTED
  ctx.font = `600 22px ${FONT}`
  ctx.fillText('AMOUNT OWED', L, 255)
  ctx.fillStyle = RED
  ctx.font = `700 64px ${FONT}`
  ctx.fillText(formatUGX(n.owed), L, 330)
  ctx.textAlign = 'right'
  ctx.font = `700 26px ${FONT}`
  ctx.fillText(n.part ? 'PART PAID · BALANCE NOT PAID' : 'NOT PAID', R, 300)
  if (n.daysWithout > 0) {
    ctx.font = `600 22px ${FONT}`
    ctx.fillText(`${daysWord(n.daysWithout)} without paying`, R, 338)
  }
  ctx.textAlign = 'left'

  const rows = [
    [
      ['Tenant', n.tenantName],
      ['Tenant phone', n.tenantPhone],
      ['Property', n.property],
      ['Landlord', n.landlordName],
    ],
    [
      ['Rent', n.rent > 0 ? `${formatUGX(n.rent)} a month` : '—'],
      ['Rental time ended on', n.endedOn ? day(n.endedOn) : 'Not started: no rent paid yet'],
      ['Owed for', n.how || '—'],
      ['Days without paying', n.daysWithout > 0 ? daysWord(n.daysWithout) : '—', n.daysWithout > 0 ? RED : null],
    ],
  ]
  const colW = (R - L - 60) / 2
  rows.forEach((col, ci) => {
    const x = L + ci * (colW + 60)
    col.forEach(([label, value, tone], ri) => {
      const y = 400 + ri * 78
      ctx.fillStyle = MUTED
      ctx.font = `400 20px ${FONT}`
      ctx.fillText(label, x, y)
      ctx.fillStyle = tone ?? INK
      ctx.font = `600 26px ${FONT}`
      ctx.fillText(fit(ctx, value || '—', colW), x, y + 34)
    })
  })

  const fy = H - 110
  ctx.strokeStyle = LINE
  ctx.lineWidth = 1.5
  ctx.beginPath()
  ctx.moveTo(L, fy)
  ctx.lineTo(R, fy)
  ctx.stroke()
  ctx.fillStyle = MUTED
  ctx.font = `400 19px ${FONT}`
  ctx.fillText(
    fit(ctx, 'This notice is not a receipt: no payment was received for the amount above. Please pay your landlord as soon as you can.', R - L),
    L,
    fy + 40,
  )
  return c
}

const standaloneIOS = () => /iP(hone|ad|od)/.test(navigator.userAgent) && window.matchMedia?.('(display-mode: standalone)').matches

function saveBlob(blob, name) {
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = name
  document.body.appendChild(a)
  a.click()
  a.remove()
  setTimeout(() => URL.revokeObjectURL(url), 4000)
}

// Made in one go, with no waiting: phones only open the share list straight from the tap itself
function makeFile(r) {
  const canvas = r.kind === 'unpaid' ? drawUnpaidNotice(r) : drawReceipt(r)
  const bytes = Uint8Array.from(atob(canvas.toDataURL('image/png').split(',')[1]), (c) => c.charCodeAt(0))
  const blob = new Blob([bytes], { type: 'image/png' })
  const name = receiptFileName(r)
  return { blob, name, file: new File([blob], name, { type: 'image/png' }) }
}

// Draw it and save it as a PNG (phones without download support get the share sheet)
export async function downloadReceipt(r) {
  const { blob, name, file } = makeFile(r)
  if (standaloneIOS() && navigator.canShare?.({ files: [file] })) {
    try {
      await navigator.share({ files: [file], title: name })
      return
    } catch {
      /* cancelled: fall back to a normal download */
    }
  }
  saveBlob(blob, name)
}

// Can this device send the receipt picture to another app (WhatsApp…)? Phones can; most computers cannot.
// Where it can't, the WhatsApp button is not shown at all.
export function canShareReceiptImage() {
  try {
    if (typeof navigator === 'undefined' || !navigator.canShare || !navigator.share) return false
    return navigator.canShare({ files: [new File(['x'], 'receipt.png', { type: 'image/png' })] })
  } catch {
    return false
  }
}

// The same PNG as the download, handed straight to the phone's share sheet: pick WhatsApp, then the person.
// Nothing is downloaded first. (A web page cannot open one chosen WhatsApp chat with a picture attached, so
// WhatsApp is chosen in the sheet the phone shows.)
export async function shareReceiptImage(r) {
  try {
    await navigator.share({ files: [makeFile(r).file] }) // the picture only: no text, no link
    return 'shared'
  } catch (e) {
    // Closed without sending, or the list is already open: nothing to do
    if (e?.name === 'AbortError' || e?.name === 'InvalidStateError') return 'cancelled'
    throw e
  }
}
