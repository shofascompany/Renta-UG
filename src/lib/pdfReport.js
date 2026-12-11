// Reports as PDF: an A4 page with, from the top: "Renta UG", the title of the report, the landlord's details and
// the day it was downloaded, an optional summary, then the report table (and any more tables, each under its own
// heading). No website name or address anywhere.
// Columns are { label, value(row), nowrap? }. The PDF library loads only when a PDF is asked for (it is large).
import { prettyPhone } from './phone.js'

const TEAL = [15, 118, 110]
const TEAL_DARK = [11, 79, 74]
const INK = [15, 23, 42]
const MUTED = [100, 116, 139]
const LINE = [226, 232, 240]
const SOFT = [248, 250, 252]
const ZONE = 'Africa/Kampala'

// Money columns (label ends with "(UGX)") are right-aligned and written "1,250,000"
const isMoney = (c) => /\(UGX\)$/.test(c.label)
const cell = (c, row) => {
  const v = c.value(row)
  if (v === null || v === undefined) return ''
  return isMoney(c) && typeof v === 'number' ? v.toLocaleString('en-US') : String(v)
}

// The signed-in landlord, for the details on the report: name, phone and email (sign-in-only emails are left out)
export const landlordOf = (auth) => ({
  name: auth?.user?.name ?? '',
  phone: auth?.profile?.phone ?? '',
  email: /@phone-signin\.example\.com$/i.test(auth?.user?.email ?? '') ? '' : auth?.user?.email ?? '',
})

// The Renta UG mark: a white tile with a house
function logo(doc, x, y, s) {
  doc.setFillColor(255, 255, 255)
  doc.roundedRect(x, y, s, s, s * 0.24, s * 0.24, 'F')
  doc.setFillColor(...TEAL)
  const u = s / 34
  doc.triangle(x + 7 * u, y + 17 * u, x + 17 * u, y + 7.5 * u, x + 27 * u, y + 17 * u, 'F')
  doc.rect(x + 10 * u, y + 16.5 * u, 14 * u, 10.5 * u, 'F')
  doc.setFillColor(255, 255, 255)
  doc.rect(x + 15.25 * u, y + 20 * u, 3.5 * u, 7 * u, 'F')
}

/**
 * @param {string} filename   e.g. "renta-general-report-2026.pdf"
 * @param {object} opts       { title, subtitle, landlord?: { name, phone, email } (landlordOf(auth)), owner? (a name
 *                              only, older callers), columns, rows, totals?: string[] (a last bold row),
 *                              summary?: [label, value][] (a small table of key figures above the main table),
 *                              sections?: { title, subtitle?, columns, rows, totals?, empty? }[] (more tables after
 *                              the main one, each under its own heading, e.g. the utility fees of the general report),
 *                              empty? (what the main table says when it has no rows) }
 */
export async function downloadPDF(filename, { title, subtitle = '', landlord = null, owner = '', columns, rows, totals = null, summary = null, sections = null, empty = 'Nothing to show for this report.' }) {
  const [{ jsPDF }, { autoTable }] = await Promise.all([import('jspdf'), import('jspdf-autotable')])
  const landscape = columns.length > 6
  const doc = new jsPDF({ orientation: landscape ? 'landscape' : 'portrait', unit: 'pt', format: 'a4' })
  const W = doc.internal.pageSize.getWidth()
  const M = 40
  const now = new Date()
  const madeDay = now.toLocaleDateString('en-GB', { day: 'numeric', month: 'long', year: 'numeric', timeZone: ZONE })
  const madeTime = now.toLocaleTimeString('en-GB', { hour: 'numeric', minute: '2-digit', hour12: true, timeZone: ZONE })
  const who = landlord ?? { name: owner }
  doc.setProperties({ title, subject: title, author: who.name || 'Renta UG', creator: 'Renta UG' })

  // 1 · Renta UG
  doc.setFillColor(...TEAL)
  doc.rect(0, 0, W, 72, 'F')
  doc.setFillColor(...TEAL_DARK)
  doc.rect(0, 72, W, 3, 'F')
  logo(doc, M, 19, 34)
  doc.setTextColor(255, 255, 255)
  doc.setFont('helvetica', 'bold')
  doc.setFontSize(21)
  doc.text('Renta UG', M + 46, 43)

  // 2 · The title of the report
  let y = 110
  doc.setTextColor(...INK)
  doc.setFont('helvetica', 'bold')
  doc.setFontSize(18)
  const titleLines = doc.splitTextToSize(title, W - 2 * M)
  doc.text(titleLines, M, y)
  y += (titleLines.length - 1) * 21
  if (subtitle) {
    doc.setFont('helvetica', 'normal')
    doc.setFontSize(10)
    doc.setTextColor(...MUTED)
    const sub = doc.splitTextToSize(subtitle, W - 2 * M)
    doc.text(sub, M, y + 18)
    y += 18 + (sub.length - 1) * 12
  }

  // 3 · The landlord's details and the day it was downloaded
  const cardY = y + 18
  const colW = (W - 2 * M) / 2
  const contact = [who.phone && prettyPhone(who.phone), who.email].filter(Boolean)
  doc.setFont('helvetica', 'bold')
  doc.setFontSize(11)
  const nameLines = doc.splitTextToSize(who.name || '—', colW - 28)
  const cardH = Math.max(76, 38 + nameLines.length * 13 + contact.length * 13)
  doc.setFillColor(...SOFT)
  doc.setDrawColor(...LINE)
  doc.setLineWidth(0.75)
  doc.roundedRect(M, cardY, W - 2 * M, cardH, 8, 8, 'FD')
  doc.line(M + colW, cardY + 12, M + colW, cardY + cardH - 12)
  const block = (x, label, strong, lines) => {
    doc.setFont('helvetica', 'bold')
    doc.setFontSize(7.5)
    doc.setTextColor(...MUTED)
    doc.text(label, x, cardY + 20)
    doc.setFontSize(11)
    doc.setTextColor(...INK)
    doc.text(strong, x, cardY + 36)
    doc.setFont('helvetica', 'normal')
    doc.setFontSize(9.5)
    doc.setTextColor(...MUTED)
    lines.forEach((l, i) => doc.text(doc.splitTextToSize(l, colW - 28)[0], x, cardY + 36 + strong.length * 13 + i * 13))
  }
  block(M + 16, 'LANDLORD', nameLines, contact)
  block(M + colW + 16, 'DOWNLOADED ON', [madeDay], [`at ${madeTime} (Kampala time)`])

  // 4 · The report: key figures first (optional), then the table
  let startY = cardY + cardH + 24
  const top = 58 // pages after the first start under their small header
  if (summary?.length) {
    autoTable(doc, {
      startY,
      margin: { left: M, right: M, top },
      tableWidth: Math.min(340, W - 2 * M),
      head: [[{ content: 'Summary', colSpan: 2 }]],
      body: summary.map(([label, value]) => [String(label), String(value)]),
      styles: { font: 'helvetica', fontSize: 9.5, cellPadding: 5, textColor: INK, lineColor: LINE, lineWidth: 0.5 },
      headStyles: { fillColor: [241, 245, 249], textColor: INK, fontStyle: 'bold' },
      columnStyles: { 0: { textColor: MUTED }, 1: { halign: 'right', fontStyle: 'bold' } },
    })
    startY = doc.lastAutoTable.finalY + 22
  }

  const table = (at, cols, list, foot, empty) => {
    const body = list.map((r) => cols.map((c) => cell(c, r)))
    autoTable(doc, {
      startY: at,
      margin: { left: M, right: M, top, bottom: 54 },
      head: [cols.map((c) => c.label)],
      body: body.length ? body : [[{ content: empty, colSpan: cols.length, styles: { halign: 'center', textColor: MUTED, fontStyle: 'italic' } }]],
      foot: foot ? [foot] : undefined,
      showFoot: foot ? 'lastPage' : 'never',
      styles: { font: 'helvetica', fontSize: 9, cellPadding: { top: 6, bottom: 6, left: 6, right: 6 }, textColor: INK, lineColor: LINE, lineWidth: 0.5, valign: 'middle' },
      headStyles: { fillColor: TEAL, textColor: 255, fontStyle: 'bold' },
      footStyles: { fillColor: [241, 245, 249], textColor: INK, fontStyle: 'bold' },
      alternateRowStyles: { fillColor: SOFT },
      // nowrap: a column kept on one line (dates, numbers)
      columnStyles: Object.fromEntries(cols.map((c, i) => [i, { ...(isMoney(c) && { halign: 'right' }), ...(c.nowrap && { cellWidth: 'wrap' }) }])),
    })
  }
  table(startY, columns, rows, totals, empty)

  // 5 · More tables, each under its own heading (a heading never sits alone at the bottom of a page)
  for (const s of sections ?? []) {
    let at = doc.lastAutoTable.finalY + 34
    if (at > doc.internal.pageSize.getHeight() - 150) {
      doc.addPage()
      at = top + 20
    }
    doc.setFont('helvetica', 'bold')
    doc.setFontSize(13)
    doc.setTextColor(...INK)
    doc.text(s.title, M, at)
    at += 10
    if (s.subtitle) {
      doc.setFont('helvetica', 'normal')
      doc.setFontSize(9.5)
      doc.setTextColor(...MUTED)
      const sub = doc.splitTextToSize(s.subtitle, W - 2 * M)
      doc.text(sub, M, at + 5)
      at += 5 + sub.length * 12
    }
    table(at, s.columns, s.rows ?? [], s.totals ?? null, s.empty ?? 'Nothing to show.')
  }

  // Every page: a small header (pages 2 on), and the footer with the day it was downloaded and the page number
  const pages = doc.getNumberOfPages()
  for (let i = 1; i <= pages; i++) {
    doc.setPage(i)
    const H = doc.internal.pageSize.getHeight()
    if (i > 1) {
      doc.setFont('helvetica', 'bold')
      doc.setFontSize(10)
      doc.setTextColor(...TEAL)
      doc.text('Renta UG', M, 32)
      doc.setFont('helvetica', 'normal')
      doc.setFontSize(9)
      doc.setTextColor(...MUTED)
      doc.text(doc.splitTextToSize(title, W / 2)[0], W - M, 32, { align: 'right' })
      doc.setDrawColor(...LINE)
      doc.setLineWidth(0.75)
      doc.line(M, 40, W - M, 40)
    }
    doc.setDrawColor(...LINE)
    doc.setLineWidth(0.75)
    doc.line(M, H - 38, W - M, H - 38)
    doc.setFont('helvetica', 'normal')
    doc.setFontSize(8)
    doc.setTextColor(...MUTED)
    doc.text(doc.splitTextToSize(`Renta UG · ${who.name ? `${who.name} · ` : ''}downloaded ${madeDay}, ${madeTime}`, W - 2 * M - 80)[0], M, H - 22)
    doc.text(`Page ${i} of ${pages}`, W - M, H - 22, { align: 'right' })
  }
  doc.save(filename)
}
