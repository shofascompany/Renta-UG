import test from 'node:test'
import assert from 'node:assert/strict'
import jsqrModule from 'jsqr'
import { stickerShapes, stickerPdf, STICKER, STICKER_TITLE, CODE_LABEL, PER_PAGE } from '../src/lib/stickers.js'
import { roomLink, formatRoomCode } from '../src/lib/roomCode.js'

const jsQR = jsqrModule.default ?? jsqrModule

const COLOR = { white: [255, 255, 255], dot: [15, 118, 110], eye: [10, 59, 56], eyeDot: [15, 118, 110], logo: [13, 148, 136], brand: [15, 118, 110] }
const inRR = (px, py, s) => {
  if (px < s.x || py < s.y || px > s.x + s.w || py > s.y + s.h) return false
  const cx = Math.min(Math.max(px, s.x + s.r), s.x + s.w - s.r)
  const cy = Math.min(Math.max(py, s.y + s.r), s.y + s.h - s.r)
  return (px - cx) ** 2 + (py - cy) ** 2 <= s.r * s.r
}
const inPoly = (x, y, pts) => {
  let inside = false
  for (let i = 0, j = pts.length - 1; i < pts.length; j = i++) {
    const [xi, yi] = pts[i]
    const [xj, yj] = pts[j]
    if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) inside = !inside
  }
  return inside
}
const bbox = (s) =>
  s.k === 'circle' ? [s.x - s.r, s.y - s.r, s.x + s.r, s.y + s.r]
  : s.k === 'poly' ? [Math.min(...s.pts.map((p) => p[0])), Math.min(...s.pts.map((p) => p[1])), Math.max(...s.pts.map((p) => p[0])), Math.max(...s.pts.map((p) => p[1]))]
  : [s.x, s.y, s.x + s.w, s.y + s.h]
const inside = (s, x, y) => (s.k === 'circle' ? (x - s.x) ** 2 + (y - s.y) ** 2 <= s.r * s.r : s.k === 'poly' ? inPoly(x, y, s.pts) : inRR(x, y, s))

// Paints the sticker's shapes in order, as the printer would (text and the thin cutting line left out), on a grey table
function raster(sticker, pxPerMm) {
  const pad = 6 // mm of table around the sticker
  const w = Math.round((sticker.w + 2 * pad) * pxPerMm)
  const h = Math.round((sticker.h + 2 * pad) * pxPerMm)
  const pixels = new Uint8ClampedArray(w * h * 4).fill(200)
  for (const s of sticker.shapes) {
    if (s.k === 'text' || !s.fill) continue
    const [x0, y0, x1, y1] = bbox(s).map((v) => (v + pad) * pxPerMm)
    for (let py = Math.max(0, Math.floor(y0)); py < Math.min(h, Math.ceil(y1)); py++) {
      for (let px = Math.max(0, Math.floor(x0)); px < Math.min(w, Math.ceil(x1)); px++) {
        if (!inside(s, (px + 0.5) / pxPerMm - pad, (py + 0.5) / pxPerMm - pad)) continue
        const i = (py * w + px) * 4
        ;[pixels[i], pixels[i + 1], pixels[i + 2]] = COLOR[s.fill]
        pixels[i + 3] = 255
      }
    }
  }
  return { pixels, w, h }
}

test('a printed sticker scans: QR code with the logo, then only the title and its 8-digit code', () => {
  const spread = Array.from({ length: 12 }, (_, i) => String(10000000 + ((i * 2654435761) % 90000000)))
  for (const code of ['48213907', '99999999', '10000001', '70000000', ...spread]) {
    const sticker = stickerShapes(code)
    assert.ok(sticker.logo, 'the logo is in the middle')
    for (const pxPerMm of [3, 4, 6]) {
      const { pixels, w, h } = raster(sticker, pxPerMm)
      assert.equal(jsQR(pixels, w, h, { inversionAttempts: 'dontInvert' })?.data, roomLink(code), `${code} at ${pxPerMm} px a mm`)
    }
    // Nothing else is written on it: the title, then "or connect with code" and its 8 digits (no name, no landlord)
    const texts = sticker.shapes.filter((s) => s.k === 'text')
    assert.deepEqual(texts.map((s) => s.text), [STICKER_TITLE, CODE_LABEL, formatRoomCode(code)])
    assert.ok(texts[1].y > texts[0].y && texts[2].x > texts[1].x, 'the code line is under the title, the digits after the words')
  }
})

test('the title sits at the bottom, clear of the QR code (a scanner needs white around it)', () => {
  const { shapes, qr } = stickerShapes('48213907')
  const title = shapes.find((s) => s.fill === 'brand')
  const code = shapes.find((s) => s.fill === 'code')
  const module = qr.w / 33
  assert.ok(title.y - (qr.y + qr.w) >= 3 * module, 'at least 3 modules of white under the code')
  assert.ok(qr.x >= 3 * module && qr.y >= 3 * module, 'and around it')
  assert.ok(code.y > title.y + title.h && code.y + code.size / 2 < STICKER.h - 1.5, 'the 8 digits fit under the title')
})

test('the PDF: a sound file, 12 stickers a page, every dot exactly where the scannable drawing has it', async () => {
  const codes = Array.from({ length: 14 }, (_, i) => String(30000000 + i * 7919))
  const bytes = new Uint8Array(await (await stickerPdf(codes, { compress: false })).arrayBuffer())
  const text = new TextDecoder('latin1').decode(bytes)
  assert.ok(text.startsWith('%PDF-1.4') && text.trimEnd().endsWith('%%EOF'))

  // Every object is where the cross-reference table says
  const xref = text.slice(text.lastIndexOf('\nxref\n') + 1)
  const offsets = xref.split('\n').slice(3).filter((l) => / n $/.test(l)).map((l) => Number(l.slice(0, 10)))
  offsets.forEach((o, i) => assert.ok(text.startsWith(`${i + 1} 0 obj`, o), `object ${i + 1}`))
  assert.equal(Number(text.match(/startxref\n(\d+)/)[1]), text.lastIndexOf('\nxref\n') + 1)
  assert.match(text, /\/Count 2 >>/) // 14 stickers: 2 pages

  // Read the stickers back from the pages: their place, and the dots stamped on each
  const found = []
  for (const line of text.split('\n')) {
    const s = line.match(/^q 1 0 0 1 ([\d.]+) ([\d.]+) cm \/S1 Do$/)
    if (s) found.push({ x: Number(s[1]), y: Number(s[2]), dots: [] })
    const d = line.match(/^q 1 0 0 1 ([\d.]+) ([\d.]+) cm \/D Do Q$/)
    if (d) found.at(-1).dots.push(`${d[1]},${d[2]}`)
  }
  assert.equal(found.length, codes.length)
  const r3 = (v) => String(Math.round(v * 1000) / 1000)
  codes.forEach((code, i) => {
    const want = stickerShapes(code).shapes.filter((s) => s.fill === 'dot').map((s) => `${r3(s.x)},${r3(s.y)}`)
    assert.deepEqual(found[i].dots, want, `dots of sticker ${i + 1}`)
  })
  // Columns of 3, rows of 4, fully on the A4 page
  assert.deepEqual([found[0].x < found[1].x, found[1].x < found[2].x, found[3].x === found[0].x, found[3].y > found[0].y], [true, true, true, true])
  for (const f of found) assert.ok(f.x >= 5 && f.y >= 5 && f.x + STICKER.w <= 205 && f.y + STICKER.h <= 292)
  // The words: the title and "or connect with code" (drawn once, shared by every sticker), and each sticker's own code
  assert.equal(text.match(/\(Scan to connect to this room\) Tj/g).length, 1)
  assert.equal(text.match(/\(or connect with code\) Tj/g).length, 1)
  for (const code of codes) assert.equal(text.split(`(${formatRoomCode(code)}) Tj`).length - 1, 1, `code ${code} printed once`)
  assert.equal(text.match(/\) Tj/g).length, 2 + codes.length)
})

test('one sticker on a page of its own size, to print at 100%', async () => {
  const text = new TextDecoder('latin1').decode(new Uint8Array(await (await stickerPdf(['48213907'], { compress: false, single: true })).arrayBuffer()))
  const [w, h] = text.match(/MediaBox \[0 0 ([\d.]+) ([\d.]+)\]/).slice(1).map(Number)
  assert.ok(Math.abs(w - (STICKER.w * 72) / 25.4) < 0.01 && Math.abs(h - (STICKER.h * 72) / 25.4) < 0.01)
  assert.match(text, /\/Count 1 >>/)
  assert.match(text, /^q 1 0 0 1 0 0 cm \/S1 Do$/m)
  assert.match(text, /\(4821 3907\) Tj/)
})

test('a batch of 200 stickers makes one small PDF, quickly', async () => {
  const codes = Array.from({ length: 200 }, (_, i) => String(20000000 + i * 37))
  const started = Date.now()
  const blob = await stickerPdf(codes)
  const seconds = (Date.now() - started) / 1000
  const text = new TextDecoder('latin1').decode(new Uint8Array(await blob.arrayBuffer()))
  assert.match(text, new RegExp(`/Count ${Math.ceil(200 / PER_PAGE)} >>`))
  assert.ok(blob.size < 2_000_000, `${(blob.size / 1e6).toFixed(2)} MB`)
  assert.ok(seconds < 20, `${seconds.toFixed(1)} s`) // ~1.5 s alone; generous, as all test files run at once
  console.log(`  200 stickers: ${Math.ceil(200 / PER_PAGE)} pages, ${(blob.size / 1e6).toFixed(2)} MB, ${seconds.toFixed(2)} s`)
})
