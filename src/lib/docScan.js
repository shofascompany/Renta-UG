// Photos of documents (the pages of a tenancy agreement, a bank receipt). Pure: RGBA pixels in, numbers out, no Vue and
// no browser, so the tests run them (tests/docScan.test.mjs). The browser part is lib/docPhoto.js.
//   findPaper(img)          the four corners of the sheet of paper in a photo, or null when no sheet is clearly there
//   squareToQuad / warpRows the paper cut out along its edges and made straight (a perspective warp)
//   readWriting(img)        is there writing on it: a line of printed letters or handwritten words, at least
//   turned… / fitInside     the picture turned in the editor (quarter turns and a tilt of up to 45°)
// Points are { x, y } in pixels, measured from the picture's top-left edge. Corners always come in this order:
// top-left, top-right, bottom-right, bottom-left (as the page is seen).

const clampInt = (v, lo, hi) => (v < lo ? lo : v > hi ? hi : v)
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y)
const cross = (o, a, b) => (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)

// ── Brightness ──
export function lumaOf(data, n) {
  const out = new Uint8Array(n)
  for (let i = 0, p = 0; i < n; i++, p += 4) out[i] = (data[p] * 77 + data[p + 1] * 150 + data[p + 2] * 29) >> 8
  return out
}

// Box blur of radius r (each side), edges repeated
export function boxBlur(src, w, h, r) {
  if (r < 1) return Uint8Array.from(src)
  const k = 2 * r + 1
  const tmp = new Float32Array(w * h)
  const out = new Uint8Array(w * h)
  for (let y = 0; y < h; y++) {
    const o = y * w
    let s = 0
    for (let x = -r; x <= r; x++) s += src[o + clampInt(x, 0, w - 1)]
    for (let x = 0; x < w; x++) {
      tmp[o + x] = s / k
      s += src[o + clampInt(x + r + 1, 0, w - 1)] - src[o + clampInt(x - r, 0, w - 1)]
    }
  }
  for (let x = 0; x < w; x++) {
    let s = 0
    for (let y = -r; y <= r; y++) s += tmp[clampInt(y, 0, h - 1) * w + x]
    for (let y = 0; y < h; y++) {
      out[y * w + x] = Math.round(s / k)
      s += tmp[clampInt(y + r + 1, 0, h - 1) * w + x] - tmp[clampInt(y - r, 0, h - 1) * w + x]
    }
  }
  return out
}

// Otsu's threshold: the brightness that best splits the picture into dark and light.
// → { t (light: > t), eta (0–1: how clearly two groups are there), dark, light (their mean brightness) }
export function otsu(v) {
  const hist = new Float64Array(256)
  for (let i = 0; i < v.length; i++) hist[v[i]]++
  const total = v.length
  let sum = 0
  for (let i = 0; i < 256; i++) sum += i * hist[i]
  const mean = sum / total
  let variance = 0
  for (let i = 0; i < 256; i++) variance += (i - mean) ** 2 * hist[i]
  variance /= total
  let wB = 0
  let sumB = 0
  let best = -1
  let out = { t: 127, eta: 0, dark: mean, light: mean }
  for (let t = 0; t < 255; t++) {
    wB += hist[t]
    if (!wB) continue
    const wF = total - wB
    if (!wF) break
    sumB += t * hist[t]
    const mB = sumB / wB
    const mF = (sum - sumB) / wF
    const between = (wB / total) * (wF / total) * (mB - mF) ** 2
    if (between > best) {
      best = between
      out = { t, eta: variance > 0 ? between / variance : 0, dark: mB, light: mF }
    }
  }
  return out
}

// ── Shapes ──
// Convex hull (Andrew's monotone chain); the points go once around it
export function convexHull(points) {
  const p = [...points].sort((a, b) => a.x - b.x || a.y - b.y)
  if (p.length < 3) return p
  const lower = []
  for (const q of p) {
    while (lower.length >= 2 && cross(lower[lower.length - 2], lower[lower.length - 1], q) <= 0) lower.pop()
    lower.push(q)
  }
  const upper = []
  for (let i = p.length - 1; i >= 0; i--) {
    const q = p[i]
    while (upper.length >= 2 && cross(upper[upper.length - 2], upper[upper.length - 1], q) <= 0) upper.pop()
    upper.push(q)
  }
  upper.pop()
  lower.pop()
  return lower.concat(upper)
}

export function polygonArea(p) {
  let a = 0
  for (let i = 0; i < p.length; i++) {
    const j = (i + 1) % p.length
    a += p[i].x * p[j].y - p[j].x * p[i].y
  }
  return Math.abs(a) / 2
}

const triArea = (a, b, c) => Math.abs(cross(a, b, c)) / 2

// The hull with only its `most` most telling points: the point that matters least (the one closest to the line between
// the points either side of it, as they are now) is dropped, again and again. Corners matter most, so they stay.
function simplifyHull(hull, most) {
  const p = hull.slice()
  const off = (i) => {
    const a = p[(i - 1 + p.length) % p.length]
    const c = p[(i + 1) % p.length]
    const base = dist(a, c)
    return base === 0 ? 0 : (2 * triArea(a, p[i], c)) / base
  }
  while (p.length > most) {
    let least = 0
    let leastOff = Infinity
    for (let i = 0; i < p.length; i++) {
      const v = off(i)
      if (v < leastOff) [least, leastOff] = [i, v]
    }
    p.splice(least, 1)
  }
  return p
}

// The largest four-cornered shape whose corners are points of a convex polygon
export function largestQuad(poly) {
  const n = poly.length
  if (n < 4) return null
  let best = 0
  let quad = null
  for (let i = 0; i < n; i++) {
    for (let k = i + 2; k < n; k++) {
      if (i === 0 && k === n - 1) continue
      let a1 = 0
      let j1 = -1
      for (let j = i + 1; j < k; j++) {
        const a = triArea(poly[i], poly[j], poly[k])
        if (a > a1) [a1, j1] = [a, j]
      }
      let a2 = 0
      let l2 = -1
      for (let l = k + 1; l < n + i; l++) {
        const a = triArea(poly[k], poly[l % n], poly[i])
        if (a > a2) [a2, l2] = [a, l % n]
      }
      if (j1 < 0 || l2 < 0) continue
      if (a1 + a2 > best) {
        best = a1 + a2
        quad = [poly[i], poly[j1], poly[k], poly[l2]]
      }
    }
  }
  return quad
}

// Corners in page order: top-left, top-right, bottom-right, bottom-left (clockwise on screen, starting with the one
// nearest the picture's top-left)
export function orderCorners(pts) {
  const cx = pts.reduce((s, p) => s + p.x, 0) / pts.length
  const cy = pts.reduce((s, p) => s + p.y, 0) / pts.length
  const around = [...pts].sort((a, b) => Math.atan2(a.y - cy, a.x - cx) - Math.atan2(b.y - cy, b.x - cx)) // clockwise on screen (y down)
  let first = 0
  for (let i = 1; i < around.length; i++) if (around[i].x + around[i].y < around[first].x + around[first].y) first = i
  return around.slice(first).concat(around.slice(0, first)).map((p) => ({ x: p.x, y: p.y }))
}

// Convex, with no crossed sides
export function isConvexQuad(q) {
  if (!q || q.length !== 4) return false
  let sign = 0
  for (let i = 0; i < 4; i++) {
    const c = cross(q[i], q[(i + 1) % 4], q[(i + 2) % 4])
    if (Math.abs(c) < 1e-9) return false
    const s = Math.sign(c)
    if (sign && s !== sign) return false
    sign = s
  }
  return true
}

// The inside angles of a quad, in degrees
export function quadAngles(q) {
  return q.map((p, i) => {
    const a = q[(i + 3) % 4]
    const b = q[(i + 1) % 4]
    const v1 = { x: a.x - p.x, y: a.y - p.y }
    const v2 = { x: b.x - p.x, y: b.y - p.y }
    const c = (v1.x * v2.x + v1.y * v2.y) / (Math.hypot(v1.x, v1.y) * Math.hypot(v2.x, v2.y) || 1)
    return (Math.acos(Math.max(-1, Math.min(1, c))) * 180) / Math.PI
  })
}

// The page cut out of a quad: as wide as its longer top / bottom side, as tall as its longer left / right side
export function quadSize(q) {
  return {
    w: Math.max(dist(q[0], q[1]), dist(q[3], q[2])),
    h: Math.max(dist(q[0], q[3]), dist(q[1], q[2])),
  }
}

// ── Finding the sheet of paper ──
// The picture is made small (about 512 pixels) and the paper found as the largest light area (paper is light and
// colourless; tables, floors and hands are darker or coloured), at a few levels of lightness (a light wall or cloth
// beside the paper is set apart at a higher level, paper in shadow kept at a lower one). Each outline that is
// four-cornered is checked against the picture itself: each of its sides must lie along a real edge, light inside and
// darker outside, along most of its length, where the side is then placed exactly. The outline whose sides are best
// borne out wins. null: no sheet clearly there, or it already fills the picture.
const DETECT_SIDE = 512
const MIN_EDGE = 0.6 // the least share of each side that must lie along the paper's edge

export function findPaper({ data, width: w, height: h }) {
  if (!w || !h || w < 16 || h < 16) return null
  const n = w * h
  const gray = lumaOf(data, n)
  // Paper score: brightness less colour
  const score = new Uint8Array(n)
  for (let i = 0, p = 0; i < n; i++, p += 4) {
    const r = data[p]
    const g = data[p + 1]
    const b = data[p + 2]
    const max = r > g ? (r > b ? r : b) : g > b ? g : b
    const min = r < g ? (r < b ? r : b) : g < b ? g : b
    score[i] = clampInt(gray[i] - ((max - min) >> 1), 0, 255)
  }
  // Small copy (block averages)
  const f = Math.max(1, Math.ceil(Math.max(w, h) / DETECT_SIDE))
  const sw = Math.floor(w / f)
  const sh = Math.floor(h / f)
  if (sw < 16 || sh < 16) return null
  let small = new Uint8Array(sw * sh)
  for (let y = 0; y < sh; y++) {
    for (let x = 0; x < sw; x++) {
      let s = 0
      for (let dy = 0; dy < f; dy++) {
        const o = (y * f + dy) * w + x * f
        for (let dx = 0; dx < f; dx++) s += score[o + dx]
      }
      small[y * sw + x] = Math.round(s / (f * f))
    }
  }
  small = boxBlur(boxBlur(small, sw, sh, 1), sw, sh, 1) // washes out the writing on the paper
  const split = otsu(small)
  if (split.eta < 0.45 || split.light - split.dark < 28) return null // no clear light sheet on a darker surface

  const edges = boxBlur(gray, w, h, 1)
  const r = Math.max(1, Math.round(Math.min(sw, sh) * 0.008))
  const levels = new Set(
    [0, 0.35, 0.6].map((k) => Math.round(split.t + (split.light - split.t) * k)).concat(Math.round(split.t - (split.t - split.dark) * 0.3)),
  )
  let best = null
  for (const t of levels) {
    const found = paperAt(small, sw, sh, t, r, f, edges, w, h)
    // Better borne out by the picture's edges; about as well, but bigger (all of the page, not a light part of it)
    if (found && (!best || found.edge > best.edge + 0.05 || (found.edge > best.edge - 0.05 && found.area > best.area))) best = found
  }
  if (!best || best.edge < MIN_EDGE) return null
  const corners = best.corners
  // The sheet fills the whole picture (a scan, or the page photographed edge to edge): nothing to cut
  const frame = [{ x: 0, y: 0 }, { x: w, y: 0 }, { x: w, y: h }, { x: 0, y: h }]
  if (corners.every((p, i) => dist(p, frame[i]) < Math.max(w, h) * 0.025)) return null
  return corners.map((p) => ({ x: clampInt(p.x, 0, w), y: clampInt(p.y, 0, h) }))
}

// The paper as the light area at level t: its corners placed on the picture's edges, how well its sides are borne
// out by them (edge: the least share of a side), and its size. null: not a sheet of paper's shape.
function paperAt(small, sw, sh, t, r, f, edges, w, h) {
  let mask = new Uint8Array(sw * sh)
  for (let i = 0; i < mask.length; i++) mask[i] = small[i] > t ? 1 : 0
  mask = dilate(erode(mask, sw, sh, r), sw, sh, r) // cuts thin links to other light things (a white wall, a cup)
  fillHoles(mask, sw, sh) // the writing inside the paper counts as paper
  const blob = largestBlob(mask, sw, sh)
  if (!blob || blob.count < sw * sh * 0.08) return null
  const hull = convexHull(blob.edge)
  const hullArea = polygonArea(hull)
  const quad = largestQuad(simplifyHull(hull, 24))
  if (!quad) return null
  const area = polygonArea(quad)
  if (area < sw * sh * 0.12) return null // too small to be the page
  if (area < hullArea * 0.9) return null // not four-cornered: it is not (only) a sheet of paper
  if (blob.count < hullArea * 0.82) return null // a ragged shape
  const rough = orderCorners(quad).map((p) => ({ x: p.x * f, y: p.y * f }))
  if (!plausible(rough, w, h)) return null
  const fine = onEdges(rough, edges, w, h, f)
  return fine && { ...fine, area }
}

function plausible(q, w, h) {
  if (!isConvexQuad(q)) return false
  if (quadAngles(q).some((a) => a < 35 || a > 145)) return false
  const shortest = Math.min(dist(q[0], q[1]), dist(q[1], q[2]), dist(q[2], q[3]), dist(q[3], q[0]))
  return shortest >= Math.min(w, h) * 0.12
}

// Square min / max filters (radius r) on a 0/1 mask
function erode(m, w, h, r) {
  return morph(m, w, h, r, true)
}
function dilate(m, w, h, r) {
  return morph(m, w, h, r, false)
}
function morph(m, w, h, r, isErode) {
  const tmp = new Uint8Array(w * h)
  const out = new Uint8Array(w * h)
  const want = isErode ? 2 * r + 1 : 1
  for (let y = 0; y < h; y++) {
    const o = y * w
    let c = 0
    for (let x = -r; x <= r; x++) c += x >= 0 && x < w ? m[o + x] : isErode ? 1 : 0
    for (let x = 0; x < w; x++) {
      tmp[o + x] = isErode ? (c === want ? 1 : 0) : c >= want ? 1 : 0
      const add = x + r + 1
      const sub = x - r
      c += (add < w ? m[o + add] : isErode ? 1 : 0) - (sub >= 0 ? m[o + sub] : isErode ? 1 : 0)
    }
  }
  for (let x = 0; x < w; x++) {
    let c = 0
    for (let y = -r; y <= r; y++) c += y >= 0 && y < h ? tmp[y * w + x] : isErode ? 1 : 0
    for (let y = 0; y < h; y++) {
      out[y * w + x] = isErode ? (c === want ? 1 : 0) : c >= want ? 1 : 0
      const add = y + r + 1
      const sub = y - r
      c += (add < h ? tmp[add * w + x] : isErode ? 1 : 0) - (sub >= 0 ? tmp[sub * w + x] : isErode ? 1 : 0)
    }
  }
  return out
}

// Dark areas not reachable from the picture's border are holes in a light area: they become light
function fillHoles(m, w, h) {
  const seen = new Uint8Array(w * h)
  const stack = new Int32Array(w * h)
  let top = 0
  const push = (i) => {
    if (!m[i] && !seen[i]) {
      seen[i] = 1
      stack[top++] = i
    }
  }
  for (let x = 0; x < w; x++) {
    push(x)
    push((h - 1) * w + x)
  }
  for (let y = 0; y < h; y++) {
    push(y * w)
    push(y * w + w - 1)
  }
  while (top) {
    const i = stack[--top]
    const x = i % w
    if (x > 0) push(i - 1)
    if (x < w - 1) push(i + 1)
    if (i >= w) push(i - w)
    if (i < w * (h - 1)) push(i + w)
  }
  for (let i = 0; i < m.length; i++) if (!m[i] && !seen[i]) m[i] = 1
}

// The largest light area (4-connected): its pixel count and its outline points (each row's left and right edge)
function largestBlob(m, w, h) {
  const label = new Int32Array(w * h)
  const stack = new Int32Array(w * h)
  let best = { id: 0, count: 0 }
  let id = 0
  for (let s = 0; s < m.length; s++) {
    if (!m[s] || label[s]) continue
    id++
    let top = 0
    let count = 0
    label[s] = id
    stack[top++] = s
    while (top) {
      const i = stack[--top]
      count++
      const x = i % w
      if (x > 0 && m[i - 1] && !label[i - 1]) (label[i - 1] = id), (stack[top++] = i - 1)
      if (x < w - 1 && m[i + 1] && !label[i + 1]) (label[i + 1] = id), (stack[top++] = i + 1)
      if (i >= w && m[i - w] && !label[i - w]) (label[i - w] = id), (stack[top++] = i - w)
      if (i < w * (h - 1) && m[i + w] && !label[i + w]) (label[i + w] = id), (stack[top++] = i + w)
    }
    if (count > best.count) best = { id, count }
  }
  if (!best.id) return null
  const edge = []
  for (let y = 0; y < h; y++) {
    let lo = -1
    let hi = -1
    for (let x = 0; x < w; x++) {
      if (label[y * w + x] === best.id) {
        if (lo < 0) lo = x
        hi = x
      }
    }
    if (lo >= 0) edge.push({ x: lo, y }, { x: lo, y: y + 1 }, { x: hi + 1, y }, { x: hi + 1, y: y + 1 })
  }
  return { count: best.count, edge }
}

// Each side moved onto the paper's real edge (the strongest light-to-dark step across it), then the corners are where
// the sides meet. g: the picture's brightness, a little blurred. → { corners, edge (the least share of a side that
// lies along the edge) }, or null when a side has no edge to lie on.
function onEdges(q, g, w, h, f) {
  const reach = 3 * f + 3
  const lines = []
  let edge = 1
  for (let i = 0; i < 4; i++) {
    const a = q[i]
    const b = q[(i + 1) % 4]
    const len = dist(a, b)
    const dir = { x: (b.x - a.x) / len, y: (b.y - a.y) / len }
    // Inside the page is to the right of each side when the corners go clockwise on screen (y down)
    const side = fitSide(g, w, h, a, b, { x: -dir.y, y: dir.x }, reach)
    if (!side) return null
    edge = Math.min(edge, side.edge)
    lines.push(side)
  }
  const corners = []
  for (let i = 0; i < 4; i++) {
    const p = meet(lines[(i + 3) % 4], lines[i])
    if (!p || dist(p, q[i]) > reach * 2) return null
    corners.push(p)
  }
  return plausible(corners, w, h) ? { corners, edge } : null
}

function sampleGray(g, w, h, x, y) {
  const xi = clampInt(Math.round(x), 0, w - 1)
  const yi = clampInt(Math.round(y), 0, h - 1)
  return g[yi * w + xi]
}

// The edge along one side: at points along it, the strongest light-to-dark step (light inside) within `reach` of it;
// a straight line through them. → { p, d (the line), edge (the share of the points on the line) }, or null
function fitSide(g, w, h, a, b, inward, reach) {
  const pts = []
  const steps = 32
  const looked = steps - 5
  for (let s = 3; s <= steps - 3; s++) {
    const t = s / steps
    const px = a.x + (b.x - a.x) * t
    const py = a.y + (b.y - a.y) * t
    let bestV = 0
    let bestD = 0
    for (let d = -reach; d <= reach; d += 0.5) {
      const x = px + inward.x * d
      const y = py + inward.y * d
      const v = sampleGray(g, w, h, x + inward.x * 1.5, y + inward.y * 1.5) - sampleGray(g, w, h, x - inward.x * 1.5, y - inward.y * 1.5)
      if (v > bestV) [bestV, bestD] = [v, d]
    }
    if (bestV >= 14) pts.push({ x: px + inward.x * bestD, y: py + inward.y * bestD })
  }
  if (pts.length < 8) return null
  const offLine = (line) => pts.map((p) => Math.abs(cross(line.p, { x: line.p.x + line.d.x, y: line.p.y + line.d.y }, p)))
  let line = fitLine(pts)
  // Once more without the points far off the line (a finger, a shadow, writing near the edge)
  let off = offLine(line)
  const limit = Math.max(1, [...off].sort((x, y) => x - y)[Math.floor(off.length / 2)] * 2.5)
  const kept = pts.filter((_, i) => off[i] <= limit)
  if (kept.length >= 6) line = fitLine(kept)
  off = offLine(line)
  return { ...line, edge: off.filter((d) => d <= 2.5).length / looked } // a paper's edge is straight (bent a little at most)
}

// Straight line through points (least squares, any direction): { p (a point on it), d (unit direction) }
function fitLine(pts) {
  const n = pts.length
  const mx = pts.reduce((s, p) => s + p.x, 0) / n
  const my = pts.reduce((s, p) => s + p.y, 0) / n
  let sxx = 0
  let sxy = 0
  let syy = 0
  for (const p of pts) {
    sxx += (p.x - mx) ** 2
    sxy += (p.x - mx) * (p.y - my)
    syy += (p.y - my) ** 2
  }
  const angle = 0.5 * Math.atan2(2 * sxy, sxx - syy)
  return { p: { x: mx, y: my }, d: { x: Math.cos(angle), y: Math.sin(angle) } }
}

function meet(l1, l2) {
  const det = l1.d.x * l2.d.y - l1.d.y * l2.d.x
  if (Math.abs(det) < 1e-6) return null
  const t = ((l2.p.x - l1.p.x) * l2.d.y - (l2.p.y - l1.p.y) * l2.d.x) / det
  return { x: l1.p.x + l1.d.x * t, y: l1.p.y + l1.d.y * t }
}

// ── Cutting the page out straight (perspective warp) ──
// The map from the unit square (s, t from 0 to 1) to a quad: (0,0) → q[0], (1,0) → q[1], (1,1) → q[2], (0,1) → q[3]
// (Heckbert's square-to-quad). x = (a s + b t + c) / (g s + h t + 1), y = (d s + e t + f) / (g s + h t + 1)
export function squareToQuad(q) {
  const [p0, p1, p2, p3] = q
  const sx = p0.x - p1.x + p2.x - p3.x
  const sy = p0.y - p1.y + p2.y - p3.y
  if (Math.abs(sx) < 1e-9 && Math.abs(sy) < 1e-9) {
    return { a: p1.x - p0.x, b: p3.x - p0.x, c: p0.x, d: p1.y - p0.y, e: p3.y - p0.y, f: p0.y, g: 0, h: 0 }
  }
  const dx1 = p1.x - p2.x
  const dx2 = p3.x - p2.x
  const dy1 = p1.y - p2.y
  const dy2 = p3.y - p2.y
  const det = dx1 * dy2 - dx2 * dy1
  const g = (sx * dy2 - dx2 * sy) / det
  const h = (dx1 * sy - sx * dy1) / det
  return {
    a: p1.x - p0.x + g * p1.x,
    b: p3.x - p0.x + h * p3.x,
    c: p0.x,
    d: p1.y - p0.y + g * p1.y,
    e: p3.y - p0.y + h * p3.y,
    f: p0.y,
    g,
    h,
  }
}

export function mapSquare(H, s, t) {
  const z = H.g * s + H.h * t + 1
  return { x: (H.a * s + H.b * t + H.c) / z, y: (H.d * s + H.e * t + H.f) / z }
}

// Rows y0 … y1 − 1 of the straightened page (ow × oh), each pixel read from the photo (src: RGBA, sw × sh) between its
// four nearest pixels. H: squareToQuad(the page's corners in the photo). out: RGBA rows from row outY0 on (the whole
// page, or only a band of it).
export function warpRows(src, sw, sh, H, out, ow, oh, y0, y1, outY0 = 0) {
  const ds = 1 / ow
  for (let y = y0; y < y1; y++) {
    const t = (y + 0.5) / oh
    const s0 = 0.5 * ds
    let nx = H.a * s0 + H.b * t + H.c
    let ny = H.d * s0 + H.e * t + H.f
    let nz = H.g * s0 + H.h * t + 1
    const ax = H.a * ds
    const ay = H.d * ds
    const az = H.g * ds
    let o = (y - outY0) * ow * 4
    for (let x = 0; x < ow; x++) {
      let X = nx / nz - 0.5
      let Y = ny / nz - 0.5
      if (X < 0) X = 0
      else if (X > sw - 1) X = sw - 1
      if (Y < 0) Y = 0
      else if (Y > sh - 1) Y = sh - 1
      const x0 = X | 0
      const y0i = Y | 0
      const fx = X - x0
      const fy = Y - y0i
      const x1 = x0 < sw - 1 ? x0 + 1 : x0
      const y1i = y0i < sh - 1 ? y0i + 1 : y0i
      const i00 = (y0i * sw + x0) * 4
      const i10 = (y0i * sw + x1) * 4
      const i01 = (y1i * sw + x0) * 4
      const i11 = (y1i * sw + x1) * 4
      const w00 = (1 - fx) * (1 - fy)
      const w10 = fx * (1 - fy)
      const w01 = (1 - fx) * fy
      const w11 = fx * fy
      // Rounded here: the same result in a Uint8Array (which cuts off) and in canvas pixels (which round)
      out[o] = (src[i00] * w00 + src[i10] * w10 + src[i01] * w01 + src[i11] * w11 + 0.5) | 0
      out[o + 1] = (src[i00 + 1] * w00 + src[i10 + 1] * w10 + src[i01 + 1] * w01 + src[i11 + 1] * w11 + 0.5) | 0
      out[o + 2] = (src[i00 + 2] * w00 + src[i10 + 2] * w10 + src[i01 + 2] * w01 + src[i11 + 2] * w11 + 0.5) | 0
      out[o + 3] = 255
      o += 4
      nx += ax
      ny += ay
      nz += az
    }
  }
}

// ── Turning the picture (the editor): quarter turns and a tilt, together one angle in degrees, clockwise ──
// "Turned" points are in the turned picture, its box as big as needed to hold all of it.
export function turnedSize(w, h, deg) {
  const r = (deg * Math.PI) / 180
  const c = Math.abs(Math.cos(r))
  const s = Math.abs(Math.sin(r))
  return { w: w * c + h * s, h: w * s + h * c }
}
export function toTurned(p, w, h, deg) {
  const r = (deg * Math.PI) / 180
  const box = turnedSize(w, h, deg)
  const dx = p.x - w / 2
  const dy = p.y - h / 2
  return { x: dx * Math.cos(r) - dy * Math.sin(r) + box.w / 2, y: dx * Math.sin(r) + dy * Math.cos(r) + box.h / 2 }
}
export function fromTurned(p, w, h, deg) {
  const r = (deg * Math.PI) / 180
  const box = turnedSize(w, h, deg)
  const dx = p.x - box.w / 2
  const dy = p.y - box.h / 2
  return { x: dx * Math.cos(r) + dy * Math.sin(r) + w / 2, y: -dx * Math.sin(r) + dy * Math.cos(r) + h / 2 }
}
// A turned point kept on the photo (never on the empty corners a tilt leaves)
export function keepOnPhoto(p, w, h, deg) {
  const q = fromTurned(p, w, h, deg)
  return toTurned({ x: Math.min(w, Math.max(0, q.x)), y: Math.min(h, Math.max(0, q.y)) }, w, h, deg)
}
// The whole photo, turned: the largest upright rectangle of its shape that has only photo in it (a tilt cuts a little
// off each side, as a phone's own photo editor does). Corners in turned points.
export function fitInside(w, h, turns, tilt) {
  const wq = turns % 2 ? h : w
  const hq = turns % 2 ? w : h
  const r = (Math.abs(tilt) * Math.PI) / 180
  const c = Math.cos(r)
  const s = Math.sin(r)
  const k = Math.min(wq / (wq * c + hq * s), hq / (wq * s + hq * c))
  const box = turnedSize(w, h, turns * 90 + tilt)
  const cx = box.w / 2
  const cy = box.h / 2
  const hw = (wq * k) / 2
  const hh = (hq * k) / 2
  return [
    { x: cx - hw, y: cy - hh },
    { x: cx + hw, y: cy - hh },
    { x: cx + hw, y: cy + hh },
    { x: cx - hw, y: cy + hh },
  ]
}

// ── Is there writing? ──
// The page is made black-and-white with a threshold that follows the light across it, then the dark marks are
// grouped: letters (or handwritten words) of a similar size, side by side, with small gaps, make a line of writing
// (linesOf). One line anywhere is enough: a short note, a receipt and a page photographed badly all pass. Pictures
// without writing make no such lines: faces, rooms, walls, leaves, windows in a row and fences (all of one shape).
// Light writing on a dark screen (a phone screenshot in dark mode) is found too, and writing turned on its side
// (sideways: true). It cannot read the words, so a photo with words in it (a banner, a shop sign) passes as well.
// → { ok, lines, marks, sideways }
export function readWriting({ data, width: w, height: h }) {
  const n = w * h
  const none = { ok: false, lines: 0, marks: 0, sideways: false }
  if (w < 24 || h < 24) return none
  const L = lumaOf(data, n)
  // Dark writing on light paper, or light writing on a dark screen: the likelier first (mostly dark: a dark screen,
  // or a page on a dark table), then the other
  const hist = new Uint32Array(256)
  for (let i = 0; i < n; i++) hist[L[i]]++
  let seen = 0
  let median = 0
  for (; median < 256; median++) if ((seen += hist[median]) >= n / 2) break
  for (const light of median < 100 ? [true, false] : [false, true]) {
    if (light) for (let i = 0; i < n; i++) L[i] = 255 - L[i]
    const found = writingIn(L, w, h)
    if (found.ok) return found
    if (light) for (let i = 0; i < n; i++) L[i] = 255 - L[i]
  }
  return none
}

// Dark writing on light (L: brightness, w × h)
function writingIn(L, w, h) {
  const n = w * h
  // Ink: clearly darker than its surroundings (Bradley's adaptive threshold, from an integral image)
  const R = Math.max(7, Math.round(Math.max(w, h) / 80))
  const W1 = w + 1
  const sum = new Uint32Array(W1 * (h + 1))
  for (let y = 0; y < h; y++) {
    let row = 0
    for (let x = 0; x < w; x++) {
      row += L[y * w + x]
      sum[(y + 1) * W1 + x + 1] = sum[y * W1 + x + 1] + row
    }
  }
  const ink = new Uint8Array(n)
  for (let y = 0; y < h; y++) {
    const ya = Math.max(0, y - R)
    const yb = Math.min(h, y + R + 1)
    for (let x = 0; x < w; x++) {
      const xa = Math.max(0, x - R)
      const xb = Math.min(w, x + R + 1)
      const area = (yb - ya) * (xb - xa)
      const mean = (sum[yb * W1 + xb] - sum[ya * W1 + xb] - sum[yb * W1 + xa] + sum[ya * W1 + xa]) / area
      const v = L[y * w + x]
      if (v < mean * 0.88 && mean - v >= 14) ink[y * w + x] = 1
    }
  }
  unrule(ink, w, h, Math.max(40, Math.round(Math.max(w, h) / 16)), Math.max(2, Math.round(Math.max(w, h) / 700)))

  // Marks: the dark areas (8-connected) the size and shape of a letter or a handwritten word. Each is kept as it
  // is (writing across) and turned on its side (x and y swapped: writing photographed sideways).
  const minH = 5
  const maxH = Math.max(minH + 2, Math.round(Math.max(w, h) / 14))
  const seen8 = new Uint8Array(n)
  const stack = new Int32Array(n)
  const pix = new Int32Array(n) // the mark's pixels
  const across = []
  const down = []
  // The mark's shape: how much of each of 3 × 3 parts of its box is ink (turned: the parts taken down the columns)
  const shapeOf = (count, x0, y0, bw, bh, turned) => {
    const cells = new Float32Array(9)
    for (let k = 0; k < count; k++) {
      const i = pix[k]
      const x = i % w
      const y = (i - x) / w
      const cx = Math.min(2, (((x - x0) * 3) / bw) | 0)
      const cy = Math.min(2, (((y - y0) * 3) / bh) | 0)
      cells[turned ? cx * 3 + cy : cy * 3 + cx]++
    }
    const per = (bw * bh) / 9
    for (let k = 0; k < 9; k++) cells[k] /= per
    return cells
  }
  for (let s = 0; s < n; s++) {
    if (!ink[s] || seen8[s]) continue
    let top = 0
    let count = 0
    let x0 = w
    let x1 = -1
    let y0 = h
    let y1 = -1
    seen8[s] = 1
    stack[top++] = s
    while (top) {
      const i = stack[--top]
      pix[count++] = i
      const x = i % w
      const y = (i - x) / w
      if (x < x0) x0 = x
      if (x > x1) x1 = x
      if (y < y0) y0 = y
      if (y > y1) y1 = y
      for (let dy = -1; dy <= 1; dy++) {
        const yy = y + dy
        if (yy < 0 || yy >= h) continue
        for (let dx = -1; dx <= 1; dx++) {
          const xx = x + dx
          if (xx < 0 || xx >= w) continue
          const j = yy * w + xx
          if (ink[j] && !seen8[j]) {
            seen8[j] = 1
            stack[top++] = j
          }
        }
      }
    }
    if (x0 === 0 || y0 === 0 || x1 === w - 1 || y1 === h - 1) continue // cut off by the edge: not judged
    if (count < 6) continue
    const bw = x1 - x0 + 1
    const bh = y1 - y0 + 1
    const fill = count / (bw * bh)
    if (isLetter(bw, bh, fill, minH, maxH)) across.push({ x0, x1, y0, y1, w: bw, h: bh, shape: shapeOf(count, x0, y0, bw, bh, false) })
    if (isLetter(bh, bw, fill, minH, maxH)) down.push({ x0: y0, x1: y1, y0: x0, y1: x1, w: bh, h: bw, shape: shapeOf(count, x0, y0, bw, bh, true) })
  }

  // Writing is ink on clean paper: around a line, the paper is even and the ink clearly darker. (Grain, gravel,
  // leaves and cloth make marks too, but on a background as uneven as the marks themselves.) Right next to ink is the
  // ink's blurred edge, neither paper nor ink: it is left out.
  const onPaper = (x0, x1, y0, y1) => {
    const paper = new Uint32Array(256)
    const inked = new Uint32Array(256)
    let np = 0
    let ni = 0
    for (let y = y0; y <= y1; y++)
      for (let x = x0, i = y * w + x0; x <= x1; x++, i++) {
        if (ink[i]) {
          inked[L[i]]++
          ni++
        } else if (!(x > 0 && ink[i - 1]) && !(x < w - 1 && ink[i + 1]) && !(y > 0 && ink[i - w]) && !(y < h - 1 && ink[i + w])) {
          paper[L[i]]++
          np++
        }
      }
    if (!ni || !np) return false
    const pm = histMedian(paper, np)
    const contrast = pm - histMedian(inked, ni)
    if (contrast < 25) return false
    const dev = new Uint32Array(256)
    for (let v = 0; v < 256; v++) dev[Math.abs(v - pm)] += paper[v]
    return histMedian(dev, np) <= 0.15 * contrast
  }

  const flat = linesOf(across, onPaper)
  if (flat.lines) return { ok: true, ...flat, sideways: false }
  const side = linesOf(down, (x0, x1, y0, y1) => onPaper(y0, y1, x0, x1))
  return { ok: side.lines > 0, ...side, sideways: side.lines > 0 }
}

// Ruled lines, underlines and the borders of boxes: ink that runs on and on across the page (or down it), thin. Their
// thin parts are taken out, so writing that sits on a line still stands apart as letters. A run may step one pixel up
// or down at each pixel along (a line photographed a little askew). long: the shortest run taken out; thin: the
// thickest ink (in pixels) that counts as a line.
function unrule(ink, w, h, long, thin) {
  const n = w * h
  const drop = new Uint8Array(n)
  const fwd = new Uint16Array(n)
  const back = new Uint16Array(n)
  const cap = (v) => (v > 65535 ? 65535 : v)
  // Across: runs from left to right (column by column)
  for (let x = 0; x < w; x++)
    for (let y = 0, i = x; y < h; y++, i += w) {
      if (!ink[i]) continue
      let m = 0
      if (x > 0) {
        m = fwd[i - 1]
        if (y > 0 && fwd[i - 1 - w] > m) m = fwd[i - 1 - w]
        if (y < h - 1 && fwd[i - 1 + w] > m) m = fwd[i - 1 + w]
      }
      fwd[i] = cap(m + 1)
    }
  for (let x = w - 1; x >= 0; x--)
    for (let y = 0, i = x; y < h; y++, i += w) {
      if (!ink[i]) continue
      let m = 0
      if (x < w - 1) {
        m = back[i + 1]
        if (y > 0 && back[i + 1 - w] > m) m = back[i + 1 - w]
        if (y < h - 1 && back[i + 1 + w] > m) m = back[i + 1 + w]
      }
      back[i] = cap(m + 1)
    }
  for (let i = 0; i < n; i++) {
    if (!ink[i] || fwd[i] + back[i] - 1 < long) continue
    let t = 1 // the ink's thickness here, up and down
    for (let j = i - w; j >= 0 && ink[j] && t <= thin; j -= w) t++
    for (let j = i + w; j < n && ink[j] && t <= thin; j += w) t++
    if (t <= thin) drop[i] = 1
  }
  // Down: runs from top to bottom (row by row)
  fwd.fill(0)
  back.fill(0)
  for (let y = 0; y < h; y++)
    for (let x = 0, i = y * w; x < w; x++, i++) {
      if (!ink[i]) continue
      let m = 0
      if (y > 0) {
        m = fwd[i - w]
        if (x > 0 && fwd[i - w - 1] > m) m = fwd[i - w - 1]
        if (x < w - 1 && fwd[i - w + 1] > m) m = fwd[i - w + 1]
      }
      fwd[i] = cap(m + 1)
    }
  for (let y = h - 1; y >= 0; y--)
    for (let x = 0, i = y * w; x < w; x++, i++) {
      if (!ink[i]) continue
      let m = 0
      if (y < h - 1) {
        m = back[i + w]
        if (x > 0 && back[i + w - 1] > m) m = back[i + w - 1]
        if (x < w - 1 && back[i + w + 1] > m) m = back[i + w + 1]
      }
      back[i] = cap(m + 1)
    }
  for (let i = 0; i < n; i++) {
    if (!ink[i] || fwd[i] + back[i] - 1 < long) continue
    const x = i % w
    let t = 1 // the ink's thickness here, left and right
    for (let k = 1; x - k >= 0 && ink[i - k] && t <= thin; k++) t++
    for (let k = 1; x + k < w && ink[i + k] && t <= thin; k++) t++
    if (t <= thin) drop[i] = 1
  }
  for (let i = 0; i < n; i++) if (drop[i]) ink[i] = 0
}

// The median of values counted in a histogram (count: how many in all)
function histMedian(hist, count) {
  let seen = 0
  for (let v = 0; v < hist.length; v++) if ((seen += hist[v]) * 2 >= count) return v
  return hist.length - 1
}

// w and h: the mark's size along and across the writing
function isLetter(w, h, fill, minH, maxH) {
  if (h < minH || h > maxH) return false
  if (w > h * 18) return false // a long smudge or a ruled line
  if (fill < 0.06) return false // a thin frame or a tangle
  if (fill > 0.85 && w > h * 0.4) return false // a solid block (a window, a brick): letters have holes and gaps
  return true
}

const median = (v) => {
  const s = [...v].sort((a, b) => a - b)
  const m = s.length >> 1
  return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2
}
// How much the values differ, for their size (0: all the same)
const spread = (v) => {
  const mean = v.reduce((a, b) => a + b, 0) / v.length
  const vr = v.reduce((a, b) => a + (b - mean) * (b - mean), 0) / v.length
  return mean > 0 ? Math.sqrt(vr) / mean : 0
}
// How far the points stray from the straight line that fits them best (median distance, in y)
function offLine(xs, ys) {
  const k = xs.length
  let sx = 0
  let sy = 0
  for (let i = 0; i < k; i++) {
    sx += xs[i]
    sy += ys[i]
  }
  const mx = sx / k
  const my = sy / k
  let sxx = 0
  let sxy = 0
  for (let i = 0; i < k; i++) {
    sxx += (xs[i] - mx) * (xs[i] - mx)
    sxy += (xs[i] - mx) * (ys[i] - my)
  }
  const b = sxx > 0 ? sxy / sxx : 0
  return median(ys.map((y, i) => Math.abs(y - (my + b * (xs[i] - mx)))))
}

// How unlike one another the marks side by side are: the mean difference of their shapes (0: all the same). Letters
// next to each other differ; windows in a row, fence posts and carved patterns repeat.
function unlike(g, marks) {
  let d = 0
  for (let k = 1; k < g.length; k++) {
    const a = marks[g[k - 1]].shape
    const b = marks[g[k]].shape
    let s = 0
    for (let c = 0; c < 9; c++) s += Math.abs(a[c] - b[c])
    d += s / 9
  }
  return d / (g.length - 1)
}

const LINE_MARKS = 8 // the letters (or handwritten words) in a line of writing, at least

// Lines of writing among the marks: each mark is joined to the nearest mark on its right that is about as tall, level
// with it and a small gap away (a letter), or else to the next word along, a space away. Joined marks are a line of
// writing when there are enough of them (LINE_MARKS), the line runs on long enough, the gaps between letters are small,
// the marks are about as tall as each other but not all of one shape, their tops or bottoms lie on a straight line, and
// the paper around them is clean.
// onPaper(x0, x1, y0, y1): is the box ink on clean paper.
// → { lines, marks } (marks: how many are in the lines)
function linesOf(marks, onPaper) {
  const m = marks.length
  if (m < LINE_MARKS) return { lines: 0, marks: 0 }
  marks.sort((a, b) => a.x0 - b.x0)
  const up = new Int32Array(m)
  for (let i = 0; i < m; i++) up[i] = i
  const root = (i) => {
    while (up[i] !== i) {
      up[i] = up[up[i]]
      i = up[i]
    }
    return i
  }
  const gap = new Float64Array(m).fill(-1)
  for (let i = 0; i < m; i++) {
    const a = marks[i]
    const reach = a.x1 + 5.2 * a.h // the farthest a next mark can start (a word, up to twice as tall, a space away)
    let best = -1
    let bestGap = Infinity
    let bestOver = 0
    let word = -1 // the next word along, when no letter is near
    let wordGap = Infinity
    for (let j = i + 1, tries = 0; j < m && tries < 200; j++, tries++) {
      const b = marks[j]
      if (b.x0 > reach) break
      if (b.x1 <= a.x1) continue // inside a's width: not the next one along
      const lo = Math.min(a.h, b.h)
      const hi = Math.max(a.h, b.h)
      if (hi > lo * 3) continue
      const g = b.x0 - a.x1 - 1
      if (g < -0.25 * lo) continue
      const over = Math.min(a.y1, b.y1) - Math.max(a.y0, b.y0) + 1
      if (g > 1.2 * hi) {
        if (g <= 2.5 * hi && hi <= 2 * lo && over >= 0.6 * lo && g < wordGap) {
          word = j
          wordGap = g
        }
        continue
      }
      if (over < 0.5 * lo) continue
      if (g < bestGap || (g === bestGap && over > bestOver)) {
        best = j
        bestGap = g
        bestOver = over
      }
    }
    if (best >= 0) {
      gap[i] = Math.max(0, bestGap)
      up[root(i)] = root(best)
    } else if (word >= 0) up[root(i)] = root(word) // (a space is not a gap between letters: gap stays -1)
  }

  const groups = new Map()
  for (let i = 0; i < m; i++) {
    const r = root(i)
    const g = groups.get(r)
    if (g) g.push(i)
    else groups.set(r, [i])
  }
  let lines = 0
  let inLines = 0
  for (const g of groups.values()) {
    if (g.length < LINE_MARKS) continue
    const hs = g.map((i) => marks[i].h)
    const mh = median(hs)
    let x0 = Infinity
    let x1 = -Infinity
    let y0 = Infinity
    let y1 = -Infinity
    for (const i of g) {
      x0 = Math.min(x0, marks[i].x0)
      x1 = Math.max(x1, marks[i].x1)
      y0 = Math.min(y0, marks[i].y0)
      y1 = Math.max(y1, marks[i].y1)
    }
    if (x1 - x0 + 1 < 4 * mh) continue // too short to be a line of writing
    const gs = g.filter((i) => gap[i] >= 0).map((i) => gap[i])
    if (!gs.length || median(gs) > 0.6 * mh) continue // spaced out like windows or posts, not like letters
    if (spread(hs) > 0.3) continue // sizes all over the place: not one line of writing
    if (unlike(g, marks) < 0.18) continue // all of one shape: a fence, a row of windows, a carved pattern
    const xs = g.map((i) => (marks[i].x0 + marks[i].x1) / 2)
    const off = Math.min(
      offLine(
        xs,
        g.map((i) => marks[i].y0),
      ),
      offLine(
        xs,
        g.map((i) => marks[i].y1),
      ),
    )
    if (off > 0.15 * mh) continue // not level: scattered marks, not a line
    if (!onPaper(x0, x1, y0, y1)) continue
    lines++
    inLines += g.length
  }
  return { lines, marks: inLines }
}
