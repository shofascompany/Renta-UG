// The signed tenancy agreement of a tenant (database/65, 77, 80). Pure: no Vue, no browser (tests/agreement.test.mjs).
//
// One agreement is one PDF: the landlord takes or chooses photos of its pages (up to MAX_PAGES), and the app puts
// them together in one PDF and uploads that (components/AgreementUpload.vue). Agreements uploaded before were up to
// 10 photos (each its own file, one per page) or one PDF; they are shown as they are. The files of one upload share
// one "batch" in their storage path:
//   <landlord id>/<tenant id>/<batch>-p<page>-<name>     e.g. …/1765612345678-p02-tenancy-agreement….jpg
// Older uploads (one photo or PDF at a time) have no page: …/<time>-<name>.
// Uploading again ("Change tenancy agreement") saves the new files first, then deletes the old ones.

export const MAX_PAGES = 10 // photos of pages, put together in the PDF
export const MAX_FILE_MB = 50 // per file (the "agreements" bucket allows 50 MB, database/80)
export const PHOTO_TYPES = ['image/jpeg', 'image/png', 'image/webp']
export const FILE_TYPES = [...PHOTO_TYPES, 'application/pdf'] // what an agreement's files can be (older uploads: photos)

const nameOf = (path) => String(path ?? '').split('/').pop()

// Batch and page of a file, from its storage path (page 0: an older upload without pages)
export function filePart(path) {
  const m = /^(\d+)-(?:p(\d{1,2})-)?/.exec(nameOf(path))
  return { batch: m ? Number(m[1]) : 0, page: m?.[2] ? Number(m[2]) : 0 }
}

export const isPdfFile = (a) => /\.pdf$/i.test(a?.filePath || a?.fileName || '')
export const isPhotoFile = (a) => /\.(jpe?g|png|webp)$/i.test(a?.filePath || a?.fileName || '')

// The agreement a tenant has now, from their agreement rows ({ id, filePath, fileName, createdAt }):
//   files       its files in page order
//   kind        'photos' | 'pdf' | 'mixed' (older uploads) | null (none)
//   uploadedAt  when it was uploaded (the newest file)
//   leftover    older files that are not part of it (an earlier agreement whose delete did not finish)
// The newest upload with pages is the agreement. Without one (only older uploads), every file is, oldest first.
export function currentAgreement(rows) {
  const list = (rows ?? []).map((a) => ({ a, ...filePart(a.filePath) }))
  const paged = list.filter((x) => x.page > 0)
  let pick
  if (paged.length) {
    const newest = Math.max(...paged.map((x) => x.batch))
    pick = paged.filter((x) => x.batch === newest).sort((x, y) => x.page - y.page)
  } else {
    pick = list.sort((x, y) => String(x.a.createdAt ?? '').localeCompare(String(y.a.createdAt ?? '')) || x.batch - y.batch)
  }
  const files = pick.map((x) => x.a)
  const ids = new Set(files.map((a) => a.id))
  const pdfs = files.filter(isPdfFile).length
  const kind = !files.length ? null : pdfs === files.length ? 'pdf' : pdfs === 0 ? 'photos' : 'mixed'
  const uploadedAt = files.reduce((t, a) => (String(a.createdAt ?? '') > t ? String(a.createdAt) : t), '') || null
  return { files, kind, uploadedAt, leftover: (rows ?? []).filter((a) => !ids.has(a.id)) }
}

// The agreements in use now, to start a new one from (components/AgreementLibrary.vue): every house's and rental's
// (database/81) and every current tenant's own (a tenant who moved out: no longer in use). Newest first.
//   exclude: { tenantId, propertyId, rentalId }: the one being changed (it is not listed)
//   properties / rentals / tenants: [{ id, name, rentalId? }] / [{ id, name }] / [{ id, name, propertyId }]
// → [{ key, kind: 'house' | 'rental' | 'tenant', name, where, ag (currentAgreement) }]
export function agreementsInUse({ tenantAgreements = [], placeAgreements = [], tenants = [], properties = [], rentals = [], exclude = {} } = {}) {
  const byId = (list) => new Map(list.map((x) => [x.id, x]))
  const homes = byId(properties)
  const biz = byId(rentals)
  const people = byId(tenants)
  const group = (rows, keyOf) => {
    const m = new Map()
    for (const r of rows) {
      const k = keyOf(r)
      if (k) m.set(k, [...(m.get(k) ?? []), r])
    }
    return m
  }
  const out = []
  for (const [k, rows] of group(placeAgreements, (r) => (r.rentalId ? `rental:${r.rentalId}` : r.propertyId ? `house:${r.propertyId}` : ''))) {
    const [kind, id] = k.split(':')
    if ((kind === 'rental' && id === exclude.rentalId) || (kind === 'house' && id === exclude.propertyId)) continue
    const place = kind === 'rental' ? biz.get(id) : homes.get(id)
    const ag = currentAgreement(rows)
    if (!place || !ag.files.length) continue
    out.push({ key: k, kind, name: place.name || (kind === 'rental' ? 'Rental' : 'House'), where: kind === 'rental' ? 'Every room' : 'Every tenant of this house', ag })
  }
  for (const [id, rows] of group(tenantAgreements, (r) => r.tenantId)) {
    if (id === exclude.tenantId) continue
    const t = people.get(id)
    const ag = currentAgreement(rows)
    if (!t?.propertyId || !ag.files.length) continue
    const home = homes.get(t.propertyId)
    const rentalName = home?.rentalId ? biz.get(home.rentalId)?.name : ''
    const where = [home?.name, rentalName].filter(Boolean).join(' · ')
    out.push({ key: `tenant:${id}`, kind: 'tenant', name: t.name || 'Tenant', where: where ? `${where} · only for them` : 'Only for them', ag })
  }
  return out.sort((a, b) => String(b.ag.uploadedAt ?? '').localeCompare(String(a.ag.uploadedAt ?? '')) || a.key.localeCompare(b.key))
}

// "5 pages · Photos" · "PDF" · "3 files"
export function agreementKindText(ag) {
  if (!ag?.files.length) return ''
  const n = ag.files.length
  if (ag.kind === 'pdf') return n === 1 ? 'PDF document' : `${n} PDF documents`
  if (ag.kind === 'photos') return `${n} ${n === 1 ? 'page' : 'pages'} · Photos`
  return `${n} files`
}

// The name the landlord and tenant see: "Tenancy agreement · John Mukasa · page 2 of 5 · 13 Dec 2026.jpg"
export function agreementFileName({ tenantName = '', page = 1, pages = 1, ext = 'jpg', day = new Date() } = {}) {
  const d = day.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' })
  const who = tenantName ? ` · ${tenantName}` : ''
  const part = ext === 'pdf' ? (pages > 1 ? ` · ${pages} pages` : '') : pages > 1 ? ` · page ${page} of ${pages}` : ''
  return `Tenancy agreement${who}${part} · ${d}.${ext}`.replace(/[\\/]/g, '-')
}
export const extOf = (type) => ({ 'image/png': 'png', 'image/webp': 'webp', 'application/pdf': 'pdf' })[type] ?? 'jpg'
// The name a downloaded agreement file gets: "Tenancy agreement.pdf" (an older agreement of several files: "Tenancy
// agreement - page 2.jpg"). a: its row; i: its place; n: how many files the agreement has
export function agreementSaveName(a, i = 0, n = 1) {
  const ext = (/\.([a-z0-9]+)$/i.exec(a?.filePath || a?.fileName || '')?.[1] || 'pdf').toLowerCase()
  return n > 1 ? `Tenancy agreement - ${isPdfFile(a) ? 'part' : 'page'} ${i + 1}.${ext}` : `Tenancy agreement.${ext}`
}

// A PDF page the shape of the photo on it, its longer side as long as an A4 page (in points): the photo fills it
const A4_LONG = 841.89
export function pdfPageSize(w, h) {
  const s = A4_LONG / Math.max(w, h)
  return [Math.round(w * s * 100) / 100, Math.round(h * s * 100) / 100]
}

export const mb = (bytes) =>
  bytes < 1024 * 1024 ? `${Math.max(1, Math.round(bytes / 1024))} KB` : `${(bytes / 1024 / 1024).toFixed(bytes < 10 * 1024 * 1024 ? 1 : 0)} MB`

// ── JPEG: which way up the camera saved it (EXIF Orientation, 1 = as stored) ──
// PDF readers ignore this, so a photo turned by the camera (2–8) is drawn upright before it goes into a PDF.
export function exifOrientation(bytes) {
  const b = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes ?? [])
  if (b.length < 4 || b[0] !== 0xff || b[1] !== 0xd8) return 1
  let i = 2
  while (i + 4 <= b.length) {
    if (b[i] !== 0xff) return 1
    const marker = b[i + 1]
    if (marker === 0xff) {
      i++ // fill byte
      continue
    }
    if (marker === 0xd9 || marker === 0xda) return 1 // end, or the picture itself starts: no EXIF before it
    const size = (b[i + 2] << 8) | b[i + 3]
    if (size < 2) return 1
    if (marker === 0xe1 && i + 10 <= b.length && b[i + 4] === 0x45 && b[i + 5] === 0x78 && b[i + 6] === 0x69 && b[i + 7] === 0x66 && b[i + 8] === 0 && b[i + 9] === 0) {
      return tiffOrientation(b, i + 10, Math.min(b.length, i + 2 + size))
    }
    i += 2 + size
  }
  return 1
}
function tiffOrientation(b, t, end) {
  if (t + 8 > end) return 1
  const little = b[t] === 0x49 && b[t + 1] === 0x49
  const big = b[t] === 0x4d && b[t + 1] === 0x4d
  if (!little && !big) return 1
  const u16 = (o) => (little ? b[o] | (b[o + 1] << 8) : (b[o] << 8) | b[o + 1])
  const u32 = (o) => (little ? (b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24)) >>> 0 : ((b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3]) >>> 0)
  if (u16(t + 2) !== 42) return 1
  const ifd = t + u32(t + 4)
  if (ifd + 2 > end) return 1
  const count = u16(ifd)
  for (let k = 0; k < count; k++) {
    const e = ifd + 2 + k * 12
    if (e + 12 > end) return 1
    if (u16(e) === 0x0112) {
      const v = u16(e + 8)
      return v >= 1 && v <= 8 ? v : 1
    }
  }
  return 1
}

// What a JPEG says about its picture (its SOF marker): { w, h, sof (0xC0 baseline, 0xC2 progressive…), parts (1 grey,
// 3 colour, 4 CMYK) }, or null
export function jpegSize(bytes) {
  const b = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes ?? [])
  if (b.length < 4 || b[0] !== 0xff || b[1] !== 0xd8) return null
  let i = 2
  while (i + 9 < b.length) {
    if (b[i] !== 0xff) return null
    const m = b[i + 1]
    if (m === 0xff) {
      i++ // fill byte
      continue
    }
    const size = (b[i + 2] << 8) | b[i + 3]
    // SOF0–SOF15, except DHT (C4), JPG (C8) and DAC (CC)
    if (m >= 0xc0 && m <= 0xcf && m !== 0xc4 && m !== 0xc8 && m !== 0xcc) {
      const h = (b[i + 5] << 8) | b[i + 6]
      const w = (b[i + 7] << 8) | b[i + 8]
      return w && h ? { w, h, sof: m, parts: b[i + 9] } : null
    }
    if (m === 0xd9 || m === 0xda || size < 2) return null
    i += 2 + size
  }
  return null
}

// The size the PDF library (jsPDF) reads from a JPEG: it takes the first marker from C0 to C7 after the first block,
// which is wrong when a Huffman table (C4) comes before the picture's size
function jsPdfReads(b) {
  let block = b[4] * 256 + b[5]
  for (let i = 4; i < b.length; i += 2) {
    i += block
    if (i + 9 >= b.length) return null
    if (b[i + 1] >= 0xc0 && b[i + 1] <= 0xc7) return { w: b[i + 7] * 256 + b[i + 8], h: b[i + 5] * 256 + b[i + 6] }
    block = b[i + 2] * 256 + b[i + 3]
  }
  return null
}

// A JPEG that can go into the PDF exactly as it is → its size { w, h }; null when it must be drawn first: turned by
// the camera (EXIF), an unusual kind (arithmetic, lossless, CMYK), or one the PDF library would read wrongly
export function jpegForPdf(bytes) {
  const b = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes ?? [])
  const s = jpegSize(b)
  if (!s || ![0xc0, 0xc1, 0xc2].includes(s.sof) || ![1, 3].includes(s.parts) || exifOrientation(b) !== 1) return null
  const seen = jsPdfReads(b)
  return seen && seen.w === s.w && seen.h === s.h ? { w: s.w, h: s.h } : null
}

// ── Building the PDF (the browser part is lib/agreementPdf.js) ──
// pages: [{ data: Uint8Array, format: 'JPEG' | 'PNG', w, h }] → the PDF as a Blob. A JPEG goes in exactly as it is
// (no new compression); a PNG stays lossless.
export function pagesToPdf(jsPDF, pages, { title = 'Tenancy agreement' } = {}) {
  if (!pages.length) throw new Error('No pages')
  let doc = null
  for (const [i, p] of pages.entries()) {
    const [pw, ph] = pdfPageSize(p.w, p.h)
    const orientation = pw > ph ? 'landscape' : 'portrait'
    if (!doc) doc = new jsPDF({ unit: 'pt', format: [pw, ph], orientation, compress: true })
    else doc.addPage([pw, ph], orientation)
    // Each page its own name: the library otherwise tells pictures apart by the first half of their bytes only,
    // and would show one photo twice
    doc.addImage(p.data, p.format, 0, 0, pw, ph, `page-${i + 1}`)
  }
  doc.setProperties({ title, creator: 'Renta UG' })
  return doc.output('blob')
}
