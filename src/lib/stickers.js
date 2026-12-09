// QR stickers for houses and rooms (database/71). Only the QR code (Renta style, logo in the middle), "Scan to connect
// to this room" and, at the very bottom, the sticker's 8-digit code (for typing in when a phone can't scan).
//   stickerPdf(codes)                 → a PDF of A4 pages, 12 stickers a page (62 × 68 mm), drawn as vectors
//   stickerPdf([code], { single })    → one sticker on a page of its own size (print at 100%)
// Both draw the same shapes (stickerShapes), so tests/stickers.test.mjs can check that what is printed really scans.
import { qrArt, logoBox, DOT, DOT_RADIUS, EYE, ALIGN, COLORS } from './qrArt.js'
import { roomLink, formatRoomCode } from './roomCode.js'

export const STICKER_TITLE = 'Scan to connect to this room'
export const CODE_LABEL = 'or connect with code'

// One sticker, in millimetres
export const STICKER = { w: 62, h: 68, r: 5, qr: 42, qrTop: 5, titleY: 51, titleH: 7, titleX: 4, codeBase: 64.6, codeSize: 4.2 }

// Helvetica-Bold character widths (per 1000 of the font size), for placing the words (a built-in PDF font: nothing
// to embed). Digits are all 556 wide.
const HELV_BOLD = { ' ': 278, S: 667, a: 556, c: 556, d: 611, e: 556, h: 611, i: 278, m: 889, n: 611, o: 611, r: 389, s: 556, t: 333, w: 778 }
const CAP_HEIGHT = 0.718
const textWidth = (text, size) => ([...text].reduce((w, c) => w + (HELV_BOLD[c] ?? 556), 0) / 1000) * size
// A4 sheet: 3 × 4 stickers with a small gap to cut between them
const PAGE = { w: 210, h: 297, cols: 3, rows: 4, gap: 3 }
export const PER_PAGE = PAGE.cols * PAGE.rows

const HOUSE = [[16, 4.2], [29.2, 16], [25.6, 16], [25.6, 27.4], [6.4, 27.4], [6.4, 16], [2.8, 16]]

// Every shape of one sticker, in drawing order (later ones paint over earlier ones). Fills are names; each renderer picks
// the colour (the PDF uses plain colours, the picture uses the gradients of the page).
//   { k: 'rr', x, y, w, h, r, fill } | { k: 'rr', …, stroke, lw } | { k: 'circle', x, y, r, fill }
//   { k: 'poly', pts, fill, stroke, lw } | { k: 'text', x, y, text, size, maxW, fill }
// `own: true` marks what differs from sticker to sticker besides the dots (the printed code).
export function stickerShapes(code) {
  const S = STICKER
  const art = qrArt(roomLink(code), { paths: false })
  const cell = S.qr / art.size
  const qx = (S.w - S.qr) / 2
  const qy = S.qrTop
  const at = (x, y) => [qx + x * cell, qy + y * cell]
  const shapes = []
  const rr = (x, y, w, h, r, fill) => {
    const [mx, my] = at(x, y)
    shapes.push({ k: 'rr', x: mx, y: my, w: w * cell, h: h * cell, r: r * cell, fill })
  }

  shapes.push({ k: 'rr', x: 0, y: 0, w: S.w, h: S.h, r: S.r, fill: 'white' })

  const o = (1 - DOT) / 2
  for (const [x, y] of art.cells) rr(x + o, y + o, DOT, DOT, DOT_RADIUS, 'dot')
  for (const [x, y] of art.eyes) {
    rr(x, y, 7, 7, EYE.ring, 'eye')
    rr(x + 1, y + 1, 5, 5, EYE.hole, 'white')
    rr(x + 2, y + 2, 3, 3, EYE.dot, 'eyeDot')
  }
  for (const [x, y] of art.aligns) {
    rr(x, y, 5, 5, ALIGN.ring, 'eye')
    rr(x + 1, y + 1, 3, 3, ALIGN.hole, 'white')
    rr(x + 2, y + 2, 1, 1, ALIGN.dot, 'eyeDot')
  }

  // The logo, on its 32 × 32 grid
  const box = logoBox(art.hole)
  let logo = null
  if (box) {
    const u = box.scale * cell // mm per logo unit
    const [lx, ly] = at(box.x, box.y)
    const L = (x, y) => [lx + x * u, ly + y * u]
    logo = { x: lx, y: ly, w: 32 * u }
    shapes.push({ k: 'rr', x: lx, y: ly, w: 32 * u, h: 32 * u, r: 8 * u, fill: 'logo' })
    shapes.push({ k: 'poly', pts: HOUSE.map(([x, y]) => L(x, y)), fill: 'white', stroke: 'white', lw: 1.6 * u })
    const [cx, cy] = L(20.6, 6.6)
    shapes.push({ k: 'rr', x: cx, y: cy, w: 3.4 * u, h: 6.2 * u, r: 0, fill: 'white' })
    const [dx, dy] = L(12.6, 21.2)
    shapes.push({ k: 'rr', x: dx, y: dy, w: 6.8 * u, h: 7 * u, r: 0, fill: 'logo' })
    const [ox, oy] = L(16, 21.2)
    shapes.push({ k: 'circle', x: ox, y: oy, r: 3.4 * u, fill: 'logo' })
  }

  // The title, the 8-digit code under it, and a thin line around the sticker to cut along
  const tw = S.w - 2 * S.titleX
  shapes.push({ k: 'rr', x: S.titleX, y: S.titleY, w: tw, h: S.titleH, r: S.titleH / 2, fill: 'brand' })
  shapes.push({ k: 'text', x: S.w / 2, y: S.titleY + S.titleH / 2, text: STICKER_TITLE, size: 3.1, maxW: tw - 5, fill: 'white' })
  // "or connect with code 4821 3907" on one line: the words smaller and grey, the digits big. Every code is equally wide
  // (digits all have the same width), so the words sit in the same place on every sticker and are drawn once.
  const label = { text: CODE_LABEL, size: 2.6 }
  const gap = 1.4
  const labelW = textWidth(label.text, label.size)
  const codeW = textWidth(formatRoomCode(code), S.codeSize)
  const left = (S.w - (labelW + gap + codeW)) / 2
  const mid = (size) => S.codeBase - (CAP_HEIGHT * size) / 2 // same baseline for both sizes
  shapes.push({ k: 'text', x: left + labelW / 2, y: mid(label.size), text: label.text, size: label.size, maxW: tw, fill: 'muted' })
  shapes.push({ k: 'text', x: left + labelW + gap + codeW / 2, y: mid(S.codeSize), text: formatRoomCode(code), size: S.codeSize, maxW: tw, fill: 'code', own: true })
  shapes.push({ k: 'rr', x: 0.15, y: 0.15, w: S.w - 0.3, h: S.h - 0.3, r: S.r, stroke: 'border', lw: 0.3 })

  return { w: S.w, h: S.h, size: art.size, shapes, qr: { x: qx, y: qy, w: S.qr }, logo }
}

// ── PDF (vectors), written directly: a batch of 200 is ~120,000 dots, so each dot is drawn ONCE (a form) and only
// stamped at its place, and everything that is the same on every sticker (white card, corner eyes, logo, title) is
// drawn once too. Fast on a phone, and small. Inside, the units are millimetres from the sticker's top left corner.
const SOLID = { white: '#ffffff', dot: COLORS.from, eye: COLORS.eye, eyeDot: COLORS.eyeDot, logo: '#0d9488', brand: COLORS.from, border: '#a7e3da', code: COLORS.eye, muted: '#5b6b7a' }
const PT = 72 / 25.4 // points in a millimetre
const K = 0.5522847498 // a quarter circle as a cubic curve
const n = (v) => String(Math.round(v * 1000) / 1000)
const rgb = (hex) => [1, 3, 5].map((i) => n(parseInt(hex.slice(i, i + 2), 16) / 255)).join(' ')

function rrPath(x, y, w, h, r) {
  if (!r) return `${n(x)} ${n(y)} ${n(w)} ${n(h)} re`
  const k = r * K
  const X = x + w
  const Y = y + h
  return (
    `${n(x + r)} ${n(y)} m ${n(X - r)} ${n(y)} l ${n(X - r + k)} ${n(y)} ${n(X)} ${n(y + r - k)} ${n(X)} ${n(y + r)} c ` +
    `${n(X)} ${n(Y - r)} l ${n(X)} ${n(Y - r + k)} ${n(X - r + k)} ${n(Y)} ${n(X - r)} ${n(Y)} c ` +
    `${n(x + r)} ${n(Y)} l ${n(x + r - k)} ${n(Y)} ${n(x)} ${n(Y - r + k)} ${n(x)} ${n(Y - r)} c ` +
    `${n(x)} ${n(y + r)} l ${n(x)} ${n(y + r - k)} ${n(x + r - k)} ${n(y)} ${n(x + r)} ${n(y)} c h`
  )
}
function circlePath(cx, cy, r) {
  const k = r * K
  return (
    `${n(cx + r)} ${n(cy)} m ${n(cx + r)} ${n(cy + k)} ${n(cx + k)} ${n(cy + r)} ${n(cx)} ${n(cy + r)} c ` +
    `${n(cx - k)} ${n(cy + r)} ${n(cx - r)} ${n(cy + k)} ${n(cx - r)} ${n(cy)} c ` +
    `${n(cx - r)} ${n(cy - k)} ${n(cx - k)} ${n(cy - r)} ${n(cx)} ${n(cy - r)} c ` +
    `${n(cx + k)} ${n(cy - r)} ${n(cx + r)} ${n(cy - k)} ${n(cx + r)} ${n(cy)} c h`
  )
}

// PDF drawing commands for the shapes of a sticker (millimetres, y going down)
function shapeOps(s) {
  if (s.k === 'text') {
    const size = Math.min(s.size, s.maxW / textWidth(s.text, 1))
    const x = s.x - textWidth(s.text, size) / 2
    const base = s.y + (CAP_HEIGHT * size) / 2
    // Text is drawn upright: flip back for it
    return `q 1 0 0 -1 ${n(x)} ${n(base)} cm BT /F1 ${n(size)} Tf ${rgb(SOLID[s.fill])} rg 0 0 Td (${s.text}) Tj ET Q`
  }
  if (s.k === 'rr' && s.stroke) return `${rgb(SOLID[s.stroke])} RG ${n(s.lw)} w ${rrPath(s.x, s.y, s.w, s.h, s.r)} S`
  const fill = `${rgb(SOLID[s.fill])} rg`
  if (s.k === 'circle') return `${fill} ${circlePath(s.x, s.y, s.r)} f`
  if (s.k === 'poly') {
    const path = s.pts.map(([x, y], i) => `${n(x)} ${n(y)} ${i ? 'l' : 'm'}`).join(' ')
    return `${fill} ${rgb(SOLID[s.stroke])} RG ${n(s.lw)} w 1 j ${path} h B`
  }
  return `${fill} ${rrPath(s.x, s.y, s.w, s.h, s.r)} f`
}

const isDot = (s) => s.fill === 'dot'

// Builds the file. Objects: 1 catalog, 2 page list, 3 font, 4 info, then the forms, then each page and its content.
async function writePdf({ forms, pages, title, compress, sheet }) {
  const enc = new TextEncoder()
  const deflate = async (text) => {
    const bytes = enc.encode(text)
    if (!compress || typeof CompressionStream === 'undefined') return { bytes, filter: '' }
    const zipped = await new Response(new Blob([bytes]).stream().pipeThrough(new CompressionStream('deflate'))).arrayBuffer()
    return { bytes: new Uint8Array(zipped), filter: ' /Filter /FlateDecode' }
  }
  const objects = [] // [number, head (text), stream bytes | null]
  const add = (head, stream = null) => objects.push([objects.length + 1, head, stream]) && objects.length

  add('<< /Type /Catalog /Pages 2 0 R >>')
  add('') // page list, filled in below
  add('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>')
  add(`<< /Title (${title.replace(/[()\\]/g, '').replace(/[^\x20-\x7e]/g, '-')}) /Producer (Renta UG) >>`)

  const formRefs = []
  for (const f of forms) {
    const { bytes, filter } = await deflate(f.ops)
    const num = add(`<< /Type /XObject /Subtype /Form /BBox [${f.bbox.map(n).join(' ')}] /Resources << /Font << /F1 3 0 R >> >> /Length ${bytes.length}${filter} >>`, bytes)
    formRefs.push(`/${f.name} ${num} 0 R`)
  }
  const kids = []
  for (const ops of pages) {
    const { bytes, filter } = await deflate(ops)
    const content = add(`<< /Length ${bytes.length}${filter} >>`, bytes)
    kids.push(
      add(
        `<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${n(sheet.w * PT)} ${n(sheet.h * PT)}] ` +
          `/Resources << /XObject << ${formRefs.join(' ')} >> /Font << /F1 3 0 R >> /ProcSet [/PDF /Text] >> /Contents ${content} 0 R >>`,
      ),
    )
  }
  objects[1][1] = `<< /Type /Pages /Kids [${kids.map((k) => `${k} 0 R`).join(' ')}] /Count ${kids.length} >>`

  const parts = [enc.encode('%PDF-1.4\n'), new Uint8Array([0x25, 0xe2, 0xe3, 0xcf, 0xd3, 0x0a])]
  let size = parts[0].length + parts[1].length
  const offsets = []
  for (const [num, head, stream] of objects) {
    offsets.push(size)
    const bits = stream
      ? [enc.encode(`${num} 0 obj\n${head}\nstream\n`), stream, enc.encode('\nendstream\nendobj\n')]
      : [enc.encode(`${num} 0 obj\n${head}\nendobj\n`)]
    for (const b of bits) {
      parts.push(b)
      size += b.length
    }
  }
  const xref =
    `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n` +
    offsets.map((o) => `${String(o).padStart(10, '0')} 00000 n \n`).join('') +
    `trailer\n<< /Size ${objects.length + 1} /Root 1 0 R /Info 4 0 R >>\nstartxref\n${size}\n%%EOF\n`
  parts.push(enc.encode(xref))
  return new Blob(parts, { type: 'application/pdf' })
}

// All the stickers of a batch, 12 to an A4 page → a PDF file (Blob). single: one sticker per page of its own size.
export async function stickerPdf(codes, { title = 'Renta UG QR stickers', compress = true, single = false } = {}) {
  const { w, h } = STICKER
  const sheet = single ? { w, h, cols: 1, rows: 1, gap: 0 } : PAGE
  const perPage = sheet.cols * sheet.rows
  const left = (sheet.w - (sheet.cols * w + (sheet.cols - 1) * sheet.gap)) / 2
  const top = (sheet.h - (sheet.rows * h + (sheet.rows - 1) * sheet.gap)) / 2
  const forms = []
  const fixed = new Map() // what every sticker of this QR size shares → its form's name
  const pages = []
  let ops = []
  codes.forEach((code, i) => {
    const k = i % perPage
    if (!k) {
      if (ops.length) pages.push([...ops, 'Q'].join('\n'))
      // millimetres from the page's top left corner
      ops = [`q ${n(PT)} 0 0 ${n(-PT)} 0 ${n(sheet.h * PT)} cm`]
    }
    const sticker = stickerShapes(code)
    const dots = sticker.shapes.filter(isDot)
    if (!forms.length) {
      const d = dots[0]
      forms.push({ name: 'D', bbox: [0, 0, d.w, d.h], ops: shapeOps({ ...d, x: 0, y: 0 }) })
    }
    const key = sticker.size // same size of QR code: same eyes, logo and title
    if (!fixed.has(key)) {
      const name = `S${fixed.size + 1}`
      fixed.set(key, name)
      forms.push({ name, bbox: [0, 0, w, h], ops: sticker.shapes.filter((s) => !isDot(s) && !s.own).map(shapeOps).join('\n') })
    }
    const x = left + (k % sheet.cols) * (w + sheet.gap)
    const y = top + Math.floor(k / sheet.cols) * (h + sheet.gap)
    // The shared parts first (the white card is under the dots), then each dot in its place, then its own code
    ops.push(`q 1 0 0 1 ${n(x)} ${n(y)} cm /${fixed.get(key)} Do`)
    for (const s of dots) ops.push(`q 1 0 0 1 ${n(s.x)} ${n(s.y)} cm /D Do Q`)
    for (const s of sticker.shapes) if (s.own) ops.push(shapeOps(s))
    ops.push('Q')
  })
  if (ops.length) pages.push([...ops, 'Q'].join('\n'))
  return writePdf({ forms, pages, title, compress, sheet })
}

// Saves a file to the device (Downloads)
export function saveFile(blob, name) {
  const url = URL.createObjectURL(blob)
  const a = Object.assign(document.createElement('a'), { href: url, download: name })
  document.body.append(a)
  a.click()
  a.remove()
  setTimeout(() => URL.revokeObjectURL(url), 10_000)
}

// A batch's PDF, straight to Downloads: renta-qr-stickers-batch-3.pdf
export async function downloadBatch(batch, codes) {
  saveFile(await stickerPdf(codes, { title: `Renta UG QR stickers · batch ${batch}` }), `renta-qr-stickers-batch-${batch}.pdf`)
}

// One sticker on a page of its own size, to print at 100%. name: "Room 3 · Kira Rentals"
export async function downloadSticker(code, name) {
  const base = `renta-sticker-${String(name || code).toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '')}`
  saveFile(await stickerPdf([code], { title: `Renta UG QR sticker · ${name || code}`, single: true }), `${base}.pdf`)
}
