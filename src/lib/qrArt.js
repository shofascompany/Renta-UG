// A Renta-styled QR code: soft rounded dots, rounded corner "eyes" and the Renta logo in the middle.
// Strongest error correction (H: up to 30% may be covered), so the logo in the middle never stops it scanning; only
// plain data dots are left out under the logo, never the patterns a scanner needs. Everything is in module units and
// given as SVG path strings for the page (QrCode.vue), and as cells / eyes / hole for the printed stickers (stickers.js).
import { encode } from 'uqr'

const DATA = 0 // uqr QrCodeDataType.Data
const POSITION = 2 // uqr QrCodeDataType.Position (the three corner eyes)
const ALIGNMENT = 4 // uqr QrCodeDataType.Alignment (the small square(s) near the bottom right)

// Corner radii of the big eyes (7 × 7) and the small alignment squares (5 × 5): drawn whole, never as dots, because
// scanners look for their exact shape (as dots they stopped scanning at some sizes)
export const EYE = { ring: 2.2, hole: 1.5, dot: 1 }
export const ALIGN = { ring: 1.4, hole: 0.8, dot: 0.3 }

// A dot's size in its module, and how round it is. Smaller or rounder dots look softer but stop scanning when the
// code is small or far away (tests/qrArt.test.mjs checks this): keep them at least this big.
export const DOT = 0.92
export const DOT_RADIUS = 0.26
export const LOGO_SHARE = 0.22 // the logo's width, as a part of the code's width
export const QUIET = 3 // white border around the code, in modules (scanners need one)

export const COLORS = { from: '#0f766e', to: '#083b37', eye: '#0a3b38', eyeDot: '#0f766e' }

// The Renta app icon (same as LogoMark.vue / favicon.svg), on a 32 × 32 grid
export const LOGO = {
  tile: 'M8 0h16a8 8 0 0 1 8 8v16a8 8 0 0 1 -8 8h-16a8 8 0 0 1 -8 -8v-16a8 8 0 0 1 8 -8z',
  house: 'M16 4.2L29.2 16h-3.6v11.4h-19.2v-11.4h-3.6z',
  chimney: 'M20.6 6.6h3.4v6.2h-3.4z',
  door: 'M12.6 28.2v-7a3.4 3.4 0 0 1 6.8 0v7z',
  from: '#14b8a6',
  to: '#0f766e',
}

const f = (v) => Math.round(v * 1000) / 1000

// A rounded rectangle as a path (clockwise)
function rr(x, y, w, h, r) {
  const sw = f(w - 2 * r)
  const sh = f(h - 2 * r)
  const a = `${f(r)} ${f(r)} 0 0 1`
  return `M${f(x + r)} ${f(y)}h${sw}a${a} ${f(r)} ${f(r)}v${sh}a${a} ${f(-r)} ${f(r)}h${f(-sw)}a${a} ${f(-r)} ${f(-r)}v${f(-sh)}a${a} ${f(r)} ${f(-r)}z`
}

// The square in the middle left for the logo (an odd number of modules, so it sits exactly in the centre), or null
// when it would cover a pattern the scanner needs (only happens with very long text)
function logoHole(size, types) {
  let n = Math.round(size * LOGO_SHARE)
  if (n % 2 === 0) n++
  const lo = (size - n) / 2
  for (let y = lo; y < lo + n; y++) for (let x = lo; x < lo + n; x++) if (types[y][x] !== DATA) return null
  return { x: lo, y: lo, size: n }
}

// paths: false skips the SVG path strings (the printed stickers only need cells / eyes / hole)
export function qrArt(text, { logo = true, paths = true } = {}) {
  const { size, data, types } = encode(String(text), { ecc: 'H', border: 0 })
  const hole = logo ? logoHole(size, types) : null
  const inHole = (x, y) => hole && x >= hole.x && x < hole.x + hole.size && y >= hole.y && y < hole.y + hole.size

  const cells = [] // the dark data modules that are drawn as dots
  const o = (1 - DOT) / 2
  let dots = ''
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const t = types[y][x]
      if (!data[y][x] || t === POSITION || t === ALIGNMENT || inHole(x, y)) continue
      cells.push([x, y])
      if (paths) dots += rr(x + o, y + o, DOT, DOT, DOT_RADIUS)
    }
  }

  // The three eyes and the alignment squares: a rounded ring (fill-rule evenodd) with a rounded square inside
  const eyes = [[0, 0], [size - 7, 0], [0, size - 7]]
  const aligns = []
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      if (types[y][x] === ALIGNMENT && types[y][x - 1] !== ALIGNMENT && types[y - 1]?.[x] !== ALIGNMENT) aligns.push([x, y])
    }
  }
  let eyeRing = ''
  let eyeDot = ''
  for (const [x, y] of eyes) {
    eyeRing += rr(x, y, 7, 7, EYE.ring) + rr(x + 1, y + 1, 5, 5, EYE.hole)
    eyeDot += rr(x + 2, y + 2, 3, 3, EYE.dot)
  }
  for (const [x, y] of aligns) {
    eyeRing += rr(x, y, 5, 5, ALIGN.ring) + rr(x + 1, y + 1, 3, 3, ALIGN.hole)
    eyeDot += rr(x + 2, y + 2, 1, 1, ALIGN.dot)
  }

  return { size, cells, eyes, aligns, hole, dots, eyeRing, eyeDot }
}

// Where the logo goes inside the hole (half a module of white around it), as an SVG transform
export const logoBox = (hole) => (hole ? { x: hole.x + 0.5, y: hole.y + 0.5, scale: (hole.size - 1) / 32 } : null)
