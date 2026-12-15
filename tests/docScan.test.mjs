// Photos of documents (src/lib/docScan.js): the sheet of paper found in a photo, its corners placed on its edges, the
// page cut out straight, writing told apart from pictures without writing, and the editor's turned picture.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import {
  findPaper, readWriting, squareToQuad, mapSquare, warpRows, orderCorners, isConvexQuad, quadAngles, quadSize,
  convexHull, largestQuad, polygonArea, otsu, turnedSize, toTurned, fromTurned, keepOnPhoto, fitInside,
} from '../src/lib/docScan.js'

// ── Test pictures ──
function random(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) >>> 0
    let t = a
    t = Math.imul(t ^ (t >>> 15), t | 1)
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61)
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}
function picture(width, height, rgb) {
  const data = new Uint8ClampedArray(width * height * 4)
  for (let i = 0; i < width * height; i++) data.set([...rgb(i % width, Math.floor(i / width)), 255], i * 4)
  return { data, width, height }
}
const inside = (q, x, y) => {
  for (let i = 0; i < 4; i++) {
    const a = q[i]
    const b = q[(i + 1) % 4]
    if ((b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x) < 0) return false
  }
  return true
}
// A table (brown, a little grainy, lit unevenly) with a sheet of paper on it; lines of dark words on the paper, inside
// its margins
function paperOnTable(width, height, q, seed = 1) {
  const rnd = random(seed)
  const cx = q.reduce((s, p) => s + p.x, 0) / 4
  const cy = q.reduce((s, p) => s + p.y, 0) / 4
  const text = q.map((p) => ({ x: cx + (p.x - cx) * 0.8, y: cy + (p.y - cy) * 0.8 }))
  return picture(width, height, (x, y) => {
    const px = x + 0.5
    const py = y + 0.5
    if (inside(q, px, py)) {
      const word = inside(text, px, py) && py % 16 < 5 && Math.floor(px / 24) % 5 !== 4
      const v = word ? 40 : 236 - (x / width) * 18
      return [v, v, v - 4]
    }
    const n = (rnd() - 0.5) * 16
    return [120 + n + (y / height) * 20, 82 + n, 50 + n]
  })
}

// Letters (5 wide, 7 tall), drawn large: printed writing
const FONT = {
  a: ['.....', '.....', '.###.', '....#', '.####', '#...#', '.####'],
  b: ['#....', '#....', '####.', '#...#', '#...#', '#...#', '####.'],
  c: ['.....', '.....', '.###.', '#....', '#....', '#....', '.###.'],
  d: ['....#', '....#', '.####', '#...#', '#...#', '#...#', '.####'],
  e: ['.....', '.....', '.###.', '#...#', '#####', '#....', '.###.'],
  f: ['..##.', '.#...', '####.', '.#...', '.#...', '.#...', '.#...'],
  h: ['#....', '#....', '####.', '#...#', '#...#', '#...#', '#...#'],
  i: ['.....', '.....', '##...', '.#...', '.#...', '.#...', '###..'],
  l: ['##...', '.#...', '.#...', '.#...', '.#...', '.#...', '###..'],
  m: ['.....', '.....', '##.#.', '#.#.#', '#.#.#', '#.#.#', '#.#.#'],
  n: ['.....', '.....', '####.', '#...#', '#...#', '#...#', '#...#'],
  o: ['.....', '.....', '.###.', '#...#', '#...#', '#...#', '.###.'],
  p: ['.....', '.....', '####.', '#...#', '####.', '#....', '#....'],
  r: ['.....', '.....', '#.##.', '##..#', '#....', '#....', '#....'],
  s: ['.....', '.....', '.####', '#....', '.###.', '....#', '####.'],
  t: ['.#...', '.#...', '####.', '.#...', '.#...', '.#..#', '..##.'],
  u: ['.....', '.....', '#...#', '#...#', '#...#', '#..##', '.##.#'],
  v: ['.....', '.....', '#...#', '#...#', '#...#', '.#.#.', '..#..'],
  w: ['.....', '.....', '#...#', '#...#', '#.#.#', '#.#.#', '.#.#.'],
  y: ['.....', '.....', '#...#', '#...#', '.####', '....#', '.###.'],
  // Capitals and figures, all as tall as each other: a bank slip
  A: ['.###.', '#...#', '#...#', '#####', '#...#', '#...#', '#...#'],
  B: ['####.', '#...#', '#...#', '####.', '#...#', '#...#', '####.'],
  C: ['.###.', '#...#', '#....', '#....', '#....', '#...#', '.###.'],
  D: ['####.', '#...#', '#...#', '#...#', '#...#', '#...#', '####.'],
  E: ['#####', '#....', '#....', '####.', '#....', '#....', '#####'],
  F: ['#####', '#....', '#....', '####.', '#....', '#....', '#....'],
  G: ['.###.', '#...#', '#....', '#.###', '#...#', '#...#', '.###.'],
  H: ['#...#', '#...#', '#...#', '#####', '#...#', '#...#', '#...#'],
  I: ['.###.', '..#..', '..#..', '..#..', '..#..', '..#..', '.###.'],
  K: ['#...#', '#..#.', '#.#..', '##...', '#.#..', '#..#.', '#...#'],
  L: ['#....', '#....', '#....', '#....', '#....', '#....', '#####'],
  M: ['#...#', '##.##', '#.#.#', '#.#.#', '#...#', '#...#', '#...#'],
  N: ['#...#', '##..#', '#.#.#', '#..##', '#...#', '#...#', '#...#'],
  O: ['.###.', '#...#', '#...#', '#...#', '#...#', '#...#', '.###.'],
  P: ['####.', '#...#', '#...#', '####.', '#....', '#....', '#....'],
  R: ['####.', '#...#', '#...#', '####.', '#.#..', '#..#.', '#...#'],
  S: ['.####', '#....', '#....', '.###.', '....#', '....#', '####.'],
  T: ['#####', '..#..', '..#..', '..#..', '..#..', '..#..', '..#..'],
  U: ['#...#', '#...#', '#...#', '#...#', '#...#', '#...#', '.###.'],
  X: ['#...#', '.#.#.', '..#..', '..#..', '..#..', '.#.#.', '#...#'],
  Y: ['#...#', '#...#', '.#.#.', '..#..', '..#..', '..#..', '..#..'],
  0: ['.###.', '#...#', '#..##', '#.#.#', '##..#', '#...#', '.###.'],
  1: ['..#..', '.##..', '..#..', '..#..', '..#..', '..#..', '.###.'],
  2: ['.###.', '#...#', '....#', '...#.', '..#..', '.#...', '#####'],
  3: ['####.', '....#', '....#', '.###.', '....#', '....#', '####.'],
  4: ['...#.', '..##.', '.#.#.', '#..#.', '#####', '...#.', '...#.'],
  5: ['#####', '#....', '####.', '....#', '....#', '#...#', '.###.'],
  6: ['.###.', '#....', '#....', '####.', '#...#', '#...#', '.###.'],
  7: ['#####', '....#', '...#.', '..#..', '.#...', '.#...', '.#...'],
  8: ['.###.', '#...#', '#...#', '.###.', '#...#', '#...#', '.###.'],
  9: ['.###.', '#...#', '#...#', '.####', '....#', '....#', '.###.'],
}
const WIDTH = Object.fromEntries(Object.entries(FONT).map(([k, rows]) => [k, Math.max(...rows.map((r) => r.lastIndexOf('#') + 1))]))
const TEXT = [
  'the tenant shall pay the rent on time',
  'water and wardrobe bills are shared',
  'notice to leave the room is one month',
  'the landlord holds the deal each month',
  'rent is due on or before the tenth',
  'this tenancy runs month to month',
]
// A bank slip: capitals and figures, in letters all as wide as each other, a wide space between words
const SLIP = ['CASH DEPOSIT SLIP 0412', 'ACCOUNT 9030012345678', 'NAME MUKASA PROPERTIES', 'AMOUNT UGX 350000', 'REF FT26346 TELLER 0412', 'THANK YOU FOR BANKING']
// mono: every letter takes the same width, and a space two letters' width
function writing(width, height, { scale = 3, lines = TEXT, dark = false, ruled = false, seed = 2, mono = false } = {}) {
  const ink = new Uint8Array(width * height)
  let y = 6 * scale
  for (const line of lines) {
    // Ruled paper: a thin line right under the letters, across the whole page; and a margin line down it
    if (ruled)
      for (let x = 0; x < width; x++) for (let t = 0; t < 2; t++) ink[(y + 7 * scale + t) * width + x] = 1
    if (ruled) for (let yy = 0; yy < height; yy++) ink[yy * width + 4 * scale] = 1
    let x = 6 * scale
    for (const ch of line) {
      if (ch === ' ') {
        x += (mono ? 9 : 4) * scale
        continue
      }
      const rows = FONT[ch]
      for (let r = 0; r < 7; r++)
        for (let c = 0; c < 5; c++)
          if (rows[r][c] === '#')
            for (let dy = 0; dy < scale; dy++)
              for (let dx = 0; dx < scale; dx++) {
                const px = x + c * scale + dx
                const py = y + r * scale + dy
                if (px < width && py < height) ink[py * width + px] = 1
              }
      x += (mono ? 6 : WIDTH[ch] + 1) * scale
    }
    y += 12 * scale
  }
  const rnd = random(seed)
  return picture(width, height, (x, y) => {
    const n = (rnd() - 0.5) * 10
    let v = ink[y * width + x] ? 35 + n : 225 + n - (y / height) * 25
    if (dark) v = 255 - v
    return [v, v, v]
  })
}
const transpose = ({ data, width, height }) => {
  const out = new Uint8ClampedArray(data.length)
  for (let y = 0; y < height; y++)
    for (let x = 0; x < width; x++) out.set(data.subarray((y * width + x) * 4, (y * width + x) * 4 + 4), (x * height + y) * 4)
  return { data: out, width: height, height: width }
}
const near = (a, b, tol) => Math.hypot(a.x - b.x, a.y - b.y) <= tol

// ── The sheet of paper ──
const SHEET = [
  { x: 180, y: 120 },
  { x: 1020, y: 92 },
  { x: 1088, y: 806 },
  { x: 142, y: 832 },
]

test('the sheet is found on the table, corners on its edges (writing on it does not matter)', () => {
  const photo = paperOnTable(1200, 900, SHEET)
  const corners = findPaper(photo)
  assert.ok(corners, 'found')
  corners.forEach((p, i) => assert.ok(near(p, SHEET[i], 2.5), `corner ${i}: ${JSON.stringify(p)} vs ${JSON.stringify(SHEET[i])}`))
})

test('the sheet is found in a tall photo and a small one too', () => {
  const q = [
    { x: 60, y: 140 },
    { x: 540, y: 170 },
    { x: 560, y: 860 },
    { x: 40, y: 830 },
  ]
  const corners = findPaper(paperOnTable(600, 1000, q, 7))
  corners.forEach((p, i) => assert.ok(near(p, q[i], 2.5), `corner ${i}`))
  const small = q.map((p) => ({ x: p.x / 4, y: p.y / 4 }))
  const found = findPaper(paperOnTable(150, 250, small, 8))
  found.forEach((p, i) => assert.ok(near(p, small[i], 2), `small corner ${i}`))
})

test('no sheet: one colour, a sheet filling the photo, a sheet too small, light all over the place', () => {
  assert.equal(findPaper(picture(400, 300, () => [128, 128, 128])), null)
  const full = [
    { x: 3, y: 4 },
    { x: 797, y: 2 },
    { x: 798, y: 597 },
    { x: 2, y: 598 },
  ]
  assert.equal(findPaper(paperOnTable(800, 600, full)), null)
  const tiny = [
    { x: 380, y: 280 },
    { x: 440, y: 282 },
    { x: 438, y: 330 },
    { x: 381, y: 329 },
  ]
  assert.equal(findPaper(paperOnTable(800, 600, tiny)), null)
  const rnd = random(5)
  assert.equal(findPaper(picture(400, 300, () => (rnd() < 0.5 ? [240, 240, 240] : [30, 30, 30]))), null)
  assert.equal(findPaper({ data: new Uint8ClampedArray(0), width: 0, height: 0 }), null)
})

test('a light shape that is not four-cornered (a plate) is not a sheet', () => {
  const plate = picture(800, 600, (x, y) => (Math.hypot(x - 400, y - 300) < 220 ? [235, 235, 235] : [110, 75, 45]))
  assert.equal(findPaper(plate), null)
})

// ── Cutting the page out ──
test('the square maps onto the quad, corner to corner', () => {
  const H = squareToQuad(SHEET)
  const at = [mapSquare(H, 0, 0), mapSquare(H, 1, 0), mapSquare(H, 1, 1), mapSquare(H, 0, 1)]
  at.forEach((p, i) => assert.ok(near(p, SHEET[i], 1e-6), `corner ${i}`))
  const box = [
    { x: 10, y: 20 },
    { x: 110, y: 20 },
    { x: 110, y: 70 },
    { x: 10, y: 70 },
  ]
  const B = squareToQuad(box)
  assert.deepEqual(mapSquare(B, 0.5, 0.5), { x: 60, y: 45 })
})

test('a straight cut of an upright box is exactly those pixels', () => {
  const src = picture(160, 100, (x, y) => [x, y, (x * 7 + y * 3) % 256])
  const box = [
    { x: 10, y: 20 },
    { x: 110, y: 20 },
    { x: 110, y: 70 },
    { x: 10, y: 70 },
  ]
  const out = new Uint8ClampedArray(100 * 50 * 4)
  const H = squareToQuad(box)
  warpRows(src.data, 160, 100, H, out, 100, 50, 0, 25)
  warpRows(src.data, 160, 100, H, out, 100, 50, 25, 50) // in two parts, as the browser does it
  for (let y = 0; y < 50; y++)
    for (let x = 0; x < 100; x++) {
      const o = (y * 100 + x) * 4
      assert.deepEqual([...out.subarray(o, o + 4)], [x + 10, y + 20, ((x + 10) * 7 + (y + 20) * 3) % 256, 255])
    }
  // A band of rows on its own (rows 10–19 in a buffer of 10 rows) is the same as those rows of the whole
  const band = new Uint8ClampedArray(100 * 10 * 4)
  warpRows(src.data, 160, 100, H, band, 100, 50, 10, 20, 10)
  assert.deepEqual([...band], [...out.subarray(10 * 100 * 4, 20 * 100 * 4)])
})

test('a page photographed at a slant comes out straight', () => {
  // A white page with a black square in its middle, seen at a slant: cut out, the square is in the middle and square
  const H = squareToQuad(SHEET)
  const photo = picture(1200, 900, (x, y) => {
    if (!inside(SHEET, x + 0.5, y + 0.5)) return [90, 60, 40]
    // Where in the page is this pixel? (search the square: the inverse map, done roughly for the test)
    return [250, 250, 250]
  })
  // Paint the square through the map itself (page points 0.4–0.6 both ways)
  for (let t = 0.4; t <= 0.6; t += 0.0005)
    for (let s = 0.4; s <= 0.6; s += 0.0005) {
      const p = mapSquare(H, s, t)
      photo.data.set([0, 0, 0], (Math.floor(p.y) * 1200 + Math.floor(p.x)) * 4)
    }
  const ow = 400
  const oh = 400
  const out = new Uint8ClampedArray(ow * oh * 4)
  warpRows(photo.data, 1200, 900, H, out, ow, oh, 0, oh)
  const dark = (x, y) => out[(y * ow + x) * 4] < 128
  assert.ok(dark(200, 200) && dark(170, 170) && dark(229, 229) && dark(170, 229))
  assert.ok(!dark(150, 200) && !dark(250, 200) && !dark(200, 150) && !dark(200, 250))
})

// ── Shapes ──
test('corners in page order from any order; convex or not; angles; size', () => {
  const shuffled = [SHEET[2], SHEET[0], SHEET[3], SHEET[1]]
  assert.deepEqual(orderCorners(shuffled), SHEET)
  assert.ok(isConvexQuad(SHEET))
  assert.ok(!isConvexQuad([SHEET[0], SHEET[2], SHEET[1], SHEET[3]]), 'crossed sides')
  assert.ok(!isConvexQuad([{ x: 0, y: 0 }, { x: 100, y: 0 }, { x: 20, y: 20 }, { x: 0, y: 100 }]), 'dented')
  const square = [
    { x: 0, y: 0 },
    { x: 10, y: 0 },
    { x: 10, y: 10 },
    { x: 0, y: 10 },
  ]
  quadAngles(square).forEach((a) => assert.ok(Math.abs(a - 90) < 1e-9))
  assert.deepEqual(quadSize(square), { w: 10, h: 10 })
  assert.equal(Math.round(quadAngles(SHEET).reduce((a, b) => a + b, 0)), 360)
})

test('hull, its largest four corners, and the split into dark and light', () => {
  // A rectangle with its corners cut off a little: the largest quad is close to the rectangle
  const pts = [
    { x: 5, y: 0 }, { x: 95, y: 0 }, { x: 100, y: 5 }, { x: 100, y: 55 }, { x: 95, y: 60 }, { x: 5, y: 60 },
    { x: 0, y: 55 }, { x: 0, y: 5 }, { x: 50, y: 30 }, { x: 20, y: 40 },
  ]
  const hull = convexHull(pts)
  assert.equal(hull.length, 8)
  const q = largestQuad(hull)
  assert.ok(polygonArea(q) >= 0.9 * 100 * 60)
  const v = new Uint8Array(1000)
  for (let i = 0; i < 1000; i++) v[i] = i < 400 ? 40 : 210
  const s = otsu(v)
  assert.ok(s.t >= 40 && s.t < 210)
  assert.ok(s.eta > 0.99)
})

// ── Writing ──
test('printed writing is found; light writing on a dark screen too; and writing on its side', () => {
  const page = writing(720, 520)
  const r = readWriting(page)
  assert.equal(r.ok, true, JSON.stringify(r))
  assert.ok(r.lines >= 5)
  assert.equal(r.sideways, false)
  const night = readWriting(writing(720, 520, { dark: true }))
  assert.equal(night.ok, true, JSON.stringify(night))
  const side = readWriting(transpose(page))
  assert.equal(side.ok, true, JSON.stringify(side))
  assert.equal(side.sideways, true)
})

test('writing on ruled paper is found (the lines it sits on are not letters)', () => {
  const r = readWriting(writing(720, 560, { ruled: true }))
  assert.equal(r.ok, true, JSON.stringify(r))
  assert.ok(r.lines >= 5)
  // Ruled lines alone are not writing
  assert.equal(readWriting(writing(720, 560, { ruled: true, lines: TEXT.map(() => '') })).ok, false)
})

test('small writing and large writing are found', () => {
  assert.equal(readWriting(writing(620, 360, { scale: 2 })).ok, true)
  assert.equal(readWriting(writing(1400, 1100, { scale: 6 })).ok, true)
})

test('a bank slip in capitals and figures, all one size and width, is writing (in light on dark too)', () => {
  const slip = readWriting(writing(720, 520, { lines: SLIP, mono: true }))
  assert.equal(slip.ok, true, JSON.stringify(slip))
  assert.ok(slip.lines >= 5, JSON.stringify(slip))
  assert.equal(readWriting(writing(720, 520, { lines: SLIP, mono: true, dark: true })).ok, true)
})

test('a few words are enough: one line or two, the right way up or on its side', () => {
  const one = writing(720, 120, { lines: TEXT.slice(0, 1) })
  const r = readWriting(one)
  assert.equal(r.ok, true, JSON.stringify(r))
  assert.equal(r.lines, 1)
  assert.equal(readWriting(writing(720, 200, { lines: TEXT.slice(0, 2) })).ok, true)
  const side = readWriting(transpose(one))
  assert.equal(side.ok, true, JSON.stringify(side))
  assert.equal(side.sideways, true)
  // A slip with a single line of capitals and figures
  assert.equal(readWriting(writing(720, 120, { lines: SLIP.slice(0, 1), mono: true })).ok, true)
})

test('no writing: blank paper, grain, blotches, a row of windows, a fence, stripes', () => {
  const rnd = random(9)
  const pictures = {
    blank: picture(600, 400, (x, y) => [230 - y / 20, 230 - y / 20, 225]),
    grain: picture(600, 400, () => {
      const v = 60 + rnd() * 160
      return [v, v, v]
    }),
    blotches: (() => {
      const spots = Array.from({ length: 160 }, () => ({ x: rnd() * 600, y: rnd() * 400, r: 3 + rnd() * 14 }))
      return picture(600, 400, (x, y) => (spots.some((s) => Math.hypot(x - s.x, y - s.y) < s.r) ? [50, 50, 50] : [220, 220, 220]))
    })(),
    windows: picture(800, 500, (x, y) => {
      const cx = x % 60
      const cy = y % 90
      const pane = cx > 12 && cx < 48 && cy > 15 && cy < 70
      return pane ? [40, 50, 60] : [200, 190, 170]
    }),
    framedWindows: picture(800, 500, (x, y) => {
      const cx = x % 50
      const cy = y % 70
      const frame = cx >= 10 && cx < 40 && cy >= 10 && cy < 50 && (cx < 13 || cx >= 37 || cy < 13 || cy >= 47 || cx === 25)
      return frame ? [30, 30, 30] : [210, 210, 210]
    }),
    fence: picture(800, 500, (x) => (x % 24 < 5 ? [50, 40, 30] : [180, 200, 220])),
    stripes: picture(800, 500, (x, y) => (Math.floor(y / 9) % 2 ? [40, 40, 40] : [220, 220, 220])),
  }
  for (const [name, pic] of Object.entries(pictures)) assert.equal(readWriting(pic).ok, false, name + ' ' + JSON.stringify(readWriting(pic)))
  assert.equal(readWriting({ data: new Uint8ClampedArray(4 * 10 * 10), width: 10, height: 10 }).ok, false)
})

// ── The editor's turned picture ──
test('a turned point goes back where it was; a quarter turn swaps the sides', () => {
  assert.deepEqual(turnedSize(100, 50, 0), { w: 100, h: 50 })
  const q = turnedSize(100, 50, 90)
  assert.ok(Math.abs(q.w - 50) < 1e-9 && Math.abs(q.h - 100) < 1e-9)
  // Turned clockwise, the top-left corner goes to the top-right
  const tl = toTurned({ x: 0, y: 0 }, 100, 50, 90)
  assert.ok(near(tl, { x: 50, y: 0 }, 1e-9), JSON.stringify(tl))
  for (const deg of [0, 17, 90, 180, 233, -30, 270])
    for (const p of [{ x: 0, y: 0 }, { x: 33, y: 12 }, { x: 100, y: 50 }]) {
      assert.ok(near(fromTurned(toTurned(p, 100, 50, deg), 100, 50, deg), p, 1e-9), `${deg}°`)
    }
})

test('a point off the photo is brought back onto it', () => {
  const deg = 20
  const corner = toTurned({ x: 0, y: 0 }, 100, 50, deg)
  const off = { x: corner.x - 15, y: corner.y - 15 }
  const back = fromTurned(keepOnPhoto(off, 100, 50, deg), 100, 50, deg)
  assert.ok(back.x >= -1e-9 && back.y >= -1e-9 && back.x <= 100 + 1e-9 && back.y <= 50 + 1e-9)
})

test('the whole photo, turned and tilted: the largest upright box with only photo in it', () => {
  assert.deepEqual(fitInside(100, 50, 0, 0), [
    { x: 0, y: 0 },
    { x: 100, y: 0 },
    { x: 100, y: 50 },
    { x: 0, y: 50 },
  ])
  const quarter = fitInside(100, 50, 1, 0)
  quarter.forEach((p, i) => assert.ok(near(p, [{ x: 0, y: 0 }, { x: 50, y: 0 }, { x: 50, y: 100 }, { x: 0, y: 100 }][i], 1e-9)))
  for (const [turns, tilt] of [[0, 12], [1, -30], [2, 45], [3, 5]]) {
    const box = fitInside(100, 50, turns, tilt)
    const deg = turns * 90 + tilt
    const back = box.map((p) => fromTurned(p, 100, 50, deg))
    back.forEach((p) => assert.ok(p.x >= -1e-6 && p.y >= -1e-6 && p.x <= 100 + 1e-6 && p.y <= 50 + 1e-6, `${turns} ${tilt}`))
    // The photo's shape, and it touches the photo's edges (as big as it can be)
    const { w, h } = quadSize(box)
    assert.ok(Math.abs(w / h - (turns % 2 ? 0.5 : 2)) < 1e-6)
    const touches = back.filter((p) => Math.min(p.x, p.y, 100 - p.x, 50 - p.y) < 1e-6)
    assert.ok(touches.length >= 2)
  }
})
