// Photos of documents, in the browser (the pure part is lib/docScan.js). Used for the pages of the tenancy agreement
// and for bank receipts.
//   openPhoto(file)              → photo: the picture loaded and upright { img, url, width, height, close() }
//   paperCorners(photo)          → the sheet of paper's four corners in the photo (pixels), or null when no sheet
//                                  stands out clearly
//   wholePhoto(w, h) / wholeEdit → the corners of the whole photo / an edit that keeps all of it
//   makePage(file, options)      → the page: the photo cut out along its corners and straightened, checked for
//                                  writing (a photo with no writing anywhere on it is refused: NotADocument)
// A page's edit is { turns (quarter turns clockwise, 0–3), tilt (degrees, −45 to 45), corners, whole }: corners are
// points of the photo (upright, in its own pixels), in the order of the page as it comes out (top-left, top-right,
// bottom-right, bottom-left); whole: the corners are the whole photo (as much of it as the tilt leaves).
import { findPaper, readWriting, quadSize, squareToQuad, mapSquare } from './docScan.js'
import { usablePhoto } from './agreementPdf.js'

export const NOT_A_DOCUMENT = 'No writing was found on this photo, so it was not added. Use a photo of the document itself.'

export class NotADocument extends Error {
  constructor(message = NOT_A_DOCUMENT) {
    super(message)
    this.name = 'NotADocument'
  }
}

const MAX_PIXELS = 16_000_000 // the largest picture every phone browser can draw (iPhones: about 16.7 million)
const DETECT_SIDE = 1024 // the photo's size when the paper is looked for
const CHECK_PAGE = 1600 // the page's size when its writing is read (an A4 page: letters about 11 pixels tall)
const CHECK_WHOLE = 2400 // a whole photo's (the page may be only part of it)
const THUMB_SIDE = 480

function loadImage(src) {
  return new Promise((resolve, reject) => {
    const img = new Image()
    img.onload = () => resolve(img)
    img.onerror = () => reject(new Error('This picture could not be read.'))
    img.src = src
  })
}
const toBlob = (canvas, type, quality) => new Promise((resolve) => canvas.toBlob(resolve, type, quality))
const free = (canvas) => {
  canvas.width = 0
  canvas.height = 0
}
const pause = () => new Promise((resolve) => setTimeout(resolve, 0))

// A canvas with the picture drawn on it at `scale`, on white (each is read once at most, so the browser may keep it
// on the graphics chip, where drawing is fast)
function drawn(source, w, h, scale, quality = 'medium') {
  const canvas = document.createElement('canvas')
  canvas.width = Math.max(1, Math.round(w * scale))
  canvas.height = Math.max(1, Math.round(h * scale))
  const ctx = canvas.getContext('2d')
  if (!ctx) throw new Error('This picture could not be read.')
  ctx.fillStyle = '#ffffff'
  ctx.fillRect(0, 0, canvas.width, canvas.height)
  ctx.imageSmoothingEnabled = true
  ctx.imageSmoothingQuality = quality
  ctx.drawImage(source, 0, 0, canvas.width, canvas.height)
  return canvas
}
const pixelsOf = (canvas) => canvas.getContext('2d').getImageData(0, 0, canvas.width, canvas.height)

export async function openPhoto(file) {
  const url = URL.createObjectURL(file)
  try {
    const img = await loadImage(url) // browsers draw a photo upright (the camera's EXIF turn applied)
    const width = img.naturalWidth
    const height = img.naturalHeight
    if (!width || !height) throw new Error('This picture could not be read.')
    return { file, img, url, width, height, close: () => URL.revokeObjectURL(url) }
  } catch (e) {
    URL.revokeObjectURL(url)
    throw e
  }
}

export const wholePhoto = (w, h) => [
  { x: 0, y: 0 },
  { x: w, y: 0 },
  { x: w, y: h },
  { x: 0, y: h },
]
export const wholeEdit = (w, h) => ({ turns: 0, tilt: 0, corners: wholePhoto(w, h), whole: true })

export function paperCorners(photo) {
  const s = Math.min(1, DETECT_SIDE / Math.max(photo.width, photo.height))
  const canvas = drawn(photo.img, photo.width, photo.height, s)
  const img = pixelsOf(canvas)
  free(canvas)
  const q = findPaper(img)
  if (!q) return null
  const kx = photo.width / img.width
  const ky = photo.height / img.height
  return q.map((p) => ({ x: p.x * kx, y: p.y * ky }))
}

// The corners are the photo itself, the right way up: nothing to cut or turn
const unchanged = (q, w, h) => wholePhoto(w, h).every((p, i) => Math.abs(q[i].x - p.x) < 0.5 && Math.abs(q[i].y - p.y) < 0.5)

// A rectangle in the photo (turned any way, but not slanted): the browser can draw it straight itself
function isRectangle(q) {
  const ex = { x: q[1].x - q[0].x, y: q[1].y - q[0].y }
  const ey = { x: q[3].x - q[0].x, y: q[3].y - q[0].y }
  const far = { x: q[0].x + ex.x + ey.x, y: q[0].y + ex.y + ey.y }
  const size = Math.hypot(ex.x, ex.y) + Math.hypot(ey.x, ey.y)
  const square = Math.abs(ex.x * ey.x + ex.y * ey.y) / (Math.hypot(ex.x, ex.y) * Math.hypot(ey.x, ey.y) || 1)
  return Math.hypot(far.x - q[2].x, far.y - q[2].y) < Math.max(0.5, size * 0.0005) && square < 0.001
}

// The page's size in pixels: as sharp as the photo (no bigger than a phone can draw)
function pageSize(q) {
  const size = quadSize(q)
  const k = Math.min(1, Math.sqrt(MAX_PIXELS / Math.max(1, size.w * size.h)))
  return { w: Math.max(1, Math.round(size.w * k)), h: Math.max(1, Math.round(size.h * k)) }
}

// The page cut out of the photo along the corners, straight, on a canvas; maxSide: a smaller copy, its longer side
// this many pixels at most
async function cutOut(photo, q, maxSide = 0) {
  const full = pageSize(q)
  const k = maxSide ? Math.min(1, maxSide / Math.max(full.w, full.h)) : 1
  const ow = Math.max(1, Math.round(full.w * k))
  const oh = Math.max(1, Math.round(full.h * k))
  const out = document.createElement('canvas')
  out.width = ow
  out.height = oh
  const ctx = out.getContext('2d')
  if (!ctx) throw new Error('This picture could not be read.')
  ctx.fillStyle = '#ffffff'
  ctx.fillRect(0, 0, ow, oh)
  if (isRectangle(q)) {
    // Photo point = q0 + u·ex + v·ey for page pixel (u, v): the browser draws the photo through the opposite map
    const ex = { x: (q[1].x - q[0].x) / ow, y: (q[1].y - q[0].y) / ow }
    const ey = { x: (q[3].x - q[0].x) / oh, y: (q[3].y - q[0].y) / oh }
    const det = ex.x * ey.y - ey.x * ex.y
    const a = ey.y / det
    const b = -ex.y / det
    const c = -ey.x / det
    const d = ex.x / det
    ctx.imageSmoothingEnabled = true
    ctx.imageSmoothingQuality = 'high'
    ctx.setTransform(a, b, c, d, -(a * q[0].x + c * q[0].y), -(b * q[0].x + d * q[0].y))
    ctx.drawImage(photo.img, 0, 0, photo.width, photo.height)
    ctx.setTransform(1, 0, 0, 1, 0, 0)
    return out
  }
  // Slanted (photographed at an angle): the page is split into small cells, and each half-cell drawn from its own
  // three points of the photo. Over so small a piece the slant is all but even, so the page comes out straight to
  // within a fraction of a pixel, drawn by the browser itself (no copy of the photo's pixels is needed).
  const H = squareToQuad(q)
  const n = Math.min(32, Math.max(8, Math.round(Math.max(ow, oh) / 100)))
  const at = []
  for (let j = 0; j <= n; j++)
    for (let i = 0; i <= n; i++) at.push({ out: { x: (i / n) * ow, y: (j / n) * oh }, src: mapSquare(H, i / n, j / n) })
  ctx.imageSmoothingEnabled = true
  ctx.imageSmoothingQuality = 'high'
  for (let j = 0; j < n; j++) {
    for (let i = 0; i < n; i++) {
      const a = at[j * (n + 1) + i]
      const b = at[j * (n + 1) + i + 1]
      const c = at[(j + 1) * (n + 1) + i + 1]
      const d = at[(j + 1) * (n + 1) + i]
      drawPiece(ctx, photo, a, b, c)
      drawPiece(ctx, photo, a, c, d)
    }
    if (j % 8 === 7) await pause()
  }
  return out
}

// One triangle of the page drawn from the photo: the photo placed so its three points land on the triangle's corners,
// then cut to the triangle (made a pixel bigger all round, so no hairline gap shows between the pieces)
function drawPiece(ctx, photo, p0, p1, p2) {
  const s0 = p0.src
  const s1 = p1.src
  const s2 = p2.src
  const sx1 = s1.x - s0.x
  const sy1 = s1.y - s0.y
  const sx2 = s2.x - s0.x
  const sy2 = s2.y - s0.y
  const det = sx1 * sy2 - sx2 * sy1
  if (Math.abs(det) < 1e-9) return
  const o0 = p0.out
  const ox1 = p1.out.x - o0.x
  const oy1 = p1.out.y - o0.y
  const ox2 = p2.out.x - o0.x
  const oy2 = p2.out.y - o0.y
  const a = (ox1 * sy2 - ox2 * sy1) / det
  const c = (ox2 * sx1 - ox1 * sx2) / det
  const b = (oy1 * sy2 - oy2 * sy1) / det
  const d = (oy2 * sx1 - oy1 * sx2) / det
  const cx = (o0.x + p1.out.x + p2.out.x) / 3
  const cy = (o0.y + p1.out.y + p2.out.y) / 3
  const grow = (p) => {
    const l = Math.hypot(p.x - cx, p.y - cy) || 1
    return { x: p.x + ((p.x - cx) / l) * 1.5, y: p.y + ((p.y - cy) / l) * 1.5 }
  }
  const g0 = grow(o0)
  const g1 = grow(p1.out)
  const g2 = grow(p2.out)
  ctx.save()
  ctx.beginPath()
  ctx.moveTo(g0.x, g0.y)
  ctx.lineTo(g1.x, g1.y)
  ctx.lineTo(g2.x, g2.y)
  ctx.closePath()
  ctx.clip()
  ctx.setTransform(a, b, c, d, o0.x - a * s0.x - c * s0.y, o0.y - b * s0.x - d * s0.y)
  ctx.drawImage(photo.img, 0, 0, photo.width, photo.height)
  ctx.restore()
}

const pageName = (file) => `${String(file.name || 'page').replace(/\.[^.]*$/, '') || 'page'}.jpg`

// Is there writing anywhere on the whole photo? (source: an image or canvas, w × h)
export function hasWriting(source, w, h) {
  const canvas = drawn(source, w, h, Math.min(1, CHECK_WHOLE / Math.max(w, h)))
  const result = readWriting(pixelsOf(canvas))
  free(canvas)
  return result
}

async function jpegUrl(canvas, maxSide, quality) {
  const small = canvas.width > maxSide || canvas.height > maxSide
  const c = small ? drawn(canvas, canvas.width, canvas.height, maxSide / Math.max(canvas.width, canvas.height), 'high') : canvas
  const blob = await toBlob(c, 'image/jpeg', quality)
  if (small) free(c)
  return blob ? URL.createObjectURL(blob) : ''
}

// One page from one photo: cut out as the edit says (as sharp as the photo), its writing checked first on a copy up
// to 1600 pixels (a whole photo: 2400).
//   file:  the photo (as picked or taken)
//   edit:  how to cut it (null: found by itself when auto is on, else the whole photo)
//   auto:  look for the sheet of paper and cut it out (not for screenshots: PNG pictures are left whole)
//   check: refuse it when there is no writing on it (NotADocument). Writing anywhere on the photo will do: when the
//          page as cut shows none, the whole photo is looked at too. A page found by itself with no writing on it
//          (the paper was not found right) gives way to the whole photo; corners placed by hand are kept as they are.
//   photo: the photo when it is already open (it is not closed here)
// → { original (the photo, as a file that can be uploaded), edit, file (the page: the photo itself, exactly as it is,
//     when nothing is cut or turned), url (blob URL of file), thumb (blob URL, small), width, height }
export async function makePage(file, { edit = null, auto = false, check = true, photo = null } = {}) {
  const original = photo ? photo.file : await usablePhoto(file)
  const opened = photo ?? (await openPhoto(original))
  try {
    const { width: w, height: h } = opened
    let found = false
    if (!edit) {
      const corners = auto && original.type !== 'image/png' ? paperCorners(opened) : null
      found = !!corners
      edit = corners ? { turns: 0, tilt: 0, corners, whole: false } : wholeEdit(w, h)
    }
    const whole = unchanged(edit.corners, w, h)
    const view = whole
      ? drawn(opened.img, w, h, Math.min(1, CHECK_WHOLE / Math.max(w, h)))
      : await cutOut(opened, edit.corners, CHECK_PAGE)
    let thumb = ''
    try {
      if (check && !readWriting(pixelsOf(view)).ok) {
        if (whole || !hasWriting(opened.img, w, h).ok) throw new NotADocument()
        if (found) return await makePage(original, { edit: wholeEdit(w, h), check: false, photo: opened })
      }
      thumb = await jpegUrl(view, THUMB_SIDE, 0.82)
    } finally {
      free(view)
    }
    try {
      const out = whole ? original : await pageFile(opened, edit.corners)
      const size = whole ? { w, h } : pageSize(edit.corners)
      return { original, edit, file: out, url: URL.createObjectURL(out), thumb, width: size.w, height: size.h }
    } catch (e) {
      URL.revokeObjectURL(thumb)
      throw e
    }
  } finally {
    if (!photo) opened.close()
  }
}

// The page itself, as sharp as the photo, as a JPEG file
async function pageFile(photo, corners) {
  const page = await cutOut(photo, corners)
  try {
    const blob = await toBlob(page, 'image/jpeg', 0.95)
    if (!blob) throw new Error('This picture could not be read.')
    return new File([blob], pageName(photo.file), { type: 'image/jpeg', lastModified: Date.now() })
  } finally {
    free(page)
  }
}
