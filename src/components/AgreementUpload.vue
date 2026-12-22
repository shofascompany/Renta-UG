<script setup>
import { computed, nextTick, onBeforeUnmount, reactive, ref, useId, watch } from 'vue'
import { ArrowLeft, Check, ChevronLeft, ChevronRight, Crop, ImagePlus, Info, Loader2, Upload, X } from '@lucide/vue'
import CameraCapture from '@/components/CameraCapture.vue'
import PhotoEditor from '@/components/PhotoEditor.vue'
import AgreementLibrary from '@/components/AgreementLibrary.vue'
import { useRentalStore } from '@/stores/rental'
import { askConfirm } from '@/composables/useConfirm'
import { holdPage } from '@/lib/pageScroll'
import { MAX_PAGES, MAX_FILE_MB, agreementFileName, agreementsInUse, isPdfFile, mb } from '@/lib/agreement'
import { photosToPdf } from '@/lib/agreementPdf'
import { pdfPageImages } from '@/lib/pdfImages'
import { makePage as cutPage, NotADocument } from '@/lib/docPhoto'

// Landlord: upload (or change) a tenancy agreement, as one PDF: a tenant's own, or a whole property's.
//   Opening it opens the camera straight away (the phone's photos are in the camera too). Once there is a page, the
//   pages show on a page of their own, over the whole screen (under the camera while it is open). Nothing taken or
//   chosen (the camera closed, the photos not chosen after all): it closes again; photos from the phone that were
//   all refused: the camera opens again, saying why.
//   Pages: up to 10 photos (MAX_PAGES), taken with the camera (one after the other) or chosen from the phone
//   (several at once). Each page is cut out of its photo by itself and made straight (lib/docPhoto.js), as sharp as
//   the photo; when the page can't be told apart, the whole photo is kept. A photo taken with the camera here is
//   always added; one chosen from the phone with no writing anywhere on it is not (it is not a page of the
//   agreement), and it says so.
//   The pages show as cards side by side, down to the Upload button: the page showing in the middle, the ones beside it
//   a little at each side. Swipe left or right (or the arrow keys, the arrows on computers, a tap on the one beside
//   it): the next one glides to the middle. On the page in the middle: Delete (an X, top left), Edit (its corners,
//   turn it, straighten it: PhotoEditor) at the top right, add pages (an add-image icon: the camera again) at the
//   bottom left, and which page it is at the bottom right. Tap it: it shows on its own,
//   from the top of the screen to the bottom (swiped sideways to see all of it), with only a back button. Hold it,
//   then move it left or right, to put it in another place: it steps from place to place, the others gliding past it.
//   Upload → the pages are put together in one PDF, in that order, and it is uploaded: the agreement is always one
//   PDF, never photos. A PDF too big to upload is made again with smaller pages. The button says, word by word,
//   what it is doing.
// The library icon in the camera (top right) opens the agreements already in use (AgreementLibrary): the one chosen
//   gives its pages here, each drawn as a picture, to edit, put in order, add to and upload like photos taken.
// The new agreement replaces the one there was, only once it is saved (stores/rental.js).
// Whose it is: one tenant's own (tenantId), a house's (propertyId) or a rental business's (rentalId: every room in it).
const open = defineModel({ type: Boolean, default: false })
const props = defineProps({
  tenantId: { type: String, default: null },
  propertyId: { type: String, default: null },
  rentalId: { type: String, default: null },
  name: { type: String, default: '' }, // the tenant's or the place's name, on the PDF and its file name
  replacing: Boolean, // there is an agreement already: this one takes its place
  title: { type: String, default: '' }, // the page's heading, when it says more than Upload / Change
})
const emit = defineEmits(['done'])
const rental = useRentalStore()

const pages = ref([]) // { id, camera, original (the photo), edit (how it is cut), file (the page), url (of file), thumb, width, height }
const busy = ref(false) // the PDF is being made and uploaded
const error = ref('')
const notice = ref('')
const pending = ref(0) // photos still being read
const room = computed(() => MAX_PAGES - pages.value.length - pending.value)
const total = computed(() => pages.value.length + pending.value) // what shows, one at a time: the pages, then the photos being read
const pageShown = computed(() => open.value && total.value > 0)
const picking = ref(false) // the phone's photos (or its camera app) are open: waiting for what is chosen
const libraryOpen = ref(false) // the agreements already in use are open (the library icon in the camera)
const heading = computed(() => props.title || (props.replacing ? 'Change tenancy agreement' : 'Upload tenancy agreement'))
const calm = () => Boolean(window.matchMedia?.('(prefers-reduced-motion: reduce)').matches)
let seq = 0

// ── Open / close: never while uploading; pages already added are only thrown away when the landlord says so ──
async function close() {
  if (busy.value) return
  if (pages.value.length || pending.value) {
    const yes = await askConfirm({
      title: 'Discard these pages?',
      text: 'The pages you added are not uploaded yet.',
      confirm: 'Discard',
      cancel: 'Keep them',
      tone: 'danger',
    })
    if (!yes || busy.value) return
  }
  open.value = false
}
let session = 0 // photos still being read when it closed never join the next time it opens
watch(open, (v) => {
  session++
  pending.value = 0
  picking.value = false
  endGesture()
  at.value = 0
  if (v) {
    clearPages()
    error.value = ''
    notice.value = ''
  } else {
    cameraOpen.value = false
    libraryOpen.value = false
    viewId.value = null
    editorOpen.value = false
    editing.value = null
    clearPages()
  }
  cameraNotice.value = ''
  if (v) cameraOpen.value = true // straight to the camera
})
// Nothing to show (no pages, the camera closed, no photos being chosen): it closes. again: photos chosen from the
// phone were all refused: the camera opens again, saying why.
function settle({ again = false } = {}) {
  if (!open.value || busy.value || total.value > 0 || cameraOpen.value || picking.value || libraryOpen.value) return
  if (again && error.value) {
    cameraNotice.value = error.value
    error.value = ''
    cameraOpen.value = true
  } else open.value = false
}
function forget(p) {
  URL.revokeObjectURL(p.url)
  if (p.thumb) URL.revokeObjectURL(p.thumb)
}
function clearPages() {
  pages.value.forEach(forget)
  pages.value = []
}

// ── Reading the photos (one after the other, so they stay in the order they were taken or chosen) ──
// Each becomes a page: cut out of the photo, and checked for writing (lib/docPhoto.js) unless it was taken with the
// camera here (camera: those are always taken)
let queue = Promise.resolve()
const NOT_PAGE = 'no writing was found on it, so it is not a page of the agreement'
async function readPage(raw, { camera = false } = {}) {
  const label = raw.name || 'This photo'
  if (raw.type && !/^image\//.test(raw.type)) throw new Error(`${label} is not a photo. Choose photos of the agreement.`)
  let page
  try {
    page = await cutPage(raw, { auto: true, check: !camera })
  } catch (e) {
    if (e instanceof NotADocument) throw e
    throw new Error(`${label} could not be read. Choose a JPG or PNG photo.`)
  }
  if (page.file.size > MAX_FILE_MB * 1024 * 1024) {
    forget(page)
    throw new Error(`${label} is ${mb(page.file.size)}: a page can be ${MAX_FILE_MB} MB at most.`)
  }
  return { id: ++seq, camera, ...page }
}
// What went wrong with photos of one go: those with no writing told together, then any other trouble
function batchError({ total, refused, other }) {
  const parts = []
  if (refused) {
    parts.push(
      total === 1
        ? `That photo was not added: ${NOT_PAGE}. Use a photo of the page itself.`
        : `${refused} of the ${total} photos ${refused === 1 ? 'was' : 'were'} not added: no writing was found on ${refused === 1 ? 'it' : 'them'}. Use photos of the pages themselves.`,
    )
  }
  if (other) parts.push(other)
  return parts.join(' ')
}
// New pages at the end (as many as there is room for); each one shows as soon as it is ready.
// camera: taken with the camera inside Renta.
function addFiles(list, { camera = false } = {}) {
  const files = [...(list ?? [])]
  if (!files.length) return
  error.value = ''
  notice.value = ''
  const take = files.slice(0, Math.max(0, room.value))
  if (take.length < files.length) {
    notice.value = take.length
      ? `An agreement can have ${MAX_PAGES} pages: the first ${take.length} of the ${files.length} photos were added.`
      : `An agreement can have ${MAX_PAGES} pages at most.`
  }
  pending.value += take.length
  const mine = session
  const batch = { total: take.length, left: take.length, refused: 0, other: '' }
  for (const f of take) {
    queue = queue.then(async () => {
      if (mine !== session) return
      try {
        const page = await readPage(f, { camera })
        if (mine !== session) return forget(page)
        pages.value.push(page)
        if (!g) at.value = pages.value.length - 1 // the new page shows (not while a finger is on the pages)
      } catch (e) {
        if (e instanceof NotADocument) batch.refused++
        else batch.other = e.message
      } finally {
        if (mine === session) {
          pending.value--
          if (--batch.left === 0) {
            if (batch.refused || batch.other) {
              error.value = batchError(batch)
              if (camera && cameraOpen.value) cameraNotice.value = error.value // seen in the camera too
            }
            settle({ again: true }) // none of them became a page: back to the camera, saying why
          }
        }
      }
    })
  }
}

// ── Editing a page: its corners, turning and straightening it (PhotoEditor) ──
const editorOpen = ref(false)
const editing = ref(null) // the page being edited
function editPage(i) {
  const p = pages.value[i]
  if (!p || busy.value) return
  editing.value = p
  editorOpen.value = true
}
function onEdited(page) {
  const old = editing.value
  editing.value = null
  const i = pages.value.indexOf(old)
  if (i < 0) return forget(page)
  if (page.file.size > MAX_FILE_MB * 1024 * 1024) {
    forget(page)
    error.value = `Page ${i + 1} would be ${mb(page.file.size)}: a page can be ${MAX_FILE_MB} MB at most.`
    return
  }
  pages.value.splice(i, 1, { id: old.id, camera: old.camera, ...page })
  forget(old)
  error.value = ''
}
watch(editorOpen, (v) => {
  if (!v) editing.value = null
})
const editTitle = computed(() => {
  const i = pages.value.indexOf(editing.value)
  return i < 0 ? 'Edit the page' : `Edit page ${i + 1}`
})

// Delete: the page shrinks away, then the next one slides into its place
const leaving = ref(null) // id of the page going
function removePage(i) {
  const p = pages.value[i]
  if (!p || busy.value || leaving.value !== null) return
  notice.value = ''
  leaving.value = p.id
  setTimeout(
    () => {
      leaving.value = null
      const k = pages.value.indexOf(p)
      if (k < 0) return // the page was closed meanwhile
      pages.value.splice(k, 1) // the cards after it glide into its place
      forget(p)
      settle() // that was the last page: it closes
    },
    calm() ? 0 : 220,
  )
}

// ── Where photos come from: the camera inside Renta, the phone's photos, or the phone's own camera app ──
const galleryMany = ref(null)
const cameraApp = ref(null)
const cameraOpen = ref(false)
const cameraNotice = ref('') // the last photo taken was not added: why (shown in the camera)
watch(cameraOpen, (v) => {
  if (v) return
  cameraNotice.value = ''
  settle() // closed with nothing taken: the end
})
// The phone's photos or its camera app: waiting for what is chosen (picking) until it comes, or the picker is closed
function pickWith(input) {
  if (!input) return
  picking.value = true
  input.click()
}
function onPickCancel() {
  picking.value = false
  settle()
}

// Add pages (the add-image icon on the page, bottom left): the camera again; the phone's photos are in it too
function takePhotos() {
  if (busy.value || room.value <= 0) return
  cameraOpen.value = true
}
// Photos chosen from the phone, or just taken with its camera app: new pages at the end
function onPicked(e) {
  const input = e.target
  const files = [...(input.files ?? [])]
  input.value = '' // the same photos can be chosen again
  picking.value = false
  if (!files.length) return settle()
  const camera = input === cameraApp.value // just taken with the phone's camera app: kept like the camera's
  addFiles(files, { camera })
}
function onCameraPhoto(file) {
  cameraNotice.value = ''
  addFiles([file], { camera: true })
  if (room.value <= 0) cameraOpen.value = false // all the pages there can be: the camera closes
}
// From the camera: the phone's photos (its icon, or the camera can't be used), or the phone's own camera app.
// (The camera has closed already; picking keeps this open meanwhile.)
const fromCameraFallback = () => pickWith(galleryMany.value)
const fromCameraApp = () => pickWith(cameraApp.value)
const cameraHint = `Take each page in turn, up to ${MAX_PAGES}, then tap Done.`
const cameraThumbs = computed(() => pages.value.map((p) => p.thumb || p.url))

// ── The library (its icon in the camera, top right): the agreements already in use, to start from one of them ──
// Its pages take the place of the pages here (after asking, when there are some), each drawn as a picture
// (lib/pdfImages.js; an older agreement of photos: the photos as they are). They show at once, each one as soon as it
// is ready, and are then like photos taken: edited, put in order, added to, uploaded as a new agreement.
const libraryItems = computed(() =>
  agreementsInUse({
    tenantAgreements: rental.tenant_agreements,
    placeAgreements: rental.property_agreements,
    tenants: rental.tenants,
    properties: rental.properties,
    rentals: rental.rentals,
    exclude: { tenantId: props.tenantId, propertyId: props.propertyId, rentalId: props.rentalId },
  }),
)
let chose = false // the library closed because one was chosen (not Back)
function openLibrary() {
  if (busy.value) return
  libraryOpen.value = true
}
// Back from the library: to the pages, or (none yet) to the camera it was opened from
watch(libraryOpen, (v) => {
  if (v) return
  if (chose) {
    chose = false
    return
  }
  if (open.value && !busy.value && total.value === 0) cameraOpen.value = true
})
const OPEN_FAILED = 'That agreement could not be opened. Check your internet and try again.'
async function useAgreement(item) {
  if (busy.value || !open.value || !item?.ag?.files?.length) return
  const had = pages.value.length + pending.value
  if (had) {
    const yes = await askConfirm({
      title: 'Use this agreement?',
      text: `Its pages take the place of the ${had} page${had === 1 ? '' : 's'} you added.`,
      confirm: 'Use it',
      cancel: 'Keep mine',
    })
    if (!yes || busy.value || !open.value) return
  }
  chose = libraryOpen.value
  libraryOpen.value = false
  session++ // photos still being read are not added
  const mine = session
  endGesture()
  clearPages()
  viewId.value = null
  error.value = ''
  notice.value = ''
  cameraNotice.value = ''
  at.value = 0
  const files = item.ag.files
  pending.value = Math.min(MAX_PAGES, files.length) // one waiting card per file, until its pages are known
  cameraOpen.value = false
  const add = async (file) => {
    const page = await cutPage(file, { check: false }) // the whole picture is the page
    if (mine !== session) return forget(page)
    pages.value.push({ id: ++seq, camera: true, ...page }) // like a photo taken here: never refused for lack of writing
    pending.value = Math.max(0, pending.value - 1)
  }
  let all = 0 // pages the agreement has
  try {
    for (const a of files) {
      if (mine !== session) return
      const room = MAX_PAGES - pages.value.length - (pending.value - 1) // this file's waiting card is its own
      if (room <= 0) {
        all += 1 // no room left for it: its waiting card goes
        pending.value = Math.max(0, pending.value - 1)
        continue
      }
      const url = await rental.fileUrl('agreements', a.filePath)
      if (!url) throw new Error(OPEN_FAILED)
      if (mine !== session) return
      if (isPdfFile(a)) {
        await pdfPageImages(url, {
          maxPages: room,
          onCount: (n, count) => {
            all += count
            if (mine === session) pending.value = Math.max(0, pending.value - 1 + n)
          },
          onPage: add,
          stopped: () => mine !== session,
        })
      } else {
        const res = await fetch(url)
        if (!res.ok) throw new Error(OPEN_FAILED)
        const blob = await res.blob()
        if (mine !== session) return
        all += 1
        await add(new File([blob], a.fileName || 'page.jpg', { type: blob.type || 'image/jpeg', lastModified: Date.now() }))
      }
    }
    if (mine === session && all > pages.value.length && pages.value.length) {
      notice.value = `An agreement can have ${MAX_PAGES} pages: the first ${pages.value.length} of its ${all} pages were added.`
    }
  } catch {
    if (mine === session) error.value = OPEN_FAILED
  } finally {
    if (mine === session) {
      pending.value = 0
      settle({ again: true }) // nothing could be read: back to the camera, saying why
    }
  }
}

// ── One page on its own, full screen (tap it): only that page and a back button. The page fills the screen from top
// to bottom; wider than the screen, it is swiped (or the arrow keys moved) sideways, starting from its middle. ──
const viewId = ref(null) // id of the page seen on its own
const viewScroll = ref(null)
const viewed = computed(() => pages.value.find((p) => p.id === viewId.value) ?? null)
const viewIndex = computed(() => pages.value.indexOf(viewed.value))
function onViewImg() {
  const el = viewScroll.value
  if (el) el.scrollLeft = (el.scrollWidth - el.clientWidth) / 2
}
function viewPage(i) {
  const p = pages.value[i]
  if (!p || busy.value) return
  viewId.value = p.id
}
function closeView() {
  viewId.value = null
}
// Escape: back to the pages (only this closes: the page behind stays)
function onViewKey(e) {
  if (e.key !== 'Escape') return
  e.stopPropagation()
  closeView()
}
watch(viewed, (p, before) => {
  if (p && !before) {
    window.addEventListener('keydown', onViewKey, true)
    nextTick(() => viewScroll.value?.focus({ preventScroll: true }))
  } else if (!p && before) {
    window.removeEventListener('keydown', onViewKey, true)
    viewId.value = null // gone (the pages closed): it closes
    nextTick(() => car.value?.focus({ preventScroll: true }))
  }
})

// ── The pages, as cards side by side ──
// The page showing is in the middle, as big as fits; the ones beside it show a little at each side, smaller and paler.
// Swipe (finger, pen or mouse): the cards follow it, the one coming to the middle growing as the other shrinks, and a
// quick flick or a long enough pull brings the next one to the middle (it glides there). Tap one beside it: it comes
// to the middle. Hold the page in the middle still (HOLD_MS), then move it left or right: it steps from place to place
// (one place every `step` px, and on by itself near the edges), the others gliding past it. The order here is the
// order in the PDF. The cards stay in the order they were added in the page (by id): only where they show changes,
// so a page that changes place glides there.
const HOLD_MS = 350
const SLOP = 10 // px: moved less than this, it is still a tap or a hold
const PEEK = 22 // px: at least this much of the pages beside it shows at each side
const GAP = 12 // px between the cards
const ROOM_Y = 12 // px above and below the card in the middle
const car = ref(null) // the box the pages show in
const howId = useId() // how to use it, for screen readers (it isn't written on the screen)
const carSize = reactive({ w: 0, h: 0 })
let carWatch = null
function measureCar() {
  const el = car.value
  if (!el) return
  carSize.w = el.clientWidth
  carSize.h = el.clientHeight
}
watch(
  car,
  (el) => {
    carWatch?.disconnect()
    carWatch = null
    if (!el) return
    carWatch = new ResizeObserver(measureCar)
    carWatch.observe(el)
    measureCar()
  },
  { flush: 'post' },
)
const at = ref(0) // which one shows
const gesture = ref('') // '' | press | swipe | lift
const dragX = ref(0) // px: the pages follow the finger while swiping
const lifted = ref(false)
const liftX = ref(0) // px: the held page leans toward the finger
let g = null // the finger (or mouse) on the pages: { id, x, y, cx, lastX, lastT, v, timer, pid, start, base, step }
let edgeTimer = 0
let listening = false
let swallowAt = 0 // the click that ends a swipe or a move doesn't also open the page

function go(i) {
  if (!total.value) return
  at.value = Math.max(0, Math.min(total.value - 1, i))
}
watch(total, (n) => {
  if (at.value > n - 1) at.value = Math.max(0, n - 1)
})
// Each card the shape of its page: as big as fits, leaving room for the ones beside it (x: where it starts)
const ratioOf = (p) => (p?.width && p?.height ? p.width / p.height : 0.75)
const cards = computed(() => {
  const maxW = Math.max(0, Math.min(carSize.w - 2 * (PEEK + GAP), carSize.w * 0.86))
  const maxH = Math.max(0, carSize.h - 2 * ROOM_Y)
  const shapes = [...pages.value.map(ratioOf), ...Array.from({ length: pending.value }, () => 0.75)]
  let x = 0
  return shapes.map((r) => {
    const w = Math.min(maxW, maxH * r)
    const card = { x, w, h: w / r }
    x += w + GAP
    return card
  })
})
// The cards in the page: always in the order they were added (i: their place)
const slides = computed(() => pages.value.map((p, i) => ({ p, i })).sort((a, b) => a.p.id - b.p.id))
const stepOf = () => (cards.value[at.value]?.w || carSize.w || 1) + GAP // from the middle card to the next one
const pos = computed(() => at.value - dragX.value / stepOf()) // which card is in the middle (between two while pulled)
const trackStyle = computed(() => {
  const c = cards.value[at.value]
  const x = c ? carSize.w / 2 - (c.x + c.w / 2) : 0
  return { transform: `translate3d(${x + dragX.value}px, 0, 0)` }
})
const slideClass = (i) => ({ 'is-on': i === at.value, 'is-held': lifted.value && i === at.value })
const slideStyle = (i) => {
  const c = cards.value[i]
  return c ? { width: `${c.w}px`, transform: `translate3d(${c.x}px, 0, 0)` } : { width: '0px' }
}
// The card in the middle full size; the ones beside it smaller and paler, the side nearest the middle staying put (the
// gap stays the same), all in between while a finger pulls them
function sheetStyle(i) {
  const c = cards.value[i]
  if (!c) return { width: '0px', height: '0px' }
  const size = { width: `${c.w}px`, height: `${c.h}px` }
  if (pages.value[i] && pages.value[i].id === leaving.value) return { ...size, transform: 'translateY(4%) scale(0.82)', opacity: 0 }
  if (lifted.value && i === at.value) return { ...size, transform: `translateX(${liftX.value}px) scale(0.9)` }
  const d = i - pos.value
  const k = Math.min(1, Math.abs(d))
  const s = 1 - 0.1 * k
  const x = (-Math.sign(d) * (1 - s) * c.w) / 2
  return { ...size, transform: `translateX(${x.toFixed(2)}px) scale(${s.toFixed(4)})`, opacity: (1 - 0.4 * k).toFixed(3) }
}
const near = (i) => Math.abs(i - at.value) <= 2 // full size only for the cards that show
// Tap: the card in the middle opens on its own; one beside it comes to the middle
function onSheet(i) {
  if (i !== at.value) return go(i)
  viewPage(i)
}

function onDown(e) {
  swallowAt = 0 // a new press: what came before is over
  if (g || busy.value || !e.isPrimary || (e.pointerType === 'mouse' && e.button !== 0)) return
  if (e.target.closest?.('button')) return // the page's own buttons (Edit, Delete, Add pages, the arrows)
  g = { id: e.pointerId, x: e.clientX, y: e.clientY, cx: e.clientX, lastX: e.clientX, lastT: e.timeStamp, v: 0, timer: 0 }
  gesture.value = 'press'
  // Held still: only the card in the middle is picked up
  const onMiddle = Boolean(e.target.closest?.('.au-slide.is-on'))
  if (onMiddle && at.value < pages.value.length && pages.value.length > 1) g.timer = setTimeout(lift, HOLD_MS)
  listen(true)
}
function onMove(e) {
  if (!g || e.pointerId !== g.id) return
  g.cx = e.clientX
  const dx = e.clientX - g.x
  const dy = e.clientY - g.y
  if (gesture.value === 'press') {
    if (Math.abs(dx) > SLOP && Math.abs(dx) > Math.abs(dy)) {
      clearTimeout(g.timer)
      gesture.value = 'swipe'
      g.x += Math.sign(dx) * SLOP // the pages start moving from here, without a jump
    } else if (Math.abs(dy) > SLOP) {
      endGesture() // up or down: not for the pages
      return
    } else return
  }
  if (gesture.value === 'swipe') {
    const w = stepOf()
    const d = e.clientX - g.x
    const end = (at.value === 0 && d > 0) || (at.value >= total.value - 1 && d < 0)
    dragX.value = end ? d * 0.3 : Math.max(-w, Math.min(w, d)) // no page beyond: it only gives a little
    const dt = e.timeStamp - g.lastT
    if (dt > 0) g.v = (e.clientX - g.lastX) / dt
    g.lastX = e.clientX
    g.lastT = e.timeStamp
  } else if (gesture.value === 'lift') liftMove()
}
function onUp(e) {
  if (!g || e.pointerId !== g.id) return
  const mode = gesture.value
  if (mode === 'swipe' && e.type === 'pointerup') {
    const w = stepOf()
    const d = g.cx - g.x // where the finger last was (some browsers give a let-go with no position)
    const flick = e.timeStamp - g.lastT < 120 // still moving when let go
    if (d < -w * 0.2 || (flick && g.v < -0.3)) go(at.value + 1)
    else if (d > w * 0.2 || (flick && g.v > 0.3)) go(at.value - 1)
  }
  if (mode === 'swipe' || mode === 'lift') swallowAt = Date.now()
  endGesture()
}
// Closing, uploading, leaving the window: the finger's work ends where it is (the pages slide back into place)
function endGesture() {
  if (!g) return
  clearTimeout(g.timer)
  clearInterval(edgeTimer)
  g = null
  gesture.value = ''
  dragX.value = 0
  lifted.value = false
  liftX.value = 0
  listen(false)
}
function listen(on) {
  if (on === listening) return
  listening = on
  const how = on ? 'addEventListener' : 'removeEventListener'
  window[how]('pointermove', onMove)
  window[how]('pointerup', onUp)
  window[how]('pointercancel', onUp)
  window[how]('blur', endGesture)
}

function lift() {
  if (!g || gesture.value !== 'press' || busy.value) return
  const p = pages.value[at.value]
  if (!p || pages.value.length < 2) return
  const w = car.value?.clientWidth || 360
  g.pid = p.id
  g.start = at.value
  g.base = g.cx
  g.step = Math.min(110, Math.max(48, (w * 0.4) / (pages.value.length - 1))) // from the middle, every place is in reach
  gesture.value = 'lift'
  lifted.value = true
  liftX.value = 0
  navigator.vibrate?.(15)
  edgeTimer = setInterval(edgeStep, 420)
}
function liftMove() {
  const n = pages.value.length
  const from = pages.value.findIndex((p) => p.id === g.pid)
  if (from < 0) return endGesture()
  const to = Math.max(0, Math.min(n - 1, g.start + Math.round((g.cx - g.base) / g.step)))
  if (to !== from) {
    // The held card stays in the middle (the cards and the row glide together); the one it passed glides to its other side
    const [p] = pages.value.splice(from, 1)
    pages.value.splice(to, 0, p)
    at.value = to
    navigator.vibrate?.(8)
  }
  const rest = g.cx - g.base - (to - g.start) * g.step
  liftX.value = Math.max(-g.step, Math.min(g.step, rest)) * 0.7
}
// Held near the left or right edge: it keeps going, one place at a time
function edgeStep() {
  if (!g || gesture.value !== 'lift') return
  const r = car.value?.getBoundingClientRect()
  if (!r) return
  const edge = r.width * 0.14
  const i = pages.value.findIndex((p) => p.id === g.pid)
  if (g.cx > r.right - edge && i < pages.value.length - 1) g.base -= g.step
  else if (g.cx < r.left + edge && i > 0) g.base += g.step
  else return
  liftMove()
}
// While the pages are being swiped or a page is held, the finger moves them, not the screen. (This listener is on
// the box from the start, not added later: only then does the browser wait for it before it scrolls.)
function onTouchMove(e) {
  if ((gesture.value === 'swipe' || gesture.value === 'lift') && e.cancelable) e.preventDefault()
}
function onCarClick(e) {
  if (!swallowAt || Date.now() - swallowAt > 1000 || e.detail === 0) return // detail 0: the keyboard, not a finger
  swallowAt = 0
  e.preventDefault()
  e.stopPropagation()
}
function onCarKey(e) {
  if (e.key === 'Enter' && e.target === car.value) viewPage(at.value)
}

// ── Upload: one PDF of the pages, in their order here. The button says what it is doing, each step a moment at least. ──
const LIMIT = MAX_FILE_MB * 1024 * 1024
const busyText = ref('')
let shownAt = 0
let nextText = ''
let textTimer = 0
function say(text) {
  nextText = text
  if (textTimer) return
  const wait = shownAt + 550 - Date.now()
  if (wait > 0) {
    textTimer = setTimeout(() => {
      textTimer = 0
      say(nextText)
    }, wait)
    return
  }
  busyText.value = text
  shownAt = Date.now()
}
function quiet() {
  clearTimeout(textTimer)
  textTimer = 0
  shownAt = 0
  busyText.value = ''
}
const DONE_TEXT = 'Uploaded'
async function upload() {
  if (busy.value || !pages.value.length || pending.value) return
  endGesture()
  error.value = ''
  notice.value = ''
  busy.value = true
  const n = pages.value.length
  const photos = pages.value.map((p) => p.file)
  const title = `Tenancy agreement${props.name ? ` · ${props.name}` : ''}`
  try {
    say('Putting the pages together')
    let blob = await photosToPdf(photos, { title, onPage: (i) => say(`Adding page ${i + 1} of ${n}`) })
    // Too big to upload: made again, each page a smaller picture (the writing stays sharp)
    if (blob.size > LIMIT) blob = await photosToPdf(photos, { title, smaller: true, onPage: (i) => say(`Making page ${i + 1} of ${n} smaller`) })
    if (blob.size > LIMIT) throw new Error(`The PDF is ${mb(blob.size)}, more than the ${MAX_FILE_MB} MB that can be uploaded. Use fewer pages.`)
    const file = new File([blob], agreementFileName({ tenantName: props.name, pages: n, ext: 'pdf', day: new Date() }), { type: 'application/pdf' })
    say('Uploading the PDF')
    await rental.uploadAgreementFiles({
      tenantId: props.tenantId,
      propertyId: props.propertyId,
      rentalId: props.rentalId,
      files: [file],
      onProgress: (done, all) => done >= all && say('Saving it'),
    })
    quiet()
    busyText.value = DONE_TEXT
    await new Promise((r) => setTimeout(r, calm() ? 200 : 700)) // a moment to see it went through
    open.value = false // first: the page goes as it is (the pages are cleared as it closes, see the watch on open)
    busy.value = false
    quiet()
    emit('done', { kind: 'pdf', pages: n })
  } catch (e) {
    busy.value = false
    quiet()
    error.value = e?.message || 'The upload stopped. Check your internet and try again.'
  }
}

// ── While open: the page behind holds still, focus comes back to the button that opened it. While the pages show
// and nothing is open on top of them: Escape goes back, the arrow keys turn the pages, and they have the focus. ──
const pageEl = ref(null)
let held = false
let giveBack = null
let opener = null
function onKey(e) {
  const modals = document.querySelectorAll('[aria-modal="true"]')
  if (!pageShown.value || modals.length !== 1 || modals[0] !== pageEl.value) return // the camera, a viewer… answers
  if (e.key === 'Escape') close()
  else if (lifted.value || e.target?.closest?.('input, textarea')) return
  else if (e.key === 'ArrowLeft') go(at.value - 1)
  else if (e.key === 'ArrowRight') go(at.value + 1)
}
function hold() {
  if (held) return
  held = true
  opener = document.activeElement
  giveBack = holdPage()
  window.addEventListener('keydown', onKey)
}
// The pages show and the camera is not over them (it closed, or they came from the phone): they take the focus
watch(
  () => pageShown.value && !cameraOpen.value && !libraryOpen.value,
  (v) => v && nextTick(() => pageEl.value?.focus({ preventScroll: true })),
)
function release() {
  if (!held) return
  held = false
  window.removeEventListener('keydown', onKey)
  giveBack?.()
  giveBack = null
  opener?.focus?.({ preventScroll: true })
  opener = null
}
watch(open, (v) => (v ? hold() : release()), { immediate: true })
onBeforeUnmount(() => {
  endGesture()
  quiet()
  release()
  window.removeEventListener('keydown', onViewKey, true)
  carWatch?.disconnect()
  clearPages()
})
</script>

<template>
  <div class="contents">
    <!-- Hidden pickers: the phone's photos (several at once) and the phone's own camera app -->
    <input ref="galleryMany" type="file" accept="image/*" multiple class="hidden" data-agreement-gallery-input @change="onPicked" @cancel="onPickCancel" />
    <input ref="cameraApp" type="file" accept="image/*" capture="environment" class="hidden" @change="onPicked" @cancel="onPickCancel" />

    <Teleport to="body">
      <Transition name="au-open">
        <!-- Only once there is a page (opening goes straight to the camera) -->
        <div v-if="pageShown" ref="pageEl" class="au-page fixed inset-0 z-[55]" role="dialog" aria-modal="true" :aria-label="heading" tabindex="-1" data-agreement-upload-page>
          <header class="au-head">
            <button type="button" class="au-back" aria-label="Back" title="Back" :disabled="busy" @click="close"><ArrowLeft class="size-5" /></button>
            <div class="min-w-0 flex-1">
              <h2 class="truncate text-[17px] leading-tight font-semibold text-slate-900">{{ heading }}</h2>
              <p class="mt-0.5 text-xs text-slate-500" data-agreement-page-count>{{ pages.length }} of {{ MAX_PAGES }} pages</p>
            </div>
          </header>

          <div class="au-body" data-agreement-pages>
              <!-- The pages as cards: one in the middle, the ones beside it showing a little. Swipe; hold one to move it. -->
              <div
                ref="car"
                class="au-car"
                :class="{ 'is-swiping': gesture === 'swipe' }"
                tabindex="0"
                role="group"
                aria-roledescription="pages"
                :aria-label="`Page ${at + 1} of ${total}`"
                :aria-describedby="howId"
                @pointerdown="onDown"
                @touchmove="onTouchMove"
                @click.capture="onCarClick"
                @keydown="onCarKey"
                @contextmenu.prevent
              >
                <div class="au-track" :style="trackStyle">
                  <div
                    v-for="{ p, i } in slides"
                    :key="p.id"
                    class="au-slide"
                    :class="slideClass(i)"
                    :style="slideStyle(i)"
                    :data-slide="p.id"
                    :data-agreement-page="i + 1"
                    :aria-hidden="i === at ? undefined : 'true'"
                  >
                    <div class="au-sheet" :style="sheetStyle(i)" @click="onSheet(i)">
                      <img :src="near(i) ? p.url : p.thumb || p.url" alt="" draggable="false" decoding="async" />
                      <!-- Bottom right: which page this is, of how many -->
                      <span class="au-pnum" aria-hidden="true">{{ i + 1 }}<span class="au-pnum-of"> / {{ total }}</span></span>
                      <template v-if="i === at && !lifted && !busy">
                        <!-- Top left: Delete -->
                        <button type="button" class="au-tool au-del" :aria-label="`Delete page ${i + 1}`" title="Delete" data-agreement-delete-page @click.stop="removePage(i)">
                          <X class="size-[1.1rem]" stroke-width="2.5" />
                        </button>
                        <!-- Top right: Edit -->
                        <div class="au-tools">
                          <button type="button" class="au-tool" style="--i: 1" :aria-label="`Edit page ${i + 1}: cut, turn or straighten it`" title="Edit" data-agreement-edit-page @click.stop="editPage(i)">
                            <Crop class="size-[1.15rem]" />
                          </button>
                        </div>
                        <!-- Bottom left: more pages (the camera; the phone's photos are in it too) -->
                        <button v-if="room > 0" type="button" class="au-add" aria-label="Add pages" title="Add pages" data-agreement-add-page @click.stop="takePhotos">
                          <ImagePlus class="size-[1.3rem]" />
                        </button>
                      </template>
                    </div>
                  </div>
                  <div
                    v-for="n in pending"
                    :key="`w${n}`"
                    class="au-slide"
                    :class="{ 'is-on': pages.length + n - 1 === at }"
                    :style="slideStyle(pages.length + n - 1)"
                    aria-label="Reading the photo"
                  >
                    <div class="au-sheet au-wait" :style="sheetStyle(pages.length + n - 1)" @click="onSheet(pages.length + n - 1)"><Loader2 class="size-6 animate-spin" /></div>
                  </div>
                </div>

                <!-- Computers: arrows at the sides -->
                <button v-if="at > 0 && !lifted" type="button" class="au-nav au-nav-l" aria-label="Previous page" @click="go(at - 1)"><ChevronLeft class="size-5" /></button>
                <button v-if="at < total - 1 && !lifted" type="button" class="au-nav au-nav-r" aria-label="Next page" @click="go(at + 1)"><ChevronRight class="size-5" /></button>
              </div>
              <p :id="howId" class="sr-only">Swipe left or right, or use the arrow keys, for the other pages. Hold a page, then move it left or right, to put it in another place.</p>
          </div>

          <footer class="au-foot">
            <p v-if="notice" class="au-note" role="status"><Info class="size-3.5 shrink-0" /> {{ notice }}</p>
            <p v-if="error" class="form-error" role="alert">{{ error }}</p>
            <button
              type="button"
              class="btn-primary au-go"
              :class="busy && 'is-busy'"
              :disabled="!pages.length || pending > 0"
              :aria-busy="busy ? 'true' : undefined"
              data-agreement-upload
              @click="upload"
            >
              <Transition name="au-word" mode="out-in">
                <span v-if="busy" :key="busyText" class="au-word" data-agreement-upload-text>
                  <Check v-if="busyText === DONE_TEXT" class="size-4.5" stroke-width="3" />
                  {{ busyText }}<span v-if="busyText !== DONE_TEXT" class="au-ellipsis" aria-hidden="true"><i /><i /><i /></span>
                </span>
                <span v-else key="idle" class="au-word"><Upload class="size-4.5" /> Upload</span>
              </Transition>
            </button>
            <span class="sr-only" aria-live="polite">{{ busyText }}</span>
          </footer>
        </div>
      </Transition>
    </Teleport>

    <!-- One page on its own (tap it): only the page, from the top of the screen to the bottom, and a back button -->
    <Teleport to="body">
      <Transition name="au-view">
        <div
          v-if="viewed"
          class="au-view fixed inset-0 z-[80]"
          role="dialog"
          aria-modal="true"
          :aria-label="`Page ${viewIndex + 1} of ${pages.length}`"
          data-agreement-page-view
        >
          <div class="au-view-stage">
            <div ref="viewScroll" class="au-view-scroll" tabindex="0" :aria-label="`Page ${viewIndex + 1}: swipe sideways to see all of it`" data-agreement-page-view-scroll>
              <img :key="viewed.url" :src="viewed.url" :alt="`Page ${viewIndex + 1}`" class="au-view-img" draggable="false" @load="onViewImg" />
            </div>
          </div>
          <button type="button" class="au-view-back" aria-label="Back" title="Back" data-agreement-page-view-back @click="closeView"><ArrowLeft class="size-5" /></button>
        </div>
      </Transition>
    </Teleport>

    <CameraCapture
      v-model="cameraOpen"
      original
      multi
      :count="pages.length + pending"
      :thumbs="cameraThumbs"
      title="Pages of the agreement"
      :hint="cameraHint"
      :notice="cameraNotice"
      :library="libraryItems.length > 0"
      library-label="Agreements already uploaded"
      @photo="onCameraPhoto"
      @camera-app="fromCameraApp"
      @gallery="fromCameraFallback"
      @library="openLibrary"
    />
    <AgreementLibrary v-model="libraryOpen" :items="libraryItems" @use="useAgreement" />
    <PhotoEditor v-model="editorOpen" :file="editing?.original ?? null" :edit="editing?.edit ?? null" :check="!editing?.camera" :title="editTitle" done-text="Save page" @done="onEdited" />
  </div>
</template>

<style scoped>
/* ── The page: header, the pages in the middle (as big as fit), the buttons at the bottom ── */
.au-page { display: flex; flex-direction: column; background: var(--color-white); outline: none; }
.au-head {
  display: flex; flex: none; align-items: center; gap: 0.75rem; width: 100%; max-width: 42rem; margin: 0 auto;
  padding: max(0.6rem, env(safe-area-inset-top)) 1rem 0.6rem;
}
.au-back {
  display: grid; width: 2.6rem; height: 2.6rem; flex: none; place-items: center; border-radius: 999px;
  color: var(--color-slate-700); background: var(--color-slate-100); transition: background-color 0.15s ease, transform 0.12s ease;
}
.au-back:hover { background: var(--color-slate-200); }
.au-back:active { transform: scale(0.94); }
.au-back:disabled { opacity: 0.5; }
.au-body { display: flex; min-height: 0; flex: 1 1 auto; flex-direction: column; width: 100%; max-width: 42rem; margin: 0 auto; padding: 0.25rem 1rem 0; }
.au-foot {
  display: flex; flex: none; flex-direction: column; gap: 0.6rem; width: 100%; max-width: 42rem; margin: 0 auto;
  padding: 0.6rem 1rem max(1rem, env(safe-area-inset-bottom));
}

/* Opening and closing: rises and fades in */
.au-open-enter-active, .au-open-leave-active { transition: opacity 0.25s ease, transform 0.35s cubic-bezier(0.22, 1, 0.36, 1); }
.au-open-enter-from, .au-open-leave-to { opacity: 0; transform: translateY(3%); }

/* ── The pages, as cards side by side (sizes and places: cards, slideStyle and sheetStyle in the script) ── */
.au-car {
  position: relative; min-height: 15rem; flex: 1 1 auto; overflow: hidden; border-radius: 1.5rem; background: var(--color-slate-100);
  touch-action: pan-y; -webkit-touch-callout: none; -webkit-user-select: none; user-select: none; outline: none;
}
.au-car:focus-visible { box-shadow: 0 0 0 2px var(--color-brand-500); }
/* The row and each card glide the same way, so a held card stays in the middle while the others move past it */
.au-track { position: relative; height: 100%; transition: transform 0.42s cubic-bezier(0.22, 1, 0.36, 1); will-change: transform; }
.au-slide { position: absolute; top: 0; left: 0; display: grid; height: 100%; place-items: center; transition: transform 0.42s cubic-bezier(0.22, 1, 0.36, 1); }
.au-slide.is-on { z-index: 1; }
.au-sheet {
  position: relative; overflow: hidden; border-radius: 0.9rem; background: #fff; cursor: pointer;
  box-shadow: 0 18px 40px -20px rgb(15 23 42 / 0.55), 0 0 0 1px rgb(15 23 42 / 0.08);
  transition: transform 0.42s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.25s ease, box-shadow 0.2s ease;
}
.is-on .au-sheet { cursor: zoom-in; }
/* While a finger pulls them, the cards follow it at once */
.is-swiping .au-track, .is-swiping .au-sheet { transition: none; }
html.dark .au-sheet { box-shadow: 0 18px 40px -20px rgb(0 0 0 / 0.9), 0 0 0 1px rgb(255 255 255 / 0.12); }
.au-sheet img { display: block; width: 100%; height: 100%; object-fit: contain; background: #fff; pointer-events: none; }
.au-wait { display: grid; place-items: center; color: #94a3b8; }
/* Phones: the cards run from side to side of the screen, between the header and Upload */
@media (max-width: 39.99rem) {
  .au-body { padding: 0; }
  .au-car { border-radius: 0; }
  .au-sheet { border-radius: 0.6rem; }
}
/* Bottom right: which page, of how many (a glass pill) */
.au-pnum {
  position: absolute; right: 0.6rem; bottom: 0.6rem; display: flex; height: 1.85rem; align-items: center; border-radius: 999px;
  padding: 0 0.7rem; font-size: 0.78rem; font-weight: 800; font-variant-numeric: tabular-nums; color: #fff; pointer-events: none;
  background: rgb(15 23 42 / 0.62); -webkit-backdrop-filter: blur(10px) saturate(1.4); backdrop-filter: blur(10px) saturate(1.4);
  box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.18); transform-origin: right bottom;
  transition: transform 0.2s ease, background-color 0.2s ease;
}
.au-pnum-of { white-space: pre; font-weight: 600; color: rgb(255 255 255 / 0.65); }

/* Round glass buttons on the page: Delete (X) top left; Edit top right. They pop in. */
.au-tools { position: absolute; z-index: 2; top: 0.6rem; right: 0.6rem; display: flex; flex-direction: column; gap: 0.5rem; }
.au-tool {
  display: grid; width: 2.6rem; height: 2.6rem; place-items: center; border-radius: 999px; color: #fff;
  background: rgb(15 23 42 / 0.62); -webkit-backdrop-filter: blur(10px) saturate(1.4); backdrop-filter: blur(10px) saturate(1.4);
  box-shadow: 0 8px 18px -8px rgb(0 0 0 / 0.55), inset 0 0 0 1px rgb(255 255 255 / 0.18);
  animation: au-pop 0.42s cubic-bezier(0.34, 1.56, 0.64, 1) backwards; animation-delay: calc(var(--i, 0) * 70ms);
  transition: transform 0.12s ease, background-color 0.15s ease;
}
.au-tool:hover { background: rgb(15 23 42 / 0.8); }
.au-tool:active { transform: scale(0.9); }
.au-tool:focus-visible { outline: 2px solid #5eead4; outline-offset: 2px; }
.au-del { position: absolute; z-index: 2; top: 0.6rem; left: 0.6rem; --i: 0; --from: -12px; }
.au-del:hover, .au-del:active { background: rgb(220 38 38 / 0.92); }
@keyframes au-pop { from { opacity: 0; transform: translateX(var(--from, 12px)) scale(0.5); } }

/* Bottom left: add pages (a round teal icon, the one thing to do next), rising in */
.au-add {
  position: absolute; z-index: 2; left: 0.6rem; bottom: 0.6rem; display: grid; width: 2.85rem; height: 2.85rem; place-items: center;
  border-radius: 999px; color: #fff; background: linear-gradient(140deg, #14b8a6, #0f766e);
  box-shadow: 0 10px 22px -10px rgb(15 118 110 / 0.9), inset 0 0 0 1px rgb(255 255 255 / 0.22);
  animation: au-rise 0.45s cubic-bezier(0.34, 1.56, 0.64, 1) 0.14s backwards;
  transition: transform 0.12s ease, filter 0.15s ease;
}
.au-add:hover { filter: brightness(1.08); }
.au-add:active { transform: scale(0.94); }
.au-add:focus-visible { outline: 2px solid #5eead4; outline-offset: 2px; }
@keyframes au-rise { from { opacity: 0; transform: translateY(10px) scale(0.8); } }

/* Held: the page lifts (a little smaller, a shadow, a ring) and leans toward the finger (sheetStyle) */
.au-slide.is-held { z-index: 2; }
.is-held .au-sheet {
  cursor: grabbing;
  box-shadow: 0 30px 60px -18px rgb(15 23 42 / 0.6), 0 0 0 3px #2dd4bf;
  transition: transform 0.14s ease-out, box-shadow 0.2s ease;
}
.is-held .au-pnum { transform: scale(1.2); background: rgb(13 148 136 / 0.92); }

/* ── One page on its own: the page from the top of the screen to the bottom, and a back button, nothing else.
   Wider than the screen: it scrolls sideways (narrower, on a wide screen: in the middle). ── */
.au-view { background: #0b0f14; outline: none; }
.au-view-stage { position: absolute; inset: 0; }
.au-view-scroll {
  position: absolute; inset: 0; display: flex; overflow-x: auto; overflow-y: hidden; overscroll-behavior: contain;
  touch-action: pan-x; scrollbar-width: none; -webkit-overflow-scrolling: touch; outline: none;
}
.au-view-scroll::-webkit-scrollbar { display: none; }
.au-view-img {
  display: block; flex: none; width: auto; max-width: none; height: 100%; margin: 0 auto; background: #fff;
  -webkit-user-select: none; user-select: none; -webkit-user-drag: none; -webkit-touch-callout: none;
}
.au-view-back {
  position: absolute; z-index: 2; top: max(0.75rem, env(safe-area-inset-top)); left: 0.75rem; display: grid; width: 2.75rem; height: 2.75rem;
  place-items: center; border-radius: 999px; color: #fff; background: rgb(15 23 42 / 0.6);
  -webkit-backdrop-filter: blur(10px) saturate(1.4); backdrop-filter: blur(10px) saturate(1.4);
  box-shadow: 0 8px 18px -8px rgb(0 0 0 / 0.6), inset 0 0 0 1px rgb(255 255 255 / 0.2);
  transition: transform 0.12s ease, background-color 0.15s ease;
}
.au-view-back:hover { background: rgb(15 23 42 / 0.8); }
.au-view-back:active { transform: scale(0.92); }
.au-view-back:focus-visible { outline: 2px solid #5eead4; outline-offset: 2px; }
/* Opening: fades in, the page rising a little */
.au-view-enter-active, .au-view-leave-active { transition: opacity 0.22s ease; }
.au-view-enter-active .au-view-stage, .au-view-leave-active .au-view-stage { transition: transform 0.32s cubic-bezier(0.22, 1, 0.36, 1); }
.au-view-enter-from, .au-view-leave-to { opacity: 0; }
.au-view-enter-from .au-view-stage, .au-view-leave-to .au-view-stage { transform: translateY(14px); }

/* Arrows at the sides, on computers only */
.au-nav {
  position: absolute; z-index: 3; top: 50%; display: none; width: 2.5rem; height: 2.5rem; place-items: center; border-radius: 999px;
  color: var(--color-slate-700); background: var(--color-white); box-shadow: 0 6px 16px -6px rgb(15 23 42 / 0.4); transform: translateY(-50%);
  transition: transform 0.12s ease;
}
.au-nav:active { transform: translateY(-50%) scale(0.92); }
.au-nav-l { left: 0.6rem; }
.au-nav-r { right: 0.6rem; }
@media (hover: hover) and (pointer: fine) { .au-nav { display: grid; } }

.au-note { display: flex; align-items: flex-start; gap: 0.45rem; border-radius: 0.85rem; padding: 0.55rem 0.75rem; font-size: 0.75rem; line-height: 1.45; color: #92400e; background: #fffbeb; box-shadow: inset 0 0 0 1px #fde68a; }
.au-note :deep(svg) { margin-top: 0.1rem; }
html.dark .au-note { color: #fcd34d; background: #000; box-shadow: inset 0 0 0 1px #78350f; }

/* ── Upload: the words of what it is doing slide in, one after the other, with three dots going ── */
.au-go { position: relative; height: 3.25rem; width: 100%; overflow: hidden; border-radius: 1rem; font-size: 0.95rem; font-weight: 600; }
.au-go.is-busy { cursor: progress; }
.au-go.is-busy::after {
  content: ''; position: absolute; inset: 0; pointer-events: none;
  background: linear-gradient(100deg, transparent 30%, rgb(255 255 255 / 0.18) 50%, transparent 70%); background-size: 250% 100%;
  animation: au-sheen 1.6s linear infinite;
}
.au-word { display: inline-flex; align-items: center; gap: 0.5rem; white-space: nowrap; }
.au-word-enter-active, .au-word-leave-active { transition: opacity 0.2s ease, transform 0.24s cubic-bezier(0.22, 1, 0.36, 1); }
.au-word-enter-from { opacity: 0; transform: translateY(80%); }
.au-word-leave-to { opacity: 0; transform: translateY(-80%); }
.au-ellipsis { display: inline-flex; gap: 0.18rem; margin-left: 0.05rem; }
.au-ellipsis i { width: 0.26rem; height: 0.26rem; border-radius: 999px; background: currentColor; animation: au-dot 1s ease-in-out infinite; }
.au-ellipsis i:nth-child(2) { animation-delay: 0.15s; }
.au-ellipsis i:nth-child(3) { animation-delay: 0.3s; }
@keyframes au-dot { 0%, 60%, 100% { opacity: 0.35; transform: translateY(0); } 30% { opacity: 1; transform: translateY(-0.18rem); } }
@keyframes au-sheen { from { background-position: 150% 0; } to { background-position: -100% 0; } }

@media (prefers-reduced-motion: reduce) {
  .au-open-enter-active, .au-open-leave-active, .au-track, .au-slide, .au-sheet, .au-pnum, .au-word-enter-active, .au-word-leave-active { transition: none; }
  .au-view-enter-active, .au-view-leave-active, .au-view-enter-active .au-view-stage, .au-view-leave-active .au-view-stage { transition: none; }
  .au-tool, .au-add, .au-ellipsis i, .au-go.is-busy::after { animation: none; }
}
</style>
