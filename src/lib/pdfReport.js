// Reports as PDF: a branded A4 page with a title, the landlord's name, the date and a table. The same columns as
// the CSV exports ({ label, value(row) }). The PDF library loads only when a PDF is asked for (it is large).
const TEAL = [15, 118, 110]
const INK = [15, 23, 42]
const MUTED = [100, 116, 139]

// Money columns (label ends with "(UGX)") are right-aligned and written "1,250,000"
const isMoney = (c) => /\(UGX\)$/.test(c.label)
const cell = (c, row) => {
  const v = c.value(row)
  if (v === null || v === undefined) return ''
  return isMoney(c) && typeof v === 'number' ? v.toLocaleString('en-US') : String(v)
}

/**
 * @param {string} filename   e.g. "renta-monthly-report-2026-12-05.pdf"
 * @param {object} opts       { title, subtitle, owner, columns, rows, totals?: string[] (a last bold row) }
 */
export async function downloadPDF(filename, { title, subtitle = '', owner = '', columns, rows, totals = null }) {
  const [{ jsPDF }, { autoTable }] = await Promise.all([import('jspdf'), import('jspdf-autotable')])
  const landscape = columns.length > 6
  const doc = new jsPDF({ orientation: landscape ? 'landscape' : 'portrait', unit: 'pt', format: 'a4' })
  const W = doc.internal.pageSize.getWidth()
  const M = 40

  // Header band
  doc.setFillColor(...TEAL)
  doc.rect(0, 0, W, 64, 'F')
  doc.setTextColor(255, 255, 255)
  doc.setFont('helvetica', 'bold')
  doc.setFontSize(18)
  doc.text('Renta UG', M, 40)
  doc.setFont('helvetica', 'normal')
  doc.setFontSize(10)
  doc.text('rentaug.store', W - M, 40, { align: 'right' })

  // Title block
  doc.setTextColor(...INK)
  doc.setFont('helvetica', 'bold')
  doc.setFontSize(16)
  doc.text(title, M, 96)
  doc.setFont('helvetica', 'normal')
  doc.setFontSize(10)
  doc.setTextColor(...MUTED)
  const made = new Date().toLocaleString('en-GB', { day: 'numeric', month: 'long', year: 'numeric', hour: 'numeric', minute: '2-digit', timeZone: 'Africa/Kampala' })
  doc.text([owner && `Landlord: ${owner}`, subtitle, `Made on ${made}`].filter(Boolean), M, 114)

  const body = rows.map((r) => columns.map((c) => cell(c, r)))
  autoTable(doc, {
    startY: 150,
    margin: { left: M, right: M, bottom: 50 },
    head: [columns.map((c) => c.label)],
    body,
    foot: totals ? [totals] : undefined,
    showFoot: totals ? 'lastPage' : 'never',
    styles: { font: 'helvetica', fontSize: 9, cellPadding: 5, textColor: INK, lineColor: [226, 232, 240], lineWidth: 0.5 },
    headStyles: { fillColor: TEAL, textColor: 255, fontStyle: 'bold' },
    footStyles: { fillColor: [241, 245, 249], textColor: INK, fontStyle: 'bold' },
    alternateRowStyles: { fillColor: [248, 250, 252] },
    columnStyles: Object.fromEntries(columns.map((c, i) => [i, isMoney(c) ? { halign: 'right' } : {}])),
  })

  // Page numbers + footer on every page
  const pages = doc.getNumberOfPages()
  for (let i = 1; i <= pages; i++) {
    doc.setPage(i)
    const H = doc.internal.pageSize.getHeight()
    doc.setFontSize(8)
    doc.setTextColor(...MUTED)
    doc.text('Made with Renta UG · rentaug.store', M, H - 24)
    doc.text(`Page ${i} of ${pages}`, W - M, H - 24, { align: 'right' })
  }
  doc.save(filename)
}
