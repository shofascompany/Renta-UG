// PDFs shown inside the app (components/DocViewer.vue opens them, DocPages.vue draws their pages): pdf.js, loaded
// only when a PDF is opened (it is large).
// Phones (Android above all) can't show a PDF inside a page, and opening it in the browser leaves the app.
// The "legacy" build works on older phones too. The site's security rules (netlify.toml) allow no WebAssembly, so the
// plain-JavaScript decoders (for scanned pages) and the standard fonts are served from public/pdfjs/.
import workerUrl from 'pdfjs-dist/legacy/build/pdf.worker.min.mjs?url'

let loading = null
export function loadPdfjs() {
  loading ??= import('pdfjs-dist/legacy/build/pdf.mjs').then(
    (lib) => {
      lib.GlobalWorkerOptions.workerSrc = workerUrl
      return lib
    },
    (e) => {
      loading = null // no signal: try again next time
      throw e
    },
  )
  return loading
}

const base = import.meta.env.BASE_URL ?? '/'
export const PDF_OPTIONS = {
  useWasm: false,
  wasmUrl: `${base}pdfjs/wasm/`,
  standardFontDataUrl: `${base}pdfjs/standard_fonts/`,
  enableXfa: false,
}

// The reader (pdf.js's worker, about 1.3 MB), started and checked here before pdf.js uses it. Left to itself, pdf.js
// gives up on workers for good once one fails to load (a dropped connection), and every PDF after that fails until
// the app is restarted. This way a failed start fails that one opening only, and "Try again" starts a new reader.
const START_LIMIT = 90_000 // a slow phone connection
function startWorker() {
  return new Promise((resolve, reject) => {
    let w
    try {
      w = new Worker(workerUrl, { type: 'module' })
    } catch (e) {
      reject(e)
      return
    }
    const ac = new AbortController()
    let timer = null
    const end = (ok) => {
      clearTimeout(timer)
      ac.abort()
      if (ok) return resolve(w)
      w.terminate()
      reject(new Error('The PDF reader could not start.'))
    }
    timer = setTimeout(() => end(false), START_LIMIT)
    // Its first message says it is ready (and that it can be sent data)
    w.addEventListener('message', ({ data }) => data?.action === 'ready' && end(data.data instanceof Uint8Array), { signal: ac.signal })
    w.addEventListener('error', () => end(false), { signal: ac.signal })
  })
}

// Open a PDF with a reader of its own: { task (task.promise → the document), close() (frees it all) }
export async function openPdf(url) {
  const lib = await loadPdfjs()
  const port = await startWorker()
  const worker = new lib.PDFWorker({ port })
  const task = lib.getDocument({ url, worker, ...PDF_OPTIONS })
  let closed = false
  return {
    task,
    close() {
      if (closed) return
      closed = true
      task
        .destroy()
        .catch(() => {})
        .finally(() => {
          worker.destroy()
          port.terminate()
        })
    },
  }
}
