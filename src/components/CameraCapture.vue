<script setup>
import { nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { Camera, CameraOff, X, SwitchCamera, Images, Smartphone } from '@lucide/vue'
import { holdPage } from '@/lib/pageScroll'
import { HD_WIDTH, HD_HEIGHT, enhancePixels, frameInPicture, sameInPhoto } from '@/lib/docEnhance'

// "Take a photo" with the device's own camera, live inside Renta: the back camera on phones, the webcam on computers.
// Full screen, with a portrait page frame in the middle. The round button takes what is inside the frame as an HD
// portrait JPEG (1440 × 1920) with the writing made clear (lib/docEnhance.js), handed over as a file ('photo'). It works
// the same in phone browsers, on computers and in the installed app. Unlike <input capture> (which computers and some
// phone browsers ignore, opening the files instead), it never opens the phone's storage.
// No camera, or the camera is blocked: it says so, with "Try again", and the other ways: on phones "Open the camera
// app" ('camera-app': the phone's own camera app, which needs no camera permission for this site), and "Choose a saved
// photo" ('gallery'). The camera runs only while this is open.
// Colours are literal (not the theme tokens): the camera view is dark in light and dark mode alike.
const open = defineModel({ type: Boolean, default: false })
defineProps({
  title: { type: String, default: 'Take a photo' },
  hint: { type: String, default: 'Fit the page inside the frame, then tap the round button.' },
})
const emit = defineEmits(['photo', 'gallery', 'camera-app'])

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

let stream = null
let attempt = 0 // stop() makes a camera that is still starting give up (closing quickly never leaves one on)

const isBlocked = (e) => e?.name === 'NotAllowedError' || e?.name === 'SecurityError'
const isBusy = (e) => e?.name === 'NotReadableError' || e?.name === 'AbortError'
const ask = (constraints) => navigator.mediaDevices.getUserMedia({ video: constraints, audio: false })
const hasPicture = (v) => v.readyState >= 2 && v.videoWidth > 2 // a camera that sends nothing shows a 2×2 blank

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
  let failed = null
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
      failed = e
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
  if (me === attempt) camera.value = isBusy(failed) ? 'busy' : 'none'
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

// A sharper still photo from the camera, taken at the same moment (phones and webcams that can, through ImageCapture).
// Only used when it is the same way round as the live picture; otherwise (or when it fails or is slow) null, and the
// live picture is used. Never stops the photo from being taken.
async function stillPhoto(v) {
  const track = stream?.getVideoTracks?.()[0]
  if (typeof window.ImageCapture !== 'function' || !track || track.readyState !== 'live') return null
  try {
    const blob = await Promise.race([new window.ImageCapture(track).takePhoto(), new Promise((_, no) => setTimeout(() => no(new Error('slow')), 4000))])
    const bmp = await createImageBitmap(blob)
    const sameWay = bmp.height > bmp.width === v.videoHeight > v.videoWidth
    if (sameWay && bmp.width >= v.videoWidth && bmp.height >= v.videoHeight) return bmp
    bmp.close?.()
  } catch {
    /* not supported here: the live picture */
  }
  return null
}

// The photo: what is inside the page frame, turned upright into an HD page (1440 × 1920) with clear writing
// (lib/docEnhance.js: white paper, dark ink, sharp letters)
async function take() {
  const v = video.value
  if (camera.value !== 'on' || shooting.value || !v) return
  if (!hasPicture(v)) {
    error.value = 'The camera is still starting. Tap the round button again in a moment.' // never a blank photo
    return
  }
  const box = card.value?.getBoundingClientRect()
  const f = frameEl.value?.getBoundingClientRect()
  if (!box?.width || !f?.width) return
  shooting.value = true
  error.value = ''
  flash.value = true
  setTimeout(() => (flash.value = false), 160)
  let still = null
  try {
    const picW = v.videoWidth
    const picH = v.videoHeight
    const cut = frameInPicture({ picW, picH, boxW: box.width, boxH: box.height, frame: { x: f.left - box.left, y: f.top - box.top, w: f.width, h: f.height } })
    still = await stillPhoto(v)
    if (!open.value) return // closed while the photo was being taken
    const src = still ?? v
    const part = still ? sameInPhoto(cut, { picW, picH, photoW: still.width, photoH: still.height }) : cut
    const canvas = document.createElement('canvas')
    canvas.width = HD_WIDTH
    canvas.height = HD_HEIGHT
    const ctx = canvas.getContext('2d', { willReadFrequently: true })
    ctx.imageSmoothingEnabled = true
    ctx.imageSmoothingQuality = 'high'
    ctx.drawImage(src, part.sx, part.sy, part.sw, part.sh, 0, 0, HD_WIDTH, HD_HEIGHT)
    await new Promise((r) => requestAnimationFrame(() => setTimeout(r, 0))) // "Making it clear…" shows first
    const pixels = ctx.getImageData(0, 0, HD_WIDTH, HD_HEIGHT)
    enhancePixels(pixels.data, HD_WIDTH, HD_HEIGHT)
    ctx.putImageData(pixels, 0, 0)
    const blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.92))
    if (!blob) throw new Error('no picture')
    const stamp = new Date().toISOString().slice(0, 19).replace(/[T:]/g, '-')
    const file = new File([blob], `Photo ${stamp}.jpg`, { type: 'image/jpeg', lastModified: Date.now() })
    navigator.vibrate?.(30)
    open.value = false // the camera stops
    emit('photo', file)
  } catch {
    error.value = 'The photo could not be taken. Please try again.'
  } finally {
    still?.close?.()
    shooting.value = false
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
      <div v-if="open" ref="card" class="cam fixed inset-0 z-[60]" role="dialog" aria-modal="true" :aria-label="title" tabindex="-1">
        <video
          ref="video"
          class="feed"
          :class="[camera === 'on' ? 'opacity-100' : 'opacity-0', facing === 'user' && 'mirror']"
          playsinline
          muted
        />
        <div class="shade shade-top" aria-hidden="true" />
        <div class="shade shade-bottom" aria-hidden="true" />

        <div class="layout">
          <header class="head">
            <span class="head-ico"><Camera class="size-4.5" /></span>
            <h2 class="min-w-0 flex-1 truncate text-[15px] font-semibold">{{ title }}</h2>
            <button type="button" class="close" aria-label="Close the camera" @click="open = false"><X class="size-5" /></button>
          </header>

          <div class="stage">
            <!-- What is inside this frame is the photo (portrait, the shape of a page). Outside it is dimmed. -->
            <div v-if="camera === 'on'" ref="frameEl" class="frame" aria-hidden="true">
              <i class="c tl" /><i class="c tr" /><i class="c bl" /><i class="c br" />
              <div v-if="flash" class="flash" />
              <div v-if="shooting" class="working"><span class="spin" /> Making it clear…</div>
            </div>
            <div v-else class="state">
              <template v-if="camera === 'denied'">
                <CameraOff class="size-9" />
                <p class="font-semibold">Camera blocked</p>
                <p class="muted max-w-[17rem] text-sm">Allow the camera for this site in your browser settings, then tap Try again.</p>
                <button type="button" class="chip mt-2" @click="start">Try again</button>
              </template>
              <template v-else-if="camera === 'busy'">
                <CameraOff class="size-9" />
                <p class="font-semibold">The camera is busy</p>
                <p class="muted max-w-[17rem] text-sm">Another app is using it. Close that app, then tap Try again.</p>
                <button type="button" class="chip mt-2" @click="start">Try again</button>
              </template>
              <template v-else-if="camera === 'none'">
                <CameraOff class="size-9" />
                <p class="font-semibold">No camera found</p>
                <p class="muted max-w-[17rem] text-sm">Renta couldn't find a camera it can use on this device.</p>
                <button type="button" class="chip mt-2" @click="start">Try again</button>
              </template>
              <template v-else>
                <Camera class="size-9 animate-pulse" />
                <p class="font-semibold">Starting the camera…</p>
              </template>
            </div>
          </div>

          <footer class="foot">
            <p class="hint" :class="error && 'warn'" role="status">{{ error || (camera === 'on' ? hint : '') }}</p>

            <!-- The camera is on: take the picture (and switch to the other camera, when there is one) -->
            <div v-if="camera === 'on'" class="controls">
              <span class="hd-tag" aria-hidden="true">HD</span>
              <button type="button" class="shutter" :disabled="shooting" :data-busy="shooting" aria-label="Take the photo" @click="take"><span /></button>
              <button v-if="canSwitch" type="button" class="side" aria-label="Switch camera" title="Switch camera" :disabled="shooting" @click="switchCamera">
                <SwitchCamera class="size-5" />
              </button>
            </div>
            <!-- It can't be used: the other ways -->
            <div v-else-if="camera === 'denied' || camera === 'busy' || camera === 'none'" class="ways">
              <button v-if="phone" type="button" class="ghost" @click="other('camera-app')"><Smartphone class="size-4.5" /> Open the camera app</button>
              <button type="button" class="ghost" @click="other('gallery')"><Images class="size-4.5" /> Choose a saved photo</button>
            </div>
          </footer>
        </div>
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped>
/* The whole screen on every device. Colours are literal: the camera view is dark in light and dark mode alike. */
.cam {
  --ease: cubic-bezier(0.22, 1, 0.36, 1);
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
.shade { position: absolute; left: 0; right: 0; pointer-events: none; z-index: 1; }
.shade-top { top: 0; height: 7rem; background: linear-gradient(rgb(0 0 0 / 0.55), transparent); }
.shade-bottom { bottom: 0; height: 12rem; background: linear-gradient(transparent, rgb(0 0 0 / 0.65)); }

.layout {
  position: relative;
  z-index: 2;
  display: flex;
  height: 100%;
  flex-direction: column;
  padding: max(0.5rem, env(safe-area-inset-top)) 1rem max(1rem, env(safe-area-inset-bottom));
}
.head { position: relative; z-index: 3; display: flex; flex: none; align-items: center; gap: 0.75rem; height: 3.5rem; }
.head-ico {
  display: grid; place-items: center; width: 2.25rem; height: 2.25rem; flex: none; border-radius: 0.8rem;
  color: #5eead4; background: rgb(0 0 0 / 0.35); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.18);
}
.close {
  display: grid; place-items: center; width: 2.75rem; height: 2.75rem; flex: none; border-radius: 999px;
  color: #fff; background: rgb(0 0 0 / 0.4); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.18);
  transition: background-color 0.15s ease;
}
.close:hover { background: rgb(0 0 0 / 0.55); }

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
.working {
  position: absolute; left: 50%; bottom: 1rem; display: inline-flex; align-items: center; gap: 0.5rem; transform: translateX(-50%);
  white-space: nowrap; border-radius: 999px; padding: 0.5rem 0.9rem; font-size: 0.8rem; font-weight: 600;
  background: rgb(0 0 0 / 0.6); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.2);
}
.spin { width: 0.9rem; height: 0.9rem; border-radius: 999px; border: 2px solid rgb(255 255 255 / 0.35); border-top-color: #fff; animation: spin 0.8s linear infinite; }
@keyframes spin { to { transform: rotate(360deg); } }

.state {
  display: flex; max-width: 22rem; flex-direction: column; align-items: center; gap: 0.5rem; padding: 1.5rem;
  text-align: center; color: rgb(255 255 255 / 0.92);
}
.muted { color: rgb(255 255 255 / 0.68); }
.chip {
  display: inline-flex; align-items: center; gap: 0.4rem; min-height: 2.5rem; padding: 0 1.1rem; border-radius: 999px;
  font-size: 0.85rem; font-weight: 600; color: #fff; background: rgb(255 255 255 / 0.14);
}

.foot { position: relative; z-index: 3; flex: none; width: 100%; max-width: 30rem; margin: 0 auto; }
.hint {
  min-height: 1.25rem; text-align: center; font-size: 0.8rem; font-weight: 500; color: rgb(255 255 255 / 0.85);
  text-shadow: 0 1px 2px rgb(0 0 0 / 0.6);
}
.hint.warn { color: #fcd34d; }

/* Shutter in the middle, switch camera on the right, "HD" on the left */
.controls { display: grid; grid-template-columns: 1fr auto 1fr; align-items: center; margin-top: 0.75rem; }
.hd-tag {
  justify-self: center; border-radius: 0.5rem; padding: 0.2rem 0.45rem; font-size: 0.7rem; font-weight: 800; letter-spacing: 0.08em;
  color: #0b1f1d; background: #5eead4;
}
.shutter {
  display: grid; place-items: center; width: 4.75rem; height: 4.75rem; border-radius: 999px;
  box-shadow: inset 0 0 0 4px #fff, 0 6px 20px rgb(0 0 0 / 0.45); transition: opacity 0.15s ease;
}
.shutter span { width: 3.6rem; height: 3.6rem; border-radius: 999px; background: #fff; transition: transform 0.12s ease; }
.shutter:active span { transform: scale(0.88); }
.shutter:disabled { opacity: 0.55; }
.side {
  justify-self: center; display: grid; place-items: center; width: 3rem; height: 3rem; border-radius: 999px;
  color: #fff; background: rgb(0 0 0 / 0.4); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.18); transition: background-color 0.15s ease;
}
.side:hover { background: rgb(0 0 0 / 0.55); }
.side:disabled { opacity: 0.5; }

.ways { display: grid; gap: 0.6rem; margin-top: 0.75rem; }
.ghost {
  display: inline-flex; align-items: center; justify-content: center; gap: 0.5rem; width: 100%; height: 3.1rem;
  border-radius: 1rem; font-size: 0.92rem; font-weight: 600; color: #fff;
  background: rgb(255 255 255 / 0.1); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.16);
  transition: background-color 0.15s ease, transform 0.1s ease;
}
.ghost:hover { background: rgb(255 255 255 / 0.16); }
.ghost:active { transform: scale(0.98); }
.close:focus-visible, .chip:focus-visible, .shutter:focus-visible, .side:focus-visible, .ghost:focus-visible { outline: 2px solid #5eead4; outline-offset: 2px; }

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
  .spin { animation-duration: 2s; }
}
</style>
