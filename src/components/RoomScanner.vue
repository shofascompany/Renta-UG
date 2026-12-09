<script setup>
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { Camera, CameraOff, ArrowRight, ScanLine, Keyboard, QrCode, X, Flashlight, FlashlightOff } from '@lucide/vue'
import { ROOM_CODE_LENGTH, cleanRoomCode, codeFromScan, isRoomCode } from '@/lib/roomCode'
import { holdPage } from '@/lib/pageScroll'

// Join a house or room (or, for the main admin, open a sticker): scan the QR code, or type its 8-digit code. Emits 'code'.
// One side at a time, scanning first: "Type the code instead" slides the typing side in, "Scan the QR code instead"
// slides back.
//   Phones: the whole screen, with a big camera view. Computers and tablets: a card in the middle of the screen.
//   With a keyboard: typing a digit (or pasting the code) while scanning goes straight to typing.
// The phone's own scanner is used when it has one (BarcodeDetector, most Android phones); otherwise a small decoder is
// loaded only now. The camera runs only while the scan side shows, and stops as soon as the scanner closes.
// Colours are literal (not the theme tokens): the scanner is dark in light and dark mode alike.
const open = defineModel({ type: Boolean, default: false })
defineProps({
  title: { type: String, default: 'Join your house or room' },
  submitLabel: { type: String, default: 'Open my room' },
})
const emit = defineEmits(['code'])

const card = ref(null)
const video = ref(null)
const input = ref(null)
const camera = ref('off') // off | starting | on | denied | none
const light = ref(null) // the camera's light: null (it has none), false (off) or true (on)
const wrongQr = ref(false)
const typed = ref('')
const typedError = ref('')
const focused = ref(false)
const side = ref('scan') // scan | type: the side that shows
const cameraWanted = computed(() => open.value && side.value === 'scan')
const boxes = computed(() => Array.from({ length: ROOM_CODE_LENGTH }, (_, i) => typed.value[i] ?? ''))

let stream = null
let timer = null
let detector = null
let jsQR = null
let canvas = null
let attempt = 0 // stop() makes a camera that is still starting give up (switching sides quickly never leaves one on)

async function start() {
  stop()
  const me = attempt
  wrongQr.value = false
  if (!navigator.mediaDevices?.getUserMedia) return (camera.value = 'none')
  camera.value = 'starting'
  let s
  try {
    s = await navigator.mediaDevices.getUserMedia({ video: { facingMode: { ideal: 'environment' } }, audio: false })
  } catch (e) {
    if (me === attempt) camera.value = e?.name === 'NotAllowedError' || e?.name === 'SecurityError' ? 'denied' : 'none'
    return
  }
  if (me !== attempt || !cameraWanted.value) return s.getTracks().forEach((t) => t.stop()) // closed or switched meanwhile
  stream = s
  await nextTick()
  if (!video.value) return stop()
  video.value.srcObject = stream
  try {
    await video.value.play()
  } catch {
    /* autoplay of a muted inline video is allowed; ignore odd browsers */
  }
  if (!detector && !jsQR) {
    try {
      if ('BarcodeDetector' in window && (await window.BarcodeDetector.getSupportedFormats()).includes('qr_code')) {
        detector = new window.BarcodeDetector({ formats: ['qr_code'] })
      }
    } catch {
      detector = null
    }
    if (!detector) jsQR = (await import('jsqr')).default
  }
  if (me !== attempt) return // stopped meanwhile
  try {
    light.value = stream.getVideoTracks()[0]?.getCapabilities?.().torch ? false : null // phones with a flash
  } catch {
    light.value = null
  }
  camera.value = 'on'
  loop()
}

function stop() {
  attempt++
  clearTimeout(timer)
  timer = null
  stream?.getTracks().forEach((t) => t.stop())
  stream = null
  light.value = null
  if (video.value) video.value.srcObject = null
  if (camera.value === 'on' || camera.value === 'starting') camera.value = 'off'
}

// A dark room: the phone's flash lights the sticker up
async function toggleLight() {
  const track = stream?.getVideoTracks()[0]
  if (!track || light.value === null) return
  try {
    await track.applyConstraints({ advanced: [{ torch: !light.value }] })
    light.value = !light.value
  } catch {
    light.value = null // this camera's light can't be used after all
  }
}

async function readFrame() {
  const v = video.value
  if (!v || v.readyState < 2 || !v.videoWidth) return null
  if (detector) return (await detector.detect(v))[0]?.rawValue ?? null
  const w = Math.min(640, v.videoWidth)
  const h = Math.round((v.videoHeight * w) / v.videoWidth)
  canvas ??= document.createElement('canvas')
  canvas.width = w
  canvas.height = h
  const ctx = canvas.getContext('2d', { willReadFrequently: true })
  ctx.drawImage(v, 0, 0, w, h)
  return jsQR(ctx.getImageData(0, 0, w, h).data, w, h, { inversionAttempts: 'dontInvert' })?.data ?? null
}

function loop() {
  timer = setTimeout(async () => {
    if (camera.value !== 'on') return
    try {
      const text = await readFrame()
      if (text) {
        const code = codeFromScan(text)
        if (code) return done(code)
        wrongQr.value = true
      }
    } catch {
      /* a frame that couldn't be read: try the next one */
    }
    loop()
  }, 180)
}

function done(code) {
  stop()
  navigator.vibrate?.(40)
  open.value = false
  emit('code', code)
}

function onType(e) {
  typedError.value = ''
  typed.value = cleanRoomCode(e.target.value)
  e.target.value = typed.value
  if (typed.value.length === ROOM_CODE_LENGTH) submitTyped() // all 8 digits: go straight on
}
function submitTyped() {
  if (!isRoomCode(typed.value)) {
    typedError.value = typed.value.length === ROOM_CODE_LENGTH ? 'That is not a room code. Check the digits.' : 'Type all 8 digits of the room code.'
    return
  }
  done(typed.value)
}

// Slide to the other side. first: digits already typed or pasted while scanning.
function show(s, first = '') {
  side.value = s
  if (s !== 'type') return
  if (first) typed.value = cleanRoomCode(first)
  typedError.value = ''
  nextTick(() => input.value?.focus())
}

// While open: Escape closes (only the scanner, not a sheet behind it); a digit typed or a code pasted while scanning
// goes to the typing side.
function onKey(e) {
  if (e.key === 'Escape') {
    e.stopPropagation()
    open.value = false
  } else if (side.value === 'scan' && /^\d$/.test(e.key) && !e.ctrlKey && !e.metaKey && !e.altKey) {
    e.preventDefault()
    show('type', e.key)
  }
}
function onPaste(e) {
  if (side.value !== 'scan') return
  const text = e.clipboardData?.getData('text') ?? ''
  const code = codeFromScan(text) || cleanRoomCode(text)
  if (!code) return
  e.preventDefault()
  show('type', code)
  if (code.length === ROOM_CODE_LENGTH) submitTyped()
}

// The page behind doesn't scroll, and focus goes back to the button that opened the scanner
let held = false
let opener = null
let giveBack = null
function hold() {
  if (held) return
  held = true
  opener = document.activeElement
  giveBack = holdPage()
  window.addEventListener('keydown', onKey, true)
  window.addEventListener('paste', onPaste)
  nextTick(() => card.value?.focus({ preventScroll: true }))
}
function release() {
  if (!held) return
  held = false
  window.removeEventListener('keydown', onKey, true)
  window.removeEventListener('paste', onPaste)
  giveBack?.()
  giveBack = null
  opener?.focus?.({ preventScroll: true })
  opener = null
}

watch(
  open,
  (v) => {
    if (!v) return release()
    typed.value = ''
    typedError.value = ''
    wrongQr.value = false
    side.value = 'scan'
    hold()
  },
  { immediate: true },
)
watch(cameraWanted, (v) => (v ? start() : stop()), { immediate: true })
onBeforeUnmount(() => {
  stop()
  release()
})
</script>

<template>
  <Teleport to="body">
    <Transition name="scanner">
      <div v-if="open" class="scanner fixed inset-0 z-[60] flex items-center justify-center">
        <div class="scrim absolute inset-0" aria-hidden="true" @click="open = false" />

        <div ref="card" class="card" role="dialog" aria-modal="true" :aria-label="title" tabindex="-1">
          <header class="head">
            <span class="head-ico"><QrCode class="size-4.5" /></span>
            <h2 class="min-w-0 flex-1 truncate text-[15px] font-semibold">{{ title }}</h2>
            <button type="button" class="close" aria-label="Close" @click="open = false"><X class="size-5" /></button>
          </header>

          <!-- Both sides sit in the same place; the one not showing slides away -->
          <div class="stage">
            <!-- 1. Scan the QR code (first) -->
            <section class="pane pane-scan" :class="{ shown: side === 'scan' }" :inert="side !== 'scan'" aria-label="Scan the QR code">
              <div class="viewer">
                <video ref="video" class="absolute inset-0 size-full object-cover" :class="camera === 'on' ? 'opacity-100' : 'opacity-0'" playsinline muted />
                <div class="frame" :class="camera === 'on' && 'live'" aria-hidden="true">
                  <i class="c tl" /><i class="c tr" /><i class="c bl" /><i class="c br" />
                  <span v-if="camera === 'on'" class="scan-line" />
                </div>
                <button
                  v-if="camera === 'on' && light !== null"
                  type="button"
                  class="light"
                  :class="light && 'on'"
                  :aria-pressed="light"
                  :aria-label="light ? 'Turn the light off' : 'Turn the light on'"
                  @click="toggleLight"
                >
                  <FlashlightOff v-if="light" class="size-5" /><Flashlight v-else class="size-5" />
                </button>
                <div v-if="camera !== 'on'" class="state absolute inset-0 flex flex-col items-center justify-center gap-2 p-6 text-center">
                  <template v-if="camera === 'denied'">
                    <CameraOff class="size-9" />
                    <p class="font-semibold">Camera blocked</p>
                    <p class="muted max-w-[16rem] text-sm">Allow the camera for this site in your browser settings, or type the code instead.</p>
                    <button type="button" class="chip mt-2" @click="start">Try again</button>
                  </template>
                  <template v-else-if="camera === 'none'">
                    <CameraOff class="size-9" />
                    <p class="font-semibold">No camera found</p>
                    <p class="muted max-w-[16rem] text-sm">Type the 8-digit code printed under the QR code instead.</p>
                    <button type="button" class="chip solid mt-2" @click="show('type')"><Keyboard class="size-4" /> Type the code</button>
                  </template>
                  <template v-else>
                    <Camera class="size-9 animate-pulse" />
                    <p class="font-semibold">Starting the camera…</p>
                  </template>
                </div>
              </div>

              <p class="hint" :class="wrongQr && 'warn'" role="status">
                <ScanLine class="size-4 shrink-0" />
                {{ wrongQr ? 'That QR code is not a Renta UG room code.' : 'Hold the QR code inside the frame. It opens by itself.' }}
              </p>
              <button type="button" class="ghost" @click="show('type')"><Keyboard class="size-4.5" /> Type the code instead</button>
              <p class="tip">Or just start typing the 8 digits</p>
            </section>

            <!-- 2. Type the code -->
            <form class="pane pane-type" :class="{ shown: side === 'type' }" :inert="side !== 'type'" novalidate @submit.prevent="submitTyped">
              <div class="mini" aria-hidden="true">
                <QrCode class="mini-qr" />
                <span class="mini-code">1234 5678</span>
              </div>
              <h3 class="type-title">Type the room code</h3>
              <p class="type-sub">The 8 digits printed under the QR code</p>

              <label for="room-code" class="sr-only">Room code</label>
              <div class="digits" :class="{ focused, error: typedError }">
                <input
                  id="room-code"
                  ref="input"
                  :value="typed"
                  class="digits-input"
                  inputmode="numeric"
                  pattern="[0-9]*"
                  autocomplete="off"
                  enterkeyhint="go"
                  :maxlength="ROOM_CODE_LENGTH"
                  @input="onType"
                  @focus="focused = true"
                  @blur="focused = false"
                />
                <template v-for="(d, i) in boxes" :key="i">
                  <span v-if="i === 4" class="dash" aria-hidden="true" />
                  <span class="box" :class="{ filled: d, active: focused && i === Math.min(typed.length, ROOM_CODE_LENGTH - 1) }" aria-hidden="true">{{ d }}</span>
                </template>
              </div>
              <p v-if="typedError" class="err" role="alert">{{ typedError }}</p>

              <button type="submit" class="go" :disabled="typed.length !== ROOM_CODE_LENGTH">{{ submitLabel }} <ArrowRight class="size-4.5" /></button>
              <button type="button" class="ghost" @click="show('scan')"><ScanLine class="size-4.5" /> Scan the QR code instead</button>
            </form>
          </div>
        </div>
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped>
/* Phones (and short landscape screens): the whole screen. From 640 px wide and 500 px tall: a card in the middle. */
.scanner { --ease: cubic-bezier(0.22, 1, 0.36, 1); }
.scrim { background: rgb(2 6 23 / 0.72); }
.card {
  position: relative;
  display: flex;
  flex-direction: column;
  width: 100%;
  height: 100%;
  overflow: hidden;
  padding: max(0.5rem, env(safe-area-inset-top)) 1rem max(1rem, env(safe-area-inset-bottom));
  color: #fff;
  background:
    radial-gradient(120% 55% at 100% 0%, rgb(20 184 166 / 0.26), transparent 60%),
    radial-gradient(90% 45% at 0% 100%, rgb(15 118 110 / 0.2), transparent 60%),
    #07111f;
  outline: none;
}
@media (min-width: 640px) and (min-height: 500px) {
  .card {
    width: 26.5rem;
    height: auto;
    max-height: calc(100dvh - 2rem);
    padding: 0.75rem 1.25rem 1.25rem;
    border-radius: 1.75rem;
    box-shadow: 0 30px 80px -30px rgb(0 0 0 / 0.85), inset 0 0 0 1px rgb(255 255 255 / 0.08);
  }
}

/* ── Top row ── */
.head { display: flex; flex: none; align-items: center; gap: 0.75rem; height: 3.5rem; margin-bottom: 0.5rem; }
.head-ico {
  display: grid; place-items: center; width: 2.25rem; height: 2.25rem; flex: none; border-radius: 0.8rem;
  color: #5eead4; background: rgb(255 255 255 / 0.1); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.14);
}
.close {
  display: grid; place-items: center; width: 2.75rem; height: 2.75rem; flex: none; border-radius: 999px;
  color: #fff; background: rgb(255 255 255 / 0.1); transition: background-color 0.15s ease;
}
.close:hover { background: rgb(255 255 255 / 0.18); }
@media (min-width: 640px) and (min-height: 500px) { .close { width: 2.25rem; height: 2.25rem; } }

/* ── The two sides, in one place: the hidden one slides off to its own side and fades ── */
.stage { position: relative; display: grid; flex: 1 1 auto; min-height: 0; }
.pane {
  grid-area: 1 / 1;
  display: flex;
  flex-direction: column;
  width: 100%;
  max-width: 30rem;
  min-height: 0;
  margin-inline: auto;
  transition: transform 0.45s var(--ease), opacity 0.22s ease, visibility 0s linear 0.45s;
}
.pane.shown { transition: transform 0.45s var(--ease), opacity 0.35s ease 0.06s, visibility 0s; }
.pane-scan:not(.shown) { opacity: 0; visibility: hidden; transform: translateX(-18%) scale(0.96); }
.pane-type:not(.shown) { opacity: 0; visibility: hidden; transform: translateX(18%) scale(0.96); }

/* ── Scan: the camera ── */
.viewer {
  position: relative;
  flex: 1 1 auto;
  min-height: 12rem;
  overflow: hidden;
  border-radius: 1.5rem;
  background: radial-gradient(circle at 50% 40%, #1e293b, #020617);
  box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.08);
  container-type: size;
}
@media (min-width: 640px) and (min-height: 500px) {
  .viewer { flex: none; aspect-ratio: 1; min-height: 10rem; max-height: calc(100dvh - 17.5rem); }
}
.frame {
  position: absolute;
  top: 50%;
  left: 50%;
  width: min(70cqw, 70cqh, 18rem);
  aspect-ratio: 1;
  border-radius: 1.25rem;
  transform: translate(-50%, -50%);
  container-type: size;
  transition: box-shadow 0.3s ease;
}
.frame.live { box-shadow: 0 0 0 100vmax rgb(2 6 23 / 0.45); }
.c { position: absolute; width: 22%; height: 22%; border: 0 solid #5eead4; transition: border-color 0.3s ease; }
.c.tl { top: 0; left: 0; border-top-width: 4px; border-left-width: 4px; border-top-left-radius: 1.25rem; }
.c.tr { top: 0; right: 0; border-top-width: 4px; border-right-width: 4px; border-top-right-radius: 1.25rem; }
.c.bl { bottom: 0; left: 0; border-bottom-width: 4px; border-left-width: 4px; border-bottom-left-radius: 1.25rem; }
.c.br { bottom: 0; right: 0; border-bottom-width: 4px; border-right-width: 4px; border-bottom-right-radius: 1.25rem; }
.frame:not(.live) .c { border-color: rgb(255 255 255 / 0.3); }
.scan-line {
  position: absolute;
  inset: 0 6% auto;
  height: 2px;
  border-radius: 2px;
  background: #2dd4bf;
  box-shadow: 0 0 14px 3px rgb(45 212 191 / 0.7);
  animation: scan 2.2s ease-in-out infinite alternate;
}
@keyframes scan { to { transform: translateY(calc(100cqh - 2px)); } }
.light {
  position: absolute; top: 0.75rem; right: 0.75rem; z-index: 1;
  display: grid; place-items: center; width: 2.75rem; height: 2.75rem; border-radius: 999px;
  color: #fff; background: rgb(2 6 23 / 0.55); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.2);
}
.light.on { color: #422006; background: #fde68a; }
.state { color: rgb(255 255 255 / 0.92); }
.muted { color: rgb(255 255 255 / 0.68); }
.chip {
  display: inline-flex; align-items: center; gap: 0.4rem; min-height: 2.5rem; padding: 0 1.1rem; border-radius: 999px;
  font-size: 0.85rem; font-weight: 600; color: #fff; background: rgb(255 255 255 / 0.14);
}
.chip.solid { background: linear-gradient(135deg, #14b8a6, #0f766e); }
.hint {
  display: flex; flex: none; align-items: center; justify-content: center; gap: 0.45rem;
  min-height: 1.25rem; margin-top: 0.9rem; text-align: center; font-size: 0.8rem; font-weight: 500;
  color: rgb(255 255 255 / 0.7);
}
.hint.warn { color: #fcd34d; }
.tip { display: none; }
@media (hover: hover) and (pointer: fine) {
  .tip { display: block; margin-top: 0.6rem; text-align: center; font-size: 0.75rem; color: rgb(255 255 255 / 0.45); }
}

/* ── Type: where the code is, then 8 boxes over one real input ── */
.pane-type { padding-top: 1rem; overflow-y: auto; } /* phones: near the top, above the keyboard */
@media (min-width: 640px) and (min-height: 500px) { .pane-type { justify-content: center; padding-top: 0; } }
.mini {
  display: flex; flex: none; flex-direction: column; align-items: center; gap: 0.3rem;
  width: 5.25rem; margin: 0 auto; padding: 0.55rem 0.45rem 0.45rem; border-radius: 0.9rem;
  color: #0b1324; background: #fff; box-shadow: 0 16px 32px -14px rgb(0 0 0 / 0.85);
  transform: rotate(-4deg);
}
.mini-qr { width: 3rem; height: 3rem; stroke-width: 1.6; }
.mini-code {
  padding: 0.1rem 0.3rem; border-radius: 0.35rem;
  font-family: ui-monospace, 'SF Mono', Menlo, Consolas, monospace; font-size: 0.62rem; font-weight: 700; letter-spacing: 0.04em;
  box-shadow: 0 0 0 2px #14b8a6;
  animation: ring 1.8s ease-in-out infinite;
}
@keyframes ring { 50% { box-shadow: 0 0 0 2px #14b8a6, 0 0 0 5px rgb(20 184 166 / 0.35); } }
@media (max-height: 520px) { .mini { display: none; } }
.type-title { margin-top: 1.1rem; text-align: center; font-size: 1.25rem; font-weight: 700; }
.type-sub { margin-top: 0.25rem; text-align: center; font-size: 0.85rem; color: rgb(255 255 255 / 0.65); }

.digits { position: relative; display: flex; align-items: center; justify-content: center; gap: 0.35rem; margin-top: 1.5rem; }
.digits-input {
  position: absolute;
  inset: 0;
  z-index: 1;
  width: 100%;
  opacity: 0;
  font-size: 16px; /* no zoom on iPhone */
  caret-color: transparent;
  cursor: text;
}
.box {
  display: grid;
  place-items: center;
  width: min(2.7rem, 8.6vw);
  height: 3.4rem;
  border-radius: 0.85rem;
  font-family: ui-monospace, 'SF Mono', Menlo, Consolas, monospace;
  font-size: 1.45rem;
  font-weight: 700;
  color: #fff;
  background: rgb(255 255 255 / 0.06);
  box-shadow: inset 0 0 0 1.5px rgb(255 255 255 / 0.16);
  transition: box-shadow 0.15s ease, background-color 0.15s ease;
}
@media (min-width: 640px) and (min-height: 500px) { .box { width: 2.55rem; height: 3.25rem; font-size: 1.35rem; } }
.box.filled { background: rgb(255 255 255 / 0.1); box-shadow: inset 0 0 0 1.5px rgb(255 255 255 / 0.32); animation: pop 0.18s ease; }
.box.active { box-shadow: inset 0 0 0 2px #2dd4bf, 0 0 0 4px rgb(45 212 191 / 0.2); }
.box.active:not(.filled)::after { content: ''; width: 2px; height: 1.4rem; border-radius: 2px; background: #2dd4bf; animation: blink 1s steps(1) infinite; }
.digits.error .box { box-shadow: inset 0 0 0 1.5px #f87171; }
.dash { width: 0.6rem; height: 3px; flex: none; border-radius: 2px; background: rgb(255 255 255 / 0.3); }
@keyframes pop { 50% { transform: scale(1.08); } }
@keyframes blink { 50% { opacity: 0; } }
.err { margin-top: 0.7rem; text-align: center; font-size: 0.8rem; font-weight: 500; color: #fca5a5; }

/* ── Buttons ── */
.go,
.ghost {
  display: inline-flex; flex: none; align-items: center; justify-content: center; gap: 0.5rem;
  width: 100%; height: 3.25rem; border-radius: 1rem; font-size: 0.95rem; font-weight: 600; color: #fff;
  transition: background-color 0.15s ease, opacity 0.15s ease, transform 0.1s ease;
}
.go { margin-top: 1.5rem; background: linear-gradient(135deg, #14b8a6, #0f766e); box-shadow: 0 12px 26px -12px rgb(20 184 166 / 0.8); }
.go:disabled { opacity: 0.4; box-shadow: none; cursor: not-allowed; }
.ghost { margin-top: 0.85rem; background: rgb(255 255 255 / 0.08); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.14); }
.ghost:hover { background: rgb(255 255 255 / 0.13); }
.go:active:not(:disabled), .ghost:active { transform: scale(0.98); }
.close:focus-visible, .light:focus-visible, .chip:focus-visible, .go:focus-visible, .ghost:focus-visible { outline: 2px solid #5eead4; outline-offset: 2px; }

/* ── Opening and closing: up from below on phones, a gentle zoom on computers ── */
.scanner-enter-active,
.scanner-leave-active { transition: opacity 0.25s ease; }
.scanner-enter-active .card,
.scanner-leave-active .card { transition: transform 0.4s var(--ease); }
.scanner-enter-from,
.scanner-leave-to { opacity: 0; }
.scanner-enter-from .card,
.scanner-leave-to .card { transform: translateY(6%); }
@media (min-width: 640px) and (min-height: 500px) {
  .scanner-enter-from .card,
  .scanner-leave-to .card { transform: translateY(12px) scale(0.96); }
}

@media (prefers-reduced-motion: reduce) {
  .pane { transition: opacity 0.15s ease, visibility 0s linear 0.15s; transform: none !important; }
  .pane.shown { transition: opacity 0.15s ease, visibility 0s; }
  .scanner-enter-active .card,
  .scanner-leave-active .card { transition: none; }
  .box.filled, .mini-code { animation: none; }
  .scan-line { animation: none; top: 50%; }
}
</style>
