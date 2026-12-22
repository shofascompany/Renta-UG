// The pages of a PDF as pictures, in the browser (pdf.js, lib/pdfjs.js):
//   pdfThumb(url, side)        → { url (blob URL of a small JPEG of page 1), pages (how many pages) }
//   pdfPageImages(url, opts)   → each page drawn as a JPEG file, one after the other (an agreement already in use,
//                                to start a new one from: components/AgreementUpload.vue). opts:
//                                  maxPages  how many pages at most (the first ones)
//                                  maxSide   the longer side of each picture, in pixels (an A4 page: 2400 ≈ 290 dpi)
//                                  onCount(n, all)  how many pages will come (n) of how many there are (all)
//                                  onPage(file, i, n)  each page as it is ready (awaited: kept in order)
//                                  stopped()  true: stop (the page closed meanwhile)
// Every page is drawn on white, as big as phones can draw.
import { openPdf } from './pdfjs.js'

const MAX_PIXELS = 16_000_000 // the largest picture every phone browser can draw (iPhones: about 16.7 million)
const toBlob = (canvas, type, quality) => new Promise((resolve) => canvas.toBlob(resolve, type, quality))
const free = (canvas) => {
  canvas.width = 0
  canvas.height = 0
}

// One page on a canvas, its longer side `side` pixels (smaller only when a phone could not draw it)
async function drawPage(doc, n, side) {
  const page = await doc.getPage(n)
  try {
    const base = page.getViewport({ scale: 1 })
    const scale = Math.min(side / Math.max(base.width, base.height), Math.sqrt(MAX_PIXELS / (base.width * base.height)))
    const vp = page.getViewport({ scale })
    const canvas = document.createElement('canvas')
    canvas.width = Math.max(1, Math.floor(vp.width))
    canvas.height = Math.max(1, Math.floor(vp.height))
    await page.render({ canvas, viewport: vp, background: '#ffffff' }).promise
    return canvas
  } finally {
    page.cleanup()
  }
}

export async function pdfThumb(url, side = 360) {
  const pdf = await openPdf(url)
  try {
    const doc = await pdf.task.promise
    const canvas = await drawPage(doc, 1, side)
    const blob = await toBlob(canvas, 'image/jpeg', 0.82)
    free(canvas)
    return { url: blob ? URL.createObjectURL(blob) : '', pages: doc.numPages }
  } finally {
    pdf.close()
  }
}

export async function pdfPageImages(url, { maxPages = Infinity, maxSide = 2400, onCount, onPage, stopped } = {}) {
  const pdf = await openPdf(url)
  try {
    const doc = await pdf.task.promise
    const n = Math.min(doc.numPages, maxPages)
    onCount?.(n, doc.numPages)
    for (let i = 1; i <= n; i++) {
      if (stopped?.()) return
      const canvas = await drawPage(doc, i, maxSide)
      const blob = await toBlob(canvas, 'image/jpeg', 0.92)
      free(canvas)
      if (!blob) throw new Error('A page could not be read.')
      if (stopped?.()) return
      await onPage?.(new File([blob], `page-${String(i).padStart(2, '0')}.jpg`, { type: 'image/jpeg', lastModified: Date.now() }), i - 1, n)
    }
  } finally {
    pdf.close()
  }
}
