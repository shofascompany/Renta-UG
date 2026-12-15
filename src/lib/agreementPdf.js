// Photos of the signed agreement, in the browser (the pure part is lib/agreement.js):
//   readPhoto(file)          → { width, height, thumb } a small preview (blob URL) and the photo's size, upright.
//                              The photo itself is never changed.
//   usablePhoto(file)        → the file as it is when it is a JPG, PNG or WebP photo. Any other picture the browser
//                              can show (an iPhone HEIC on Safari…) becomes a JPEG, the only way it can be uploaded.
//   photosToPdf(files, opts) → one PDF (a Blob), a page per photo, each page the shape of its photo. A JPEG goes in
//                              exactly as it is; one the camera saved turned (EXIF) is drawn upright first, since PDF
//                              readers ignore that setting; PNG and WebP are drawn without loss of detail.
//                              smaller: every page drawn again as a JPEG, SMALLER_SIDE pixels at most (a PDF that would
//                              be too big to upload otherwise; the writing stays sharp)
import { PHOTO_TYPES, jpegForPdf, pagesToPdf } from './agreement.js'

const MAX_PIXELS = 16_000_000 // the largest picture every phone browser can draw (iPhones: about 16.7 million)
const SMALLER_SIDE = 2800 // an A4 page at about 340 dots an inch

function loadImage(src) {
  return new Promise((resolve, reject) => {
    const img = new Image()
    img.onload = () => resolve(img)
    img.onerror = () => reject(new Error('This picture could not be read.'))
    img.src = src
  })
}

// The photo drawn upright on a canvas (browsers turn it the right way up when drawing it), made smaller only when
// it is bigger than a phone can draw, or than maxSide (pixels, its longer side) when that is given
async function drawn(file, background = '#ffffff', maxSide = 0) {
  const url = URL.createObjectURL(file)
  try {
    const img = await loadImage(url)
    const w = img.naturalWidth
    const h = img.naturalHeight
    if (!w || !h) throw new Error('This picture could not be read.')
    const s = Math.min(1, Math.sqrt(MAX_PIXELS / (w * h)), maxSide ? maxSide / Math.max(w, h) : 1)
    const canvas = document.createElement('canvas')
    canvas.width = Math.max(1, Math.round(w * s))
    canvas.height = Math.max(1, Math.round(h * s))
    const ctx = canvas.getContext('2d')
    if (!ctx) throw new Error('This picture could not be read.')
    if (background) {
      ctx.fillStyle = background
      ctx.fillRect(0, 0, canvas.width, canvas.height)
    }
    ctx.imageSmoothingQuality = 'high'
    ctx.drawImage(img, 0, 0, canvas.width, canvas.height)
    return canvas
  } finally {
    URL.revokeObjectURL(url)
  }
}
const toBlob = (canvas, type, quality) => new Promise((resolve) => canvas.toBlob(resolve, type, quality))
const free = (canvas) => {
  canvas.width = 0
  canvas.height = 0
}

export async function readPhoto(file) {
  const url = URL.createObjectURL(file)
  try {
    const img = await loadImage(url)
    const width = img.naturalWidth
    const height = img.naturalHeight
    if (!width || !height) throw new Error('This picture could not be read.')
    const s = Math.min(1, 480 / Math.max(width, height))
    const canvas = document.createElement('canvas')
    canvas.width = Math.max(1, Math.round(width * s))
    canvas.height = Math.max(1, Math.round(height * s))
    const ctx = canvas.getContext('2d')
    ctx.fillStyle = '#ffffff'
    ctx.fillRect(0, 0, canvas.width, canvas.height)
    ctx.drawImage(img, 0, 0, canvas.width, canvas.height)
    const blob = await toBlob(canvas, 'image/jpeg', 0.82)
    free(canvas)
    return { width, height, thumb: blob ? URL.createObjectURL(blob) : '' }
  } finally {
    URL.revokeObjectURL(url)
  }
}

export async function usablePhoto(file) {
  if (PHOTO_TYPES.includes(file.type)) return file
  const canvas = await drawn(file)
  const blob = await toBlob(canvas, 'image/jpeg', 0.95)
  free(canvas)
  if (!blob) throw new Error('This picture could not be read.')
  const base = String(file.name || 'photo').replace(/\.[^.]*$/, '') || 'photo'
  return new File([blob], `${base}.jpg`, { type: 'image/jpeg', lastModified: file.lastModified || Date.now() })
}

// One photo, ready for its PDF page (smaller: drawn again as a smaller JPEG)
async function pdfPage(file, smaller = false) {
  if (file.type === 'image/jpeg' && !smaller) {
    const data = new Uint8Array(await file.arrayBuffer())
    const size = jpegForPdf(data)
    if (size) return { data, format: 'JPEG', w: size.w, h: size.h } // exactly as it is
  }
  // Turned by the camera (or another JPEG that can't go in as it is), PNG or WebP: drawn upright. PNG keeps every
  // detail (lossless); the rest as a high-quality JPEG.
  const png = file.type === 'image/png' && !smaller
  const canvas = await drawn(file, png ? null : '#ffffff', smaller ? SMALLER_SIDE : 0)
  const blob = await toBlob(canvas, png ? 'image/png' : 'image/jpeg', png ? undefined : smaller ? 0.88 : 0.95)
  const w = canvas.width
  const h = canvas.height
  free(canvas)
  if (!blob) throw new Error('A page could not be put in the PDF.')
  return { data: new Uint8Array(await blob.arrayBuffer()), format: png ? 'PNG' : 'JPEG', w, h }
}

export async function photosToPdf(files, { title, onPage, smaller = false } = {}) {
  const { jsPDF } = await import('jspdf') // large: loaded only when a PDF is made
  const pages = []
  for (const [i, file] of files.entries()) {
    onPage?.(i, files.length)
    pages.push(await pdfPage(file, smaller))
  }
  const blob = pagesToPdf(jsPDF, pages, { title })
  return blob.type === 'application/pdf' ? blob : new Blob([blob], { type: 'application/pdf' })
}
