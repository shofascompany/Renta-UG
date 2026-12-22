<script setup>
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { Camera, CameraOff, X, SwitchCamera, Images, Smartphone } from '@lucide/vue'
import { holdPage } from '@/lib/pageScroll'
import { HD_WIDTH, HD_HEIGHT, enhancePixels, frameInPicture, sameInPhoto } from '@/lib/docEnhance'

// "Take a photo" with the device's own camera, live inside Renta: the back camera on phones, the webcam on computers.
// Full screen, with a portrait page frame in the middle. The round button takes what is inside the frame as an HD
// portrait JPEG (1440 × 1920) with the writing made clear (lib/docEnhance.js), handed over as a file ('photo'). It works
// the same in phone browsers, on computers and in the installed app. Unlike <input capture> (which computers and some
// phone browsers ignore, opening the files instead), it never opens the phone's storage.
// No words while it works: Close at the top left, Switch camera at the top right (when there are two; the library icon,
// when asked for, at the far right), the round
// button in the middle at the bottom, the phone's photos at the bottom right ('gallery', an icon). The title and the
// hint are read out to screen readers only.
// No camera, or the camera is blocked: it says so (in words: what to do), with "Try again", and the other ways: on
// phones "Open the camera app" ('camera-app': the phone's own camera app, which needs no camera permission for this
// site), and "Choose a saved photo" ('gallery'). The camera runs only while this is open.
// original: the photo is the camera's own picture, whole (no frame, nothing cut off or cleaned up here: the page is
//           cut out of it afterwards, lib/docPhoto.js); the screen shows all of it. multi: it stays open after each
//           photo (several pages, one after the other). The photos taken pile up at the bottom left as a stack (each
//           one flies into it), with a badge of how many there are (count: the pages so far); tapping the stack is
//           Done. thumbs: pictures of the pages so far (oldest first), shown on the stack; without them, the photos
//           taken here. count includes each photo from the moment it is handed over ('photo': counted there and
//           then, while it is still being read), and drops again if it is not used.
// notice: a message about the last photo (it was not used, and why), shown until the next photo is taken.
// library: a library icon at the top right (libraryLabel: what it opens, for screen readers): the camera closes and
//          'library' is sent (the tenancy agreement: the agreements already uploaded, to start from one of them).
// Colours are literal (not the theme tokens): the camera view is dark in light and dark mode alike.
const open = defineModel({ type: Boolean, default: false })
const props = defineProps({
  title: { type: String, default: 'Take a photo' },
  hint: { type: String, default: 'Fit the page inside the frame, then tap the round button.' },
  original: Boolean,
  multi: Boolean,
  count: { type: Number, default: 0 },
  thumbs: { type: Array, default: null },
  notice: { type: String, default: '' },
  library: Boolean,
  libraryLabel: { type: String, default: 'Library' },
})
const emit = defineEmits(['photo', 'gallery', 'camera-app', 'library'])

const card = ref(null)
const video = ref(null)
const frameEl = ref(null)
const camera = ref('off') // off | starting | on | denied | busy | none
const facing = ref('environment') // environment (back camera) | user (front camera)
const canSwitch = ref(false)
const shooting = ref(false)
const flash = ref(false)
const error = ref('')
const phone = typeof window !== 'undefined' && Boolean(window.matchMedia?.('(pointer: coarse)').matches)
const failed = computed(() => camera.value === 'denied' || camera.value === 'busy' || camera.value === 'none')

let stream = null
let attempt = 0 // stop() makes a camera that is still starting give up (closing quickly never leaves one on)

const isBlocked = (e) => e?.name === 'NotAllowedError' || e?.name === 'SecurityError'
const isBusy = (e) => e?.name === 'NotReadableError' || e?.name === 'AbortError'
const ask = (constraints) => navigator.mediaDevices.getUserMedia({ video: constraints, audio: false })
const hasPicture = (v) => v.readyState >= 2 && v.videoWidth > 2 // a camera that sends nothing shows a 2×2 blank
const reduceMotion = () => window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false

// Full HD first: every word of a page stays readable, and almost every camera can do it. Not much larger: some
// cameras accept a size they can't send and show only a black picture. When the first way sends no picture (or
// is refused), the camera's own normal size is used.
const WAYS = [{ width: { ideal: 1920 }, height: { ideal: 1080 } }, {}]
const FIRST_PICTURE_MS = 5000

// Waits for the camera's first real picture. False when none came in time, or the camera was stopped meanwhile.
async function firstPicture(v, me) {
  for (let waited = 0; waited < FIRST_PICTURE_MS; waited += 100) {
    if (me !== attempt) return false
    if (hasPicture(v)) return true
    await new Promise((r) => setTimeout(r, 100))
  }
  return me === attempt && hasPicture(v)
}

async function start() {
  stop()
  const me = attempt
  error.value = ''
  if (!navigator.mediaDevices?.getUserMedia) {
    camera.value = 'none'
    return
  }
  camera.value = 'starting'
  let failure = null
  for (const [i, size] of WAYS.entries()) {
    const last = i === WAYS.length - 1
    let s
    try {
      s = await ask({ facingMode: { ideal: facing.value }, ...size })
    } catch (e) {
      if (isBlocked(e)) {
        if (me === attempt) camera.value = 'denied'
        return
      }
      failure = e
      continue // this size is refused: the next way
    }
    if (me !== attempt || !open.value) {
      s.getTracks().forEach((t) => t.stop()) // closed meanwhile
      return
    }
    stream = s
    await nextTick()
    const v = video.value
    if (!v) {
      stop()
      return
    }
    v.srcObject = s
    // Not awaited: play() waits for the first picture, forever when none comes. firstPicture() waits instead, with a limit.
    v.play()?.catch?.(() => {}) // a muted inline video is allowed to play; ignore odd browsers
    // The last way is shown even if its picture is slow to come (take() waits for a real picture)
    if (!(await firstPicture(v, me)) && !last) {
      if (me !== attempt) return
      s.getTracks().forEach((t) => t.stop()) // no picture at this size: let it go, try the next way
      stream = null
      v.srcObject = null
      continue
    }
    if (me !== attempt) return
    camera.value = 'on'
    try {
      canSwitch.value = (await navigator.mediaDevices.enumerateDevices()).filter((d) => d.kind === 'videoinput').length > 1
    } catch {
      canSwitch.value = false
    }
    return
  }
  if (me === attempt) camera.value = isBusy(failure) ? 'busy' : 'none'
}

function stop() {
  attempt++
  stream?.getTracks().forEach((t) => t.stop())
  stream = null
  if (video.value) video.value.srcObject = null
  if (camera.value === 'on' || camera.value === 'starting') camera.value = 'off'
}

function switchCamera() {
  facing.value = facing.value === 'environment' ? 'user' : 'environment'
  start()
}

// A sharper still photo from the camera, taken at the same moment (phones and webcams that can, through ImageCapture):
// { bmp, blob } (blob: the camera's own JPEG). Only used when it is the same way round as the live picture; otherwise
// (or when it fails or is slow) null, and the live picture is used. Never stops the photo from being taken.
async function stillPhoto(v) {
  const track = stream?.getVideoTracks?.()[0]
  if (typeof window.ImageCapture !== 'function' || !track || track.readyState !== 'live') return null
  try {
    const blob = await Promise.race([new window.ImageCapture(track).takePhoto(), new Promise((_, no) => setTimeout(() => no(new Error('slow')), 4000))])
    const bmp = await createImageBitmap(blob)
    const sameWay = bmp.height > bmp.width === v.videoHeight > v.videoWidth
    if (sameWay && bmp.width >= v.videoWidth && bmp.height >= v.videoHeight) return { bmp, blob }
    bmp.close?.()
  } catch {
    /* not supported here: the live picture */
  }
  return null
}

// original: the camera's own photo as it is, or else the whole live picture at full size
async function originalPhoto(v, still) {
  if (still?.blob?.size && /^image\/(jpeg|png|webp)$/.test(still.blob.type || 'image/jpeg')) return still.blob
  const canvas = document.createElement('canvas')
  canvas.width = v.videoWidth
  canvas.height = v.videoHeight
  canvas.getContext('2d').drawImage(v, 0, 0, canvas.width, canvas.height)
  const blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.95))
  canvas.width = 0
  canvas.height = 0
  return blob
}

// ── The stack of photos taken (multi): each photo flies into it; the badge counts them; tapping it is Done ──
const stackEl = ref(null)
const slotEl = ref(null) // where the top photo of the stack sits (unturned): where a photo flies to
const shots = ref([]) // photos taken while open: { id, snap (a small picture of it), landed, sent (handed over), instant }
const flyers = ref([]) // photos on their way to the stack: { id, snap, box (where they land) }
const shake = ref(false)
const noticeDone = ref(false) // the notice is about an earlier photo: hidden once the next one is taken
watch(
  () => props.notice,
  () => (noticeDone.value = false),
)
// Why the last photo went wrong (the newest first), or nothing
const warning = computed(() => error.value || (noticeDone.value ? '' : props.notice))
let shotSeq = 0
let wantDone = false // the stack was tapped while a photo was being taken: done once it is handed over

const mark = (id, key) => {
  const s = shots.value.find((x) => x.id === id)
  if (s) s[key] = true
}

// A small picture of what was just taken (the part inside the frame, or all of it), for the stack
function snapshot(v, cut) {
  try {
    const src = cut ?? { sx: 0, sy: 0, sw: v.videoWidth, sh: v.videoHeight }
    const h = 240
    const w = Math.max(1, Math.round((src.sw / src.sh) * h))
    const c = document.createElement('canvas')
    c.width = w
    c.height = h
    c.getContext('2d').drawImage(v, src.sx, src.sy, src.sw, src.sh, 0, 0, w, h)
    const url = c.toDataURL('image/jpeg', 0.78)
    c.width = c.height = 0
    return url
  } catch {
    return ''
  }
}
// Where the picture shows on screen (original: the whole picture, fitted)
function pictureRect(v) {
  const r = v.getBoundingClientRect()
  const k = Math.min(r.width / v.videoWidth, r.height / v.videoHeight)
  const w = v.videoWidth * k
  const h = v.videoHeight * k
  return { left: r.left + (r.width - w) / 2, top: r.top + (r.height - h) / 2, width: w, height: h }
}

// The photo leaves the screen and flies down into the stack
function launch(v, cut) {
  const snap = snapshot(v, cut)
  const shot = { id: ++shotSeq, snap, landed: false, sent: false, instant: false }
  shots.value = [...shots.value.slice(-11), shot]
  const from = cut ? frameEl.value?.getBoundingClientRect() : pictureRect(v)
  const to = slotEl.value?.getBoundingClientRect()
  if (!snap || !from?.width || !to?.width || reduceMotion()) {
    land(shot.id)
    return shot.id
  }
  flyers.value = [...flyers.value, { id: shot.id, snap, box: { left: to.left, top: to.top, width: to.width, height: to.height }, from }]
  nextTick(() => fly(shot.id))
  return shot.id
}
function fly(id) {
  const f = flyers.value.find((x) => x.id === id)
  const el = card.value?.querySelector(`[data-camera-flyer="${id}"]`)
  if (!f || !el?.animate) return land(id, true)
  const { from, box } = f
  const s = Math.max(1, Math.min(from.width / box.width, from.height / box.height))
  const dx = from.left + from.width / 2 - (box.left + box.width / 2)
  const dy = from.top + from.height / 2 - (box.top + box.height / 2)
  const anim = el.animate(
    [
      { transform: `translate(${dx}px, ${dy}px) scale(${s})`, boxShadow: '0 0 0 0 #fff, 0 0 0 0 rgb(0 0 0 / 0)', opacity: 0.96 },
      { transform: `translate(${dx * 0.5}px, ${dy * 0.36}px) scale(${1 + (s - 1) * 0.3}) rotate(-8deg)`, boxShadow: '0 0 0 1px #fff, 0 24px 48px rgb(0 0 0 / 0.5)', opacity: 1, offset: 0.45 },
      { transform: 'translate(0, 0) scale(1) rotate(-3deg)', boxShadow: '0 0 0 2px #fff, 0 6px 16px rgb(0 0 0 / 0.5)', opacity: 1 },
    ],
    { duration: 620, easing: 'cubic-bezier(0.45, 0, 0.15, 1)', fill: 'forwards' },
  )
  anim.onfinish = () => land(id, true)
  anim.oncancel = () => land(id, true)
}
function land(id, flown = false) {
  if (flown) mark(id, 'instant') // it is already where it lands: it shows there at once
  flyers.value = flyers.value.filter((f) => f.id !== id)
  mark(id, 'landed')
  if (flown && !reduceMotion()) {
    stackEl.value?.animate?.([{ transform: 'scale(1)' }, { transform: 'scale(0.9)', offset: 0.35 }, { transform: 'scale(1)' }], { duration: 320, easing: 'ease-out' })
  }
}
function dropShot(id) {
  shots.value = shots.value.filter((s) => s.id !== id)
  flyers.value = flyers.value.filter((f) => f.id !== id)
}

// How many: the pages so far, with a photo counted once it has landed (not before), until it is handed over
const shown = computed(() => {
  let n = props.count
  for (const s of shots.value) {
    if (s.landed && !s.sent) n++
    else if (s.sent && !s.landed) n--
  }
  return Math.max(0, n)
})
// The photos on the stack (the newest on top, three at most)
const cards = computed(() => {
  const sent = shots.value.filter((s) => s.sent) // handed over (landed in the stack or still on the way)
  const waiting = shots.value.filter((s) => s.landed && !s.sent) // in the stack, not handed over yet (the newest)
  const snapCard = (s) => ({ key: `s${s.id}`, url: s.snap, instant: s.instant })
  let list
  if (props.thumbs) {
    // The pages the app has, then the photos it is still reading (the newest ones handed over), then the photo
    // not handed over yet. A photo it could not use drops out (the count goes down). A photo still on its way is
    // not there yet (nor its page, when the app has already read it): those are the newest, at the end.
    const reading = Math.max(0, props.count - props.thumbs.length)
    const flying = sent.filter((s) => !s.landed).length
    const had = [...props.thumbs.map((url, i) => ({ key: `t${i}|${url}`, url, instant: false })), ...(reading ? sent.slice(-reading) : []).map(snapCard)]
    list = [...(flying ? had.slice(0, -flying) : had), ...waiting.map(snapCard)]
  } else {
    // Pages there were before the camera opened: plain sheets under the photos taken here
    const before = Math.max(0, props.count - sent.length)
    const landed = shots.value.filter((s) => s.landed)
    list = [...Array.from({ length: Math.min(before, 3) }, (_, i) => ({ key: `b${i}`, url: '', instant: false })), ...landed.map(snapCard)]
  }
  return list.slice(-3)
})
// Each photo a little turned, the ones under it a little darker
const DEPTH = [
  { t: 'rotate(-3deg)', shade: 0 },
  { t: 'translate(7px, 2px) rotate(8deg)', shade: 0.2 },
  { t: 'translate(-7px, 3px) rotate(-11deg)', shade: 0.36 },
]
const cardStyle = (i) => {
  const d = DEPTH[Math.min(DEPTH.length - 1, cards.value.length - 1 - i)]
  return { '--t': d.t, '--shade': d.shade }
}
const stackLabel = computed(() => `Done: ${shown.value} ${shown.value === 1 ? 'photo' : 'photos'}`)

function done() {
  if (shooting.value) wantDone = true
  else open.value = false
}
// Tapped before the camera sends a picture: the round button shakes (no words)
function nudge() {
  shake.value = false
  nextTick(() => {
    shake.value = true
    setTimeout(() => (shake.value = false), 450)
  })
}

// The photo: what is inside the page frame, turned upright into an HD page (1440 × 1920) with clear writing
// (lib/docEnhance.js: white paper, dark ink, sharp letters)
async function take() {
  const v = video.value
  if (camera.value !== 'on' || shooting.value || !v) return
  if (!hasPicture(v)) return nudge() // never a blank photo
  const box = card.value?.getBoundingClientRect()
  const f = frameEl.value?.getBoundingClientRect()
  if (!props.original && (!box?.width || !f?.width)) return
  const picW = v.videoWidth
  const picH = v.videoHeight
  const cut = props.original ? null : frameInPicture({ picW, picH, boxW: box.width, boxH: box.height, frame: { x: f.left - box.left, y: f.top - box.top, w: f.width, h: f.height } })
  shooting.value = true
  error.value = ''
  noticeDone.value = true
  flash.value = true
  setTimeout(() => (flash.value = false), 160)
  const shotId = props.multi ? launch(v, cut) : 0
  let still = null
  try {
    let blob
    if (props.original) {
      // The whole photo, unchanged
      still = await stillPhoto(v)
      if (!open.value) return // closed while the photo was being taken
      blob = await originalPhoto(v, still)
    } else {
      still = await stillPhoto(v)
      if (!open.value) return // closed while the photo was being taken
      const src = still?.bmp ?? v
      const part = still ? sameInPhoto(cut, { picW, picH, photoW: still.bmp.width, photoH: still.bmp.height }) : cut
      const canvas = document.createElement('canvas')
      canvas.width = HD_WIDTH
      canvas.height = HD_HEIGHT
      const ctx = canvas.getContext('2d', { willReadFrequently: true })
      ctx.imageSmoothingEnabled = true
      ctx.imageSmoothingQuality = 'high'
      ctx.drawImage(src, part.sx, part.sy, part.sw, part.sh, 0, 0, HD_WIDTH, HD_HEIGHT)
      await new Promise((r) => requestAnimationFrame(() => setTimeout(r, 0))) // the flash shows first
      const pixels = ctx.getImageData(0, 0, HD_WIDTH, HD_HEIGHT)
      enhancePixels(pixels.data, HD_WIDTH, HD_HEIGHT)
      ctx.putImageData(pixels, 0, 0)
      blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.92))
    }
    if (!blob) throw new Error('no picture')
    const type = blob.type || 'image/jpeg'
    const ext = type === 'image/png' ? 'png' : type === 'image/webp' ? 'webp' : 'jpg'
    const stamp = new Date().toISOString().slice(0, 19).replace(/[T:]/g, '-')
    const file = new File([blob], `Photo ${stamp}.${ext}`, { type, lastModified: Date.now() })
    navigator.vibrate?.(30)
    if (shotId) mark(shotId, 'sent') // with the count going up below: the badge stays the same
    if (!props.multi) open.value = false // the camera stops (several pages: it stays on for the next one)
    emit('photo', file)
  } catch {
    if (shotId) dropShot(shotId)
    error.value = 'The photo could not be taken. Please try again.'
  } finally {
    still?.bmp?.close?.()
    shooting.value = false
    if (wantDone) {
      wantDone = false
      open.value = false
    }
  }
}

// Another way to get the photo. Sent straight from the tap, so the page may open the camera app or the photos.
function other(kind) {
  open.value = false
  emit(kind)
}

// While open: Escape closes this only (not a sheet behind it); the page behind doesn't scroll; focus goes back to
// the button that opened it.
function onKey(e) {
  if (e.key !== 'Escape') return
  e.stopPropagation()
  open.value = false
}
let held = false
let opener = null
let giveBack = null
function hold() {
  if (held) return
  held = true
  opener = document.activeElement
  giveBack = holdPage()
  window.addEventListener('keydown', onKey, true)
  nextTick(() => card.value?.focus({ preventScroll: true }))
}
function release() {
  if (!held) return
  held = false
  window.removeEventListener('keydown', onKey, true)
  giveBack?.()
  giveBack = null
  opener?.focus?.({ preventScroll: true })
  opener = null
}

watch(
  open,
  (v) => {
    shots.value = []
    flyers.value = []
    wantDone = false
    noticeDone.value = false
    if (v) {
      facing.value = 'environment' // documents: the back camera first
      hold()
      start()
    } else {
      stop()
      release()
    }
  },
  { immediate: true },
)
onBeforeUnmount(() => {
  stop()
  release()
})
</script>

<template>
  <Teleport to="body">
    <Transition name="cam">
      <!-- The whole screen, on phones and computers: the live camera behind, the page frame in the middle -->
      <div v-if="open" ref="card" class="cam fixed inset-0 z-[60]" role="dialog" aria-modal="true" :aria-label="title" tabindex="-1" data-camera>
        <video
          ref="video"
          class="feed"
          :class="[camera === 'on' ? 'opacity-100' : 'opacity-0', facing === 'user' && 'mirror', original && 'feed-whole']"
          playsinline
          muted
        />
        <div class="shade shade-top" aria-hidden="true" />
        <div class="shade shade-bottom" aria-hidden="true" />

        <div class="layout">
          <!-- Close on the left; on the right the other camera and (library) the library, at the far right: icons only -->
          <header class="head">
            <button type="button" class="round" aria-label="Close the camera" data-camera-close @click="open = false"><X class="size-5" /></button>
            <div class="head-r">
              <Transition name="pop">
                <button v-if="camera === 'on' && canSwitch" type="button" class="round" aria-label="Switch camera" :disabled="shooting" data-camera-switch @click="switchCamera">
                  <SwitchCamera class="size-5" />
                </button>
              </Transition>
              <button v-if="library" type="button" class="round lib" :aria-label="libraryLabel" :title="libraryLabel" :disabled="shooting" data-camera-library @click="other('library')">
                <!-- A library: two books standing and one leaning -->
                <svg viewBox="0 0 24 24" class="size-[1.3rem]" fill="none" stroke="currentColor" stroke-width="2.25" stroke-linecap="round" aria-hidden="true">
                  <path d="M5 4v16" />
                  <path d="M10 4v16" />
                  <path d="m14.6 4.6 5.1 14.8" />
                </svg>
              </button>
            </div>
          </header>

          <div class="stage">
            <!-- What is inside this frame is the photo (portrait, the shape of a page). Outside it is dimmed. -->
            <!-- original: the whole picture is the photo (no frame) -->
            <div v-if="camera === 'on' && original" class="whole" aria-hidden="true">
              <div v-if="flash" class="flash" />
            </div>
            <div v-else-if="camera === 'on'" ref="frameEl" class="frame" aria-hidden="true">
              <i class="c tl" /><i class="c tr" /><i class="c bl" /><i class="c br" />
              <div v-if="flash" class="flash" />
            </div>
            <div v-else-if="failed" class="state">
              <template v-if="camera === 'denied'">
                <CameraOff class="size-9" />
                <p class="font-semibold">Camera blocked</p>
                <p class="muted max-w-[17rem] text-sm">Allow the camera for this site in your browser settings, then tap Try again.</p>
              </template>
              <template v-else-if="camera === 'busy'">
                <CameraOff class="size-9" />
                <p class="font-semibold">The camera is busy</p>
                <p class="muted max-w-[17rem] text-sm">Another app is using it. Close that app, then tap Try again.</p>
              </template>
              <template v-else>
                <CameraOff class="size-9" />
                <p class="font-semibold">No camera found</p>
                <p class="muted max-w-[17rem] text-sm">Renta couldn't find a camera it can use on this device.</p>
              </template>
              <button type="button" class="chip mt-2" @click="start">Try again</button>
            </div>
            <!-- Starting: a camera in a turning ring, no words -->
            <span v-else class="starting" role="status" aria-label="Starting the camera" data-camera-starting><Camera class="size-7" /></span>
          </div>

          <footer class="foot">
            <!-- For screen readers: what to do (nothing is written on the screen) -->
            <p class="sr-only" aria-live="polite">{{ camera === 'on' ? hint : '' }}</p>
            <!-- Only when something went wrong with a photo: why -->
            <Transition name="warn">
              <p v-if="camera === 'on' && warning" class="warn" role="alert" data-camera-hint>{{ warning }}</p>
            </Transition>

            <!-- The camera is on: the photos taken, the round button, the phone's photos -->
            <div v-if="camera === 'on'" class="controls">
              <div class="cell">
                <button
                  v-if="multi"
                  ref="stackEl"
                  type="button"
                  class="stack"
                  :class="!cards.length && 'stack-empty'"
                  :aria-label="stackLabel"
                  :aria-hidden="cards.length ? undefined : 'true'"
                  :tabindex="cards.length ? undefined : -1"
                  data-camera-done
                  @click="done"
                >
                  <span ref="slotEl" class="card-slot" aria-hidden="true" />
                  <TransitionGroup name="card">
                    <span
                      v-for="(c, i) in cards"
                      :key="c.key"
                      class="card"
                      :class="!c.url && 'paper'"
                      :style="cardStyle(i)"
                      :data-instant="c.instant || undefined"
                      data-camera-card
                    >
                      <img v-if="c.url" :src="c.url" alt="" draggable="false" />
                    </span>
                  </TransitionGroup>
                  <span v-if="cards.length && shown" :key="shown" class="badge" aria-hidden="true" data-camera-count><b>{{ shown }}</b></span>
                </button>
              </div>
              <button type="button" class="shutter" :class="shake && 'shake'" aria-label="Take the photo" data-camera-shutter @click="take"><span /></button>
              <div class="cell">
                <button type="button" class="round round-lg gallery" aria-label="Choose photos from the phone" :disabled="shooting" data-camera-gallery @click="other('gallery')">
                  <Images class="size-[1.4rem]" />
                </button>
              </div>
            </div>
            <!-- It can't be used: the other ways -->
            <div v-else-if="failed" class="ways">
              <button v-if="phone" type="button" class="ghost" @click="other('camera-app')"><Smartphone class="size-4.5" /> Open the camera app</button>
              <button type="button" class="ghost" @click="other('gallery')"><Images class="size-4.5" /> Choose a saved photo</button>
            </div>
          </footer>
        </div>

        <!-- A photo on its way into the stack -->
        <span
          v-for="f in flyers"
          :key="f.id"
          class="flyer"
          :style="{ left: `${f.box.left}px`, top: `${f.box.top}px`, width: `${f.box.width}px`, height: `${f.box.height}px` }"
          :data-camera-flyer="f.id"
          aria-hidden="true"
        >
          <img :src="f.snap" alt="" draggable="false" />
        </span>
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped>
/* The whole screen on every device. Colours are literal: the camera view is dark in light and dark mode alike. */
.cam {
  --ease: cubic-bezier(0.22, 1, 0.36, 1);
  --spring: cubic-bezier(0.34, 1.56, 0.64, 1);
  overflow: hidden;
  color: #fff;
  background: #000;
  outline: none;
}
/* The live picture fills the screen (cut to fit, like the phone's own camera). main.css gives every video
   "height: auto", so the size is set here. */
.feed {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  max-width: none;
  object-fit: cover;
  transition: opacity 0.25s ease;
}
.mirror { transform: scaleX(-1); } /* the front camera shows like a mirror; the photo itself is not flipped */
.feed-whole { object-fit: contain; } /* original: the whole picture shows, as it is saved */
.whole { position: absolute; inset: 0; pointer-events: none; }
.whole .flash { border-radius: 0; }
.shade { position: absolute; left: 0; right: 0; pointer-events: none; z-index: 1; }
.shade-top { top: 0; height: 7rem; background: linear-gradient(rgb(0 0 0 / 0.5), transparent); }
.shade-bottom { bottom: 0; height: 12rem; background: linear-gradient(transparent, rgb(0 0 0 / 0.65)); }

.layout {
  position: relative;
  z-index: 2;
  display: flex;
  height: 100%;
  flex-direction: column;
  padding: max(0.5rem, env(safe-area-inset-top)) 1rem max(1rem, env(safe-area-inset-bottom));
}
.head { position: relative; z-index: 3; display: flex; flex: none; align-items: center; justify-content: space-between; height: 3.5rem; }
.head-r { display: flex; align-items: center; gap: 0.6rem; }
/* The library: the same glass, a touch brighter, so it reads as a place to go */
.lib { background: linear-gradient(150deg, rgb(255 255 255 / 0.22), rgb(255 255 255 / 0.08)); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.3), 0 6px 18px rgb(0 0 0 / 0.35); }
.lib:hover { background: linear-gradient(150deg, rgb(255 255 255 / 0.3), rgb(255 255 255 / 0.12)); }

/* Round glass buttons (Close, Switch camera, the phone's photos) */
.round {
  display: grid; place-items: center; width: 2.75rem; height: 2.75rem; flex: none; border-radius: 999px;
  color: #fff; background: rgb(0 0 0 / 0.38); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.2);
  -webkit-backdrop-filter: blur(10px); backdrop-filter: blur(10px);
  -webkit-tap-highlight-color: transparent;
  transition: background-color 0.15s ease, transform 0.15s var(--ease), opacity 0.15s ease;
}
.round:hover { background: rgb(0 0 0 / 0.55); }
.round:active { transform: scale(0.9); }
.round:disabled { opacity: 0.5; }
.round-lg { width: 3.25rem; height: 3.25rem; }
.gallery { background: linear-gradient(150deg, rgb(255 255 255 / 0.2), rgb(255 255 255 / 0.06)); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.28), 0 6px 18px rgb(0 0 0 / 0.35); }
.gallery:hover { background: linear-gradient(150deg, rgb(255 255 255 / 0.28), rgb(255 255 255 / 0.1)); }

/* The middle of the screen: the page frame, as big as fits, always portrait (3:4) */
.stage {
  position: relative;
  display: grid;
  min-height: 0;
  flex: 1 1 auto;
  place-items: center;
  padding: 0.75rem 0;
  container-type: size;
}
.frame {
  position: relative;
  width: min(100cqw - 0.5rem, (100cqh - 1.5rem) * 0.75);
  aspect-ratio: 3 / 4;
  border-radius: 1.1rem;
  box-shadow: 0 0 0 200vmax rgb(0 0 0 / 0.42), inset 0 0 0 1px rgb(255 255 255 / 0.35);
}
/* Corners of the frame */
.c { position: absolute; width: 2.1rem; height: 2.1rem; border-color: #5eead4; border-style: solid; border-width: 0; }
.c.tl { top: -2px; left: -2px; border-top-width: 4px; border-left-width: 4px; border-top-left-radius: 1.1rem; }
.c.tr { top: -2px; right: -2px; border-top-width: 4px; border-right-width: 4px; border-top-right-radius: 1.1rem; }
.c.bl { bottom: -2px; left: -2px; border-bottom-width: 4px; border-left-width: 4px; border-bottom-left-radius: 1.1rem; }
.c.br { bottom: -2px; right: -2px; border-bottom-width: 4px; border-right-width: 4px; border-bottom-right-radius: 1.1rem; }
.flash { position: absolute; inset: 0; border-radius: inherit; background: #fff; animation: flash 0.16s ease-out forwards; pointer-events: none; }
@keyframes flash { from { opacity: 0.85; } to { opacity: 0; } }
.state {
  display: flex; max-width: 22rem; flex-direction: column; align-items: center; gap: 0.5rem; padding: 1.5rem;
  text-align: center; color: rgb(255 255 255 / 0.92);
}
.muted { color: rgb(255 255 255 / 0.68); }
.chip {
  display: inline-flex; align-items: center; gap: 0.4rem; min-height: 2.5rem; padding: 0 1.1rem; border-radius: 999px;
  font-size: 0.85rem; font-weight: 600; color: #fff; background: rgb(255 255 255 / 0.14);
}
/* Starting: the camera inside a turning ring */
.starting { position: relative; display: grid; place-items: center; width: 4.5rem; height: 4.5rem; border-radius: 999px; color: rgb(255 255 255 / 0.9); background: rgb(255 255 255 / 0.06); }
.starting::before {
  content: ''; position: absolute; inset: -3px; border-radius: inherit; padding: 3px;
  background: conic-gradient(from 0deg, transparent 0 55%, #5eead4 85%, transparent 100%);
  -webkit-mask: linear-gradient(#000 0 0) content-box exclude, linear-gradient(#000 0 0);
  mask: linear-gradient(#000 0 0) content-box exclude, linear-gradient(#000 0 0);
  animation: turn 1s linear infinite;
}
@keyframes turn { to { transform: rotate(360deg); } }

.foot { position: relative; z-index: 3; flex: none; width: 100%; max-width: 30rem; margin: 0 auto; }
/* Something went wrong with the last photo: why, above the buttons (they don't move) */
.warn {
  position: absolute; left: 50%; bottom: calc(100% + 0.6rem); width: max-content; max-width: calc(100% - 1rem);
  transform: translateX(-50%); border-radius: 0.9rem; padding: 0.5rem 0.85rem; text-align: center;
  font-size: 0.8rem; font-weight: 600; line-height: 1.35; color: #fde68a;
  background: rgb(0 0 0 / 0.6); box-shadow: inset 0 0 0 1px rgb(253 230 138 / 0.25);
  -webkit-backdrop-filter: blur(10px); backdrop-filter: blur(10px);
}
.warn-enter-active, .warn-leave-active { transition: opacity 0.25s ease, transform 0.3s var(--ease); }
.warn-enter-from, .warn-leave-to { opacity: 0; transform: translate(-50%, 0.4rem); }

/* The photos taken on the left, the round button in the middle, the phone's photos on the right */
.controls { display: grid; grid-template-columns: 1fr auto 1fr; align-items: center; margin-top: 0.75rem; }
.cell { display: grid; place-items: center; }
.shutter {
  display: grid; place-items: center; width: 4.75rem; height: 4.75rem; border-radius: 999px;
  box-shadow: inset 0 0 0 4px #fff, 0 6px 20px rgb(0 0 0 / 0.45); transition: opacity 0.15s ease;
  -webkit-tap-highlight-color: transparent;
}
.shutter span { width: 3.6rem; height: 3.6rem; border-radius: 999px; background: #fff; transition: transform 0.12s ease; }
.shutter:active span { transform: scale(0.88); }
.shutter.shake { animation: shake 0.42s ease; }
@keyframes shake { 20% { transform: translateX(-6px); } 40% { transform: translateX(5px); } 60% { transform: translateX(-4px); } 80% { transform: translateX(2px); } }

/* The stack: the photos taken, a little turned, the newest on top; tapping it is Done */
.stack {
  position: relative; display: block; width: 3.75rem; height: 3.75rem; border-radius: 1rem;
  -webkit-tap-highlight-color: transparent; transition: transform 0.15s var(--ease);
}
.stack:active { transform: scale(0.92); }
.stack-empty { visibility: hidden; pointer-events: none; }
.card-slot, .card { position: absolute; left: 50%; top: 50%; width: 2.55rem; height: 3.4rem; margin: -1.7rem 0 0 -1.275rem; }
.card-slot { visibility: hidden; }
.card {
  overflow: hidden; border-radius: 0.45rem; background: #fff;
  box-shadow: 0 0 0 2px #fff, 0 6px 16px rgb(0 0 0 / 0.5);
  transform: var(--t);
  transition: transform 0.4s var(--ease);
}
.card img { display: block; width: 100%; height: 100%; object-fit: cover; pointer-events: none; user-select: none; -webkit-user-drag: none; }
.card::after { content: ''; position: absolute; inset: 0; background: #000; opacity: var(--shade, 0); transition: opacity 0.4s ease; pointer-events: none; }
/* A page there was before the camera opened, with no picture: a sheet with lines */
.paper { background: #fff repeating-linear-gradient(#fff 0 0.42rem, #cbd5e1 0.42rem calc(0.42rem + 1px)) 0.35rem 0.45rem / calc(100% - 0.7rem) calc(100% - 0.9rem) no-repeat; }
/* A card coming in (a page's own picture taking the place of the photo, or one coming up from under the stack): it
   fades in, growing a little. A photo that flew in is already there (data-instant). */
.card-enter-active { transition: opacity 0.3s ease, transform 0.4s var(--spring); }
.card-enter-from { opacity: 0; transform: var(--t) scale(0.86); }
.card-enter-from[data-instant] { opacity: 1; transform: var(--t); }
.card-leave-active { transition: opacity 0.3s ease; }
.card-leave-to { opacity: 0; }
/* How many: a badge on the corner that pops, the number rolling in */
.badge {
  position: absolute; top: -0.2rem; right: -0.25rem; z-index: 2; display: grid; place-items: center;
  min-width: 1.55rem; height: 1.55rem; padding: 0 0.4rem; overflow: hidden; border-radius: 999px;
  font-size: 0.8rem; font-weight: 800; font-variant-numeric: tabular-nums; line-height: 1; color: #fff;
  background: linear-gradient(140deg, #2dd4bf, #0f766e);
  box-shadow: 0 0 0 2px rgb(0 0 0 / 0.45), 0 4px 12px rgb(0 0 0 / 0.5);
  animation: badge-pop 0.55s var(--spring) both;
}
.badge b { display: block; animation: num-in 0.4s 0.08s var(--ease) both; }
@keyframes badge-pop { 0% { transform: scale(0.3); opacity: 0; } 45% { transform: scale(1.3); opacity: 1; } 70% { transform: scale(0.92); } 100% { transform: scale(1); } }
@keyframes num-in { from { transform: translateY(85%); opacity: 0; } }
/* A photo on its way into the stack (it lands where the top photo sits; moved there by script) */
.flyer {
  position: fixed; z-index: 5; overflow: hidden; border-radius: 0.45rem; background: #fff; pointer-events: none;
  box-shadow: 0 0 0 2px #fff, 0 6px 16px rgb(0 0 0 / 0.5); transform: rotate(-3deg);
}
.flyer img { display: block; width: 100%; height: 100%; object-fit: cover; }

.pop-enter-active, .pop-leave-active { transition: opacity 0.2s ease, transform 0.3s var(--spring); }
.pop-enter-from, .pop-leave-to { opacity: 0; transform: scale(0.6); }

.ways { display: grid; gap: 0.6rem; margin-top: 0.75rem; }
.ghost {
  display: inline-flex; align-items: center; justify-content: center; gap: 0.5rem; width: 100%; height: 3.1rem;
  border-radius: 1rem; font-size: 0.92rem; font-weight: 600; color: #fff;
  background: rgb(255 255 255 / 0.1); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.16);
  transition: background-color 0.15s ease, transform 0.1s ease;
}
.ghost:hover { background: rgb(255 255 255 / 0.16); }
.ghost:active { transform: scale(0.98); }
.round:focus-visible, .chip:focus-visible, .shutter:focus-visible, .stack:focus-visible, .ghost:focus-visible { outline: 2px solid #5eead4; outline-offset: 3px; }

/* Opening and closing: fades in, the controls rise a little */
.cam-enter-active,
.cam-leave-active { transition: opacity 0.25s ease; }
.cam-enter-active .layout,
.cam-leave-active .layout { transition: transform 0.4s var(--ease); }
.cam-enter-from,
.cam-leave-to { opacity: 0; }
.cam-enter-from .layout,
.cam-leave-to .layout { transform: translateY(3%); }
@media (prefers-reduced-motion: reduce) {
  .cam-enter-active .layout,
  .cam-leave-active .layout { transition: none; }
  .flash { animation: none; opacity: 0; }
  .starting::before { animation-duration: 3s; }
  .badge, .badge b, .shutter.shake { animation: none; }
  .card, .card::after, .card-enter-active, .card-leave-active, .warn-enter-active, .warn-leave-active { transition: none; }
}
</style>
