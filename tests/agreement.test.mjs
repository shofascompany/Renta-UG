// The signed tenancy agreement (src/lib/agreement.js): which files are the agreement now and in what order, the
// file names, the camera's EXIF turn, the size of a JPEG, and a PDF made of the photos (each JPEG as it is).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { jsPDF } from 'jspdf'
import {
  MAX_PAGES, MAX_FILE_MB, FILE_TYPES, filePart, currentAgreement, agreementKindText, agreementFileName, extOf, pdfPageSize,
  exifOrientation, jpegSize, jpegForPdf, pagesToPdf, isPdfFile, isPhotoFile, mb, agreementsInUse, agreementSaveName,
} from '../src/lib/agreement.js'

const row = (id, name, createdAt) => ({ id, filePath: `landlord/tenant/${name}`, fileName: name, createdAt })

test('the agreements in use: every house, rental and current tenant with one, newest first', () => {
  const pdf = (id, owner, at) => ({ id, filePath: `l/${owner}/${Date.parse(at)}-p01-tenancy-agreement.pdf`, fileName: 'Tenancy agreement.pdf', createdAt: at })
  const data = {
    properties: [{ id: 'h1', name: 'Kisaasi House' }, { id: 'r1room', name: 'Room 3', rentalId: 'b1' }, { id: 'h2', name: 'Ntinda House' }],
    rentals: [{ id: 'b1', name: 'Kira Rentals' }],
    tenants: [
      { id: 't1', name: 'Jane Doe', propertyId: 'r1room' },
      { id: 't2', name: 'Moved Out', propertyId: null },
      { id: 't3', name: 'John Kamera', propertyId: 'h2' },
    ],
    placeAgreements: [
      { ...pdf('a1', 'property-h1', '2026-12-01T10:00:00Z'), propertyId: 'h1', rentalId: null },
      { ...pdf('a2', 'rental-b1', '2026-12-05T10:00:00Z'), propertyId: null, rentalId: 'b1' },
      { ...pdf('a3', 'property-gone', '2026-12-06T10:00:00Z'), propertyId: 'gone', rentalId: null }, // a house deleted since
    ],
    tenantAgreements: [
      { ...pdf('a4', 't1', '2026-12-03T10:00:00Z'), tenantId: 't1' },
      { ...pdf('a5', 't2', '2026-12-07T10:00:00Z'), tenantId: 't2' }, // moved out: no longer in use
      { ...pdf('a6', 't3', '2026-12-02T10:00:00Z'), tenantId: 't3' },
    ],
  }
  const list = agreementsInUse(data)
  assert.deepEqual(list.map((x) => x.key), ['rental:b1', 'tenant:t1', 'tenant:t3', 'house:h1'])
  assert.deepEqual(list.map((x) => [x.kind, x.name, x.where]), [
    ['rental', 'Kira Rentals', 'Every room'],
    ['tenant', 'Jane Doe', 'Room 3 · Kira Rentals · only for them'],
    ['tenant', 'John Kamera', 'Ntinda House · only for them'],
    ['house', 'Kisaasi House', 'Every tenant of this house'],
  ])
  assert.equal(list[0].ag.kind, 'pdf')
  // the one being changed is not listed (a tenant's own; a house's; a rental's)
  assert.ok(!agreementsInUse({ ...data, exclude: { tenantId: 't1' } }).some((x) => x.key === 'tenant:t1'))
  assert.ok(agreementsInUse({ ...data, exclude: { tenantId: 't1' } }).some((x) => x.key === 'rental:b1')) // their rental's stays
  assert.ok(!agreementsInUse({ ...data, exclude: { propertyId: 'h1' } }).some((x) => x.key === 'house:h1'))
  assert.ok(!agreementsInUse({ ...data, exclude: { rentalId: 'b1' } }).some((x) => x.key === 'rental:b1'))
  assert.deepEqual(agreementsInUse(), [])
})

test('a downloaded agreement is named "Tenancy agreement"', () => {
  assert.equal(agreementSaveName({ filePath: 'l/t/1765612345678-p01-tenancy-agreement-john.pdf' }), 'Tenancy agreement.pdf')
  assert.equal(agreementSaveName({ filePath: 'l/t/1765612345678-p02-x.JPG' }, 1, 3), 'Tenancy agreement - page 2.jpg')
  assert.equal(agreementSaveName({ filePath: 'l/t/1-x.pdf' }, 0, 2), 'Tenancy agreement - part 1.pdf')
})

test('up to 10 pages, 50 MB a file, photos or PDF', () => {
  assert.equal(MAX_PAGES, 10)
  assert.equal(MAX_FILE_MB, 50)
  assert.deepEqual(FILE_TYPES, ['image/jpeg', 'image/png', 'image/webp', 'application/pdf'])
})

test('batch and page come from the storage path; older uploads have no page', () => {
  assert.deepEqual(filePart('a/b/1765612345678-p02-tenancy-agreement.jpg'), { batch: 1765612345678, page: 2 })
  assert.deepEqual(filePart('a/b/1765612345678-p10-x.pdf'), { batch: 1765612345678, page: 10 })
  assert.deepEqual(filePart('a/b/1700000000000-tenancy-agreement-photo.jpg'), { batch: 1700000000000, page: 0 })
  assert.deepEqual(filePart('a/b/1700000000000-p-is-not-a-page.jpg'), { batch: 1700000000000, page: 0 })
  assert.deepEqual(filePart(''), { batch: 0, page: 0 })
})

test('the agreement now: the newest upload with pages, in page order; older files are left over', () => {
  const rows = [
    row('old1', '1700000000000-old-photo.jpg', '2025-01-01T10:00:00Z'),
    row('a3', '1765000000000-p03-c.jpg', '2026-12-10T10:00:03Z'),
    row('a1', '1765000000000-p01-a.jpg', '2026-12-10T10:00:01Z'),
    row('b1', '1765999999999-p01-new.pdf', '2026-12-12T09:00:00Z'),
    row('a2', '1765000000000-p02-b.jpg', '2026-12-10T10:00:02Z'),
  ]
  const ag = currentAgreement(rows)
  assert.deepEqual(ag.files.map((a) => a.id), ['b1'])
  assert.equal(ag.kind, 'pdf')
  assert.equal(ag.uploadedAt, '2026-12-12T09:00:00Z')
  assert.deepEqual(ag.leftover.map((a) => a.id).sort(), ['a1', 'a2', 'a3', 'old1'])

  const photos = currentAgreement(rows.filter((r) => r.id !== 'b1'))
  assert.deepEqual(photos.files.map((a) => a.id), ['a1', 'a2', 'a3'])
  assert.equal(photos.kind, 'photos')
  assert.equal(agreementKindText(photos), '3 pages · Photos')
})

test('only older uploads: every file is the agreement, oldest first', () => {
  const ag = currentAgreement([
    row('y', '1700000000500-second.pdf', '2025-02-01T00:00:00Z'),
    row('x', '1700000000000-first.jpg', '2025-01-01T00:00:00Z'),
  ])
  assert.deepEqual(ag.files.map((a) => a.id), ['x', 'y'])
  assert.equal(ag.kind, 'mixed')
  assert.equal(agreementKindText(ag), '2 files')
  assert.deepEqual(ag.leftover, [])
})

test('no agreement yet', () => {
  const ag = currentAgreement([])
  assert.deepEqual(ag.files, [])
  assert.equal(ag.kind, null)
  assert.equal(ag.uploadedAt, null)
  assert.equal(agreementKindText(ag), '')
  assert.equal(agreementKindText(currentAgreement([row('p', '1765-p01-x.pdf', 't')])), 'PDF document')
  assert.equal(agreementKindText(currentAgreement([row('p', '1765-p01-x.jpg', 't')])), '1 page · Photos')
})

test('photo or PDF, from the file name', () => {
  assert.equal(isPdfFile({ filePath: 'a/b/1-p01-x.PDF' }), true)
  assert.equal(isPhotoFile({ filePath: 'a/b/1-p01-x.jpeg' }), true)
  assert.equal(isPhotoFile({ filePath: 'a/b/1-p01-x.webp' }), true)
  assert.equal(isPhotoFile({ filePath: 'a/b/1-p01-x.pdf' }), false)
})

test('file names say whose agreement it is, the page and the day', () => {
  const day = new Date('2026-12-13T09:00:00Z')
  assert.equal(agreementFileName({ tenantName: 'John Mukasa', page: 2, pages: 5, ext: 'jpg', day }), 'Tenancy agreement · John Mukasa · page 2 of 5 · 13 Dec 2026.jpg')
  assert.equal(agreementFileName({ tenantName: 'John Mukasa', pages: 5, ext: 'pdf', day }), 'Tenancy agreement · John Mukasa · 5 pages · 13 Dec 2026.pdf')
  assert.equal(agreementFileName({ tenantName: '', page: 1, pages: 1, ext: 'png', day }), 'Tenancy agreement · 13 Dec 2026.png')
  assert.equal(agreementFileName({ tenantName: 'A/B', pages: 1, ext: 'pdf', day }), 'Tenancy agreement · A-B · 13 Dec 2026.pdf')
  assert.equal(extOf('image/png'), 'png')
  assert.equal(extOf('image/webp'), 'webp')
  assert.equal(extOf('application/pdf'), 'pdf')
  assert.equal(extOf('image/jpeg'), 'jpg')
  assert.equal(mb(3.25 * 1024 * 1024), '3.3 MB')
  assert.equal(mb(31 * 1024 * 1024), '31 MB')
  assert.equal(mb(40 * 1024), '40 KB') // small files: not "0.0 MB"
  assert.equal(mb(200), '1 KB')
  assert.equal(mb(1024 * 1024), '1.0 MB')
})

test('a PDF page is the shape of its photo, the long side as long as A4', () => {
  assert.deepEqual(pdfPageSize(3000, 4000), [631.42, 841.89])
  assert.deepEqual(pdfPageSize(4000, 3000), [841.89, 631.42])
  assert.deepEqual(pdfPageSize(1000, 1000), [841.89, 841.89])
})

// ── JPEG bytes ──
// A camera's EXIF block with one entry: Orientation = v
function exifJpeg(v, little = false) {
  const u16 = (n) => (little ? [n & 255, n >> 8] : [n >> 8, n & 255])
  const u32 = (n) => (little ? [n & 255, (n >> 8) & 255, (n >> 16) & 255, n >>> 24] : [n >>> 24, (n >> 16) & 255, (n >> 8) & 255, n & 255])
  const tiff = [...(little ? [0x49, 0x49] : [0x4d, 0x4d]), ...u16(42), ...u32(8), ...u16(1), ...u16(0x0112), ...u16(3), ...u32(1), ...u16(v), 0, 0, ...u32(0)]
  const body = [0x45, 0x78, 0x69, 0x66, 0, 0, ...tiff]
  const len = body.length + 2
  return new Uint8Array([0xff, 0xd8, 0xff, 0xe1, len >> 8, len & 255, ...body, 0xff, 0xd9])
}
// The headers of a camera JPEG, 3000 × 4000 (only what the PDF library reads: it does not decode the picture).
// sof: the kind (C0 baseline, C2 progressive…); parts: 3 colour, 4 CMYK; dhtFirst: a Huffman table before the size.
function cameraJpeg({ w = 3000, h = 4000, sof = 0xc0, parts = 3, dhtFirst = false, exif = 0 } = {}) {
  const seg = (marker, body) => [0xff, marker, (body.length + 2) >> 8, (body.length + 2) & 255, ...body]
  const app0 = seg(0xe0, [0x4a, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1, 0, 1, 0, 0])
  const dqt = seg(0xdb, [0, ...new Array(64).fill(1)])
  const sofSeg = seg(sof, [8, h >> 8, h & 255, w >> 8, w & 255, parts, ...new Array(parts * 3).fill(1)])
  const dht = seg(0xc4, [0, ...new Array(16).fill(0), 0])
  const sos = seg(0xda, [1, 1, 0, 0, 63, 0])
  const exifBytes = exif ? [...exifJpeg(exif).slice(2, -2)] : []
  return new Uint8Array([0xff, 0xd8, ...app0, ...exifBytes, ...dqt, ...(dhtFirst ? [...dht, ...sofSeg] : [...sofSeg, ...dht]), ...sos, 0x12, 0x34, 0xff, 0xd9])
}
// The smallest JPEG there is: one pixel, arithmetic coding (SOF9), which the PDF library can't read
const PIXEL = Uint8Array.from(
  Buffer.from(
    '/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAAMCAgICAgMCAgIDAwMDBAYEBAQEBAgGBgUGCQgKCgkICQkKDA8MCgsOCwkJDRENDg8QEBEQCgwSExIQEw8QEBD/yQALCAABAAEBAREA/8wABgAQEAX/2gAIAQEAAD8A0s8g/9k=',
    'base64',
  ),
)

test('which way up the camera saved a photo (EXIF Orientation)', () => {
  for (const v of [1, 3, 6, 8]) {
    assert.equal(exifOrientation(exifJpeg(v)), v, `big-endian ${v}`)
    assert.equal(exifOrientation(exifJpeg(v, true)), v, `little-endian ${v}`)
  }
  assert.equal(exifOrientation(exifJpeg(9)), 1) // not a real value
  assert.equal(exifOrientation(PIXEL), 1) // no EXIF
  assert.equal(exifOrientation(new Uint8Array([0x89, 0x50, 0x4e, 0x47])), 1) // a PNG
  assert.equal(exifOrientation(new Uint8Array([0xff, 0xd8, 0xff, 0xe1, 0x00])), 1) // cut short
})

test('what a JPEG says about its picture', () => {
  assert.deepEqual(jpegSize(cameraJpeg()), { w: 3000, h: 4000, sof: 0xc0, parts: 3 })
  assert.deepEqual(jpegSize(cameraJpeg({ dhtFirst: true, sof: 0xc2 })), { w: 3000, h: 4000, sof: 0xc2, parts: 3 })
  assert.deepEqual(jpegSize(PIXEL), { w: 1, h: 1, sof: 0xc9, parts: 1 })
  assert.equal(jpegSize(exifJpeg(1)), null) // no picture in it
  assert.equal(jpegSize(new Uint8Array([1, 2, 3])), null)
})

test('a JPEG goes into the PDF as it is only when the PDF library reads it right and it is upright', () => {
  assert.deepEqual(jpegForPdf(cameraJpeg()), { w: 3000, h: 4000 })
  assert.deepEqual(jpegForPdf(cameraJpeg({ sof: 0xc2 })), { w: 3000, h: 4000 }) // progressive
  assert.deepEqual(jpegForPdf(cameraJpeg({ exif: 1 })), { w: 3000, h: 4000 }) // EXIF says: as stored
  assert.equal(jpegForPdf(cameraJpeg({ exif: 6 })), null) // the camera turned it: drawn upright first
  assert.equal(jpegForPdf(cameraJpeg({ dhtFirst: true })), null) // the library would read the table as the size
  assert.equal(jpegForPdf(cameraJpeg({ parts: 4 })), null) // CMYK
  assert.equal(jpegForPdf(PIXEL), null) // arithmetic coding
})

test('a PDF of the photos: one page each, the shape of its photo, the JPEG put in as it is', async () => {
  const tall = cameraJpeg()
  const wide = cameraJpeg({ w: 4000, h: 3000 })
  const blob = pagesToPdf(
    jsPDF,
    [
      { data: tall, format: 'JPEG', w: 3000, h: 4000 },
      { data: wide, format: 'JPEG', w: 4000, h: 3000 },
    ],
    { title: 'Tenancy agreement · Test' },
  )
  const text = Buffer.from(await blob.arrayBuffer()).toString('latin1')
  assert.ok(text.startsWith('%PDF-'))
  assert.equal((text.match(/\/Type \/Page\b/g) ?? []).length, 2)
  assert.match(text, /\/MediaBox \[0 0 631\.4\d* 841\.8\d*\]/) // portrait page
  assert.match(text, /\/MediaBox \[0 0 841\.8\d* 631\.4\d*\]/) // landscape page
  assert.equal((text.match(/\/Filter \/DCTDecode/g) ?? []).length, 2) // the JPEGs themselves, not decoded and compressed again
  assert.match(text, /\/Width 3000\n\/Height 4000/)
  assert.match(text, /\/Width 4000\n\/Height 3000/)
  assert.ok(text.includes(Buffer.from(tall).toString('latin1')), 'the first JPEG is in the PDF byte for byte')
  assert.ok(text.includes(Buffer.from(wide).toString('latin1')), 'the second JPEG is in the PDF byte for byte')
  assert.match(text, /\/Title \(Tenancy agreement/)
  assert.throws(() => pagesToPdf(jsPDF, []), /No pages/)
})
