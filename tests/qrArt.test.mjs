import test from 'node:test'
import assert from 'node:assert/strict'
import jsqrModule from 'jsqr'
import { qrArt, logoBox, DOT, DOT_RADIUS, EYE, ALIGN } from '../src/lib/qrArt.js'

const jsQR = jsqrModule.default ?? jsqrModule

const inRR = (px, py, x, y, w, h, r) => {
  if (px < x || py < y || px > x + w || py > y + h) return false
  const cx = Math.min(Math.max(px, x + r), x + w - r)
  const cy = Math.min(Math.max(py, y + r), y + h - r)
  return (px - cx) ** 2 + (py - cy) ** 2 <= r * r
}
// The Renta house (white) inside the logo tile, on its 32 × 32 grid
const HOUSE = [[16, 4.2], [29.2, 16], [25.6, 16], [25.6, 27.4], [6.4, 27.4], [6.4, 16], [2.8, 16]]
const inPoly = (x, y, pts) => {
  let inside = false
  for (let i = 0, j = pts.length - 1; i < pts.length; j = i++) {
    const [xi, yi] = pts[i]
    const [xj, yj] = pts[j]
    if (yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi) inside = !inside
  }
  return inside
}

// Draws the code the way the page and the poster do (dots, eyes, logo), pixel by pixel, as a camera would see it
function raster(art, px, logo = 'real') {
  const quiet = 4
  const n = (art.size + quiet * 2) * px
  const pixels = new Uint8ClampedArray(n * n * 4)
  const cells = new Set(art.cells.map(([x, y]) => `${x},${y}`))
  const box = logoBox(art.hole)
  const o = (1 - DOT) / 2
  for (let py = 0; py < n; py++) {
    for (let pxl = 0; pxl < n; pxl++) {
      const mx = (pxl + 0.5) / px - quiet
      const my = (py + 0.5) / px - quiet
      const cx = Math.floor(mx)
      const cy = Math.floor(my)
      let dark = cells.has(`${cx},${cy}`) && inRR(mx, my, cx + o, cy + o, DOT, DOT, DOT_RADIUS)
      for (const [ex, ey] of art.eyes) {
        if (inRR(mx, my, ex, ey, 7, 7, EYE.ring) && !inRR(mx, my, ex + 1, ey + 1, 5, 5, EYE.hole)) dark = true
        if (inRR(mx, my, ex + 2, ey + 2, 3, 3, EYE.dot)) dark = true
      }
      for (const [ax, ay] of art.aligns) {
        if (inRR(mx, my, ax, ay, 5, 5, ALIGN.ring) && !inRR(mx, my, ax + 1, ay + 1, 3, 3, ALIGN.hole)) dark = true
        if (inRR(mx, my, ax + 2, ay + 2, 1, 1, ALIGN.dot)) dark = true
      }
      if (box && logo !== 'none') {
        const lx = (mx - box.x) / box.scale
        const ly = (my - box.y) / box.scale
        if (inRR(lx, ly, 0, 0, 32, 32, 8)) dark = logo === 'dark' || !inPoly(lx, ly, HOUSE)
      }
      const v = dark ? 15 : 255
      const i = (py * n + pxl) * 4
      pixels[i] = v
      pixels[i + 1] = dark ? 100 : 255
      pixels[i + 2] = dark ? 90 : 255
      pixels[i + 3] = 255
    }
  }
  return { pixels, n }
}

const read = (art, px, logo) => {
  const { pixels, n } = raster(art, px, logo)
  return jsQR(pixels, n, n, { inversionAttempts: 'dontInvert' })?.data ?? null
}

test('the styled room QR code (rounded dots, logo in the middle) still scans, big and small', () => {
  // Hand-picked codes, plus a spread of others (these sizes and codes used to fail when the small square was dots)
  const spread = Array.from({ length: 24 }, (_, i) => String(10000000 + ((i * 2654435761) % 90000000)))
  const codes = ['48213907', '99999999', '10000001', '12345678', '70000000', '31415926', '54435761', '96614566', ...spread]
  const links = [...codes.map((c) => `https://rentaug.store/r/${c}`), 'http://localhost:5173/r/10000001']
  for (const link of links) {
    const art = qrArt(link)
    assert.ok(art.hole, `room for the logo in ${link}`)
    for (const px of [3, 4, 5, 6]) assert.equal(read(art, px, 'real'), link, `${link} at ${px} px a module`)
  }
  for (const link of links.slice(0, 8)) {
    for (const logo of ['dark', 'none']) assert.equal(read(qrArt(link), 6, logo), link, `${link} with the logo drawn ${logo}`)
  }
})

test('the logo only covers plain data, never the patterns a scanner needs', () => {
  const art = qrArt('https://rentaug.store/r/48213907')
  assert.equal(art.hole.size % 2, 1)
  assert.equal(art.hole.x, (art.size - art.hole.size) / 2)
  assert.ok(art.hole.size >= 5 && art.hole.size <= art.size * 0.3)
  assert.equal(qrArt('x', { logo: false }).hole, null)
})
