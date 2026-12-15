<script setup>
import { computed, nextTick, onBeforeUnmount, ref, shallowRef, watch } from 'vue'
import { X, RotateCcw, RotateCw, WandSparkles, Maximize, Loader2 } from '@lucide/vue'
import { holdPage } from '@/lib/pageScroll'
import { usablePhoto } from '@/lib/agreementPdf'
import { openPhoto, paperCorners, makePage, NotADocument } from '@/lib/docPhoto'
import { turnedSize, toTurned, fromTurned, fitInside, orderCorners, isConvexQuad } from '@/lib/docScan'

// A photo of a document, edited full screen before it is used:
//   - cut to the page: four corners, each dragged onto a corner of the page (a magnifier shows where it is). The page
//     comes out straight and flat even when it was photographed at a slant.
//   - turned a quarter at a time, left or right, and straightened: tilted up to 45° either way (the frame stays where
//     it is and the photo turns under it).
//   - "Find the page" puts the corners on the page's edges by itself; "Whole photo" keeps all of it.
// Done makes the page (lib/docPhoto.js) and checks it for writing: a photo with no writing anywhere on it is not
// accepted. It says so and stays open, to close and use another photo. 'done' hands over the page
// (makePage's { original, edit, file, url, thumb, width, height }: the url and thumb are the receiver's to let go).
// Colours are literal (not the theme tokens): dark in light and dark mode alike, like the camera.
const open = defineModel({ type: Boolean, default: false })
const props = defineProps({
  file: { type: Object, default: null }, // the photo (a File)
  edit: { type: Object, default: null }, // how it was cut before; null: the page is looked for (auto) or all of it kept
  auto: { type: Boolean, default: true },
  title: { type: String, default: 'Edit the photo' },
  doneText: { type: String, default: 'Done' },
  check: { type: Boolean, default: true }, // refuse a photo with no writing on it
})
const emit = defineEmits(['done'])

const NO_WRITING = 'No writing was found on this photo. Close this and use a photo of the document itself.'
const NO_PAGE = "The page's edges could not be found. Drag the corners onto the corners of the page."

const card = ref(null)
const stage = ref(null)
const svg = ref(null)
const photo = shallowRef(null) // { file, img, url, width, height, close }
const state = ref('loading') // loading | finding | ready | saving | failed
const turns = ref(0) // quarter turns, clockwise
const tilt = ref(0) // degrees, clockwise
const corners = ref(null) // points of the photo: the page's top-left, top-right, bottom-right, bottom-left as seen
const whole = ref(true) // all of the photo (as much as the tilt leaves)
const error = ref('')
const note = ref('')
const dragging = ref(-1) // the corner being moved
const stageW = ref(0)
const stageH = ref(0)
let found // the page's corners found in the photo (null: none; undefined: not looked for yet)
let session = 0

// ── Where things are on screen ──
// The view: the photo turned, the size it is with no tilt. A tilt turns the photo inside it about its middle (the
// view keeps its size, so the frame stays put while the slider moves).
const W = computed(() => photo.value?.width ?? 1)
const H = computed(() => photo.value?.height ?? 1)
const PAD = 18
function viewOf(t, a) {
  const w = W.value
  const h = H.value
  const d = t * 90 + a
  const box = turnedSize(w, h, d)
  const size = t % 2 ? { w: h, h: w } : { w, h }
  return {
    size,
    to: (p) => {
      const q = toTurned(p, w, h, d)
      return { x: q.x - box.w / 2 + size.w / 2, y: q.y - box.h / 2 + size.h / 2 }
    },
    from: (q) => fromTurned({ x: q.x - size.w / 2 + box.w / 2, y: q.y - size.h / 2 + box.h / 2 }, w, h, d),
  }
}
const view = computed(() => viewOf(turns.value, tilt.value))
const scale = computed(() => {
  const { w, h } = view.value.size
  return Math.max(0.0001, Math.min((stageW.value - 2 * PAD) / w, (stageH.value - 2 * PAD) / h))
})
const box = computed(() => {
  const { w, h } = view.value.size
  const s = scale.value
  return { left: (stageW.value - w * s) / 2, top: (stageH.value - h * s) / 2, width: w * s, height: h * s }
})
const imgStyle = computed(() => {
  const s = scale.value
  return {
    width: `${W.value * s}px`,
    height: `${H.value * s}px`,
    left: `${stageW.value / 2 - (W.value * s) / 2}px`,
    top: `${stageH.value / 2 - (H.value * s) / 2}px`,
    transform: `rotate(${turns.value * 90 + tilt.value}deg)`,
  }
})
const seen = computed(() => (corners.value ? corners.value.map(view.value.to) : []))
const quadPath = computed(() => (seen.value.length ? `M${seen.value.map((p) => `${p.x},${p.y}`).join('L')}Z` : ''))
// Thirds of the page (the page's own lines, slanted as it is)
const grid = computed(() => {
  const q = seen.value
  if (q.length !== 4) return []
  const mix = (a, b, k) => ({ x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k })
  return [1 / 3, 2 / 3].flatMap((k) => [
    [mix(q[0], q[1], k), mix(q[3], q[2], k)],
    [mix(q[0], q[3], k), mix(q[1], q[2], k)],
  ])
})
const shade = computed(() => {
  const { w, h } = view.value.size
  return `M${-3 * w},${-3 * h}H${4 * w}V${4 * h}H${-3 * w}Z${quadPath.value}`
})
const handleR = computed(() => 11 / scale.value)

// ── The magnifier: the corner being moved, close up ──
const LOUPE = 112
const ZOOM = 2.5
const loupe = computed(() => {
  if (dragging.value < 0 || !seen.value.length) return null
  const p = seen.value[dragging.value]
  const k = scale.value * ZOOM
  const ox = LOUPE / 2 - p.x * k
  const oy = LOUPE / 2 - p.y * k
  const { w, h } = view.value.size
  const onRight = box.value.left + p.x * scale.value > stageW.value / 2
  return {
    at: { top: '0.75rem', [onRight ? 'left' : 'right']: '0.75rem' },
    img: {
      width: `${W.value * k}px`,
      height: `${H.value * k}px`,
      left: `${ox + (w * k) / 2 - (W.value * k) / 2}px`,
      top: `${oy + (h * k) / 2 - (H.value * k) / 2}px`,
      transform: `rotate(${turns.value * 90 + tilt.value}deg)`,
    },
    lines: { left: `${ox}px`, top: `${oy}px`, width: `${w * k}px`, height: `${h * k}px` },
  }
})

// ── Changes ──
const onPhoto = (p) => ({ x: Math.min(W.value, Math.max(0, p.x)), y: Math.min(H.value, Math.max(0, p.y)) })
const crossZ = (a, b, c) => (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
// A page shape: four corners going round clockwise as seen, no side crossing another, none too short to see
function fine(q, s) {
  if (!isConvexQuad(q) || crossZ(q[0], q[1], q[2]) <= 0) return false
  return q.every((p, i) => Math.hypot(p.x - q[(i + 1) % 4].x, p.y - q[(i + 1) % 4].y) * s >= 24)
}
function wholeCorners(t, a) {
  const d = t * 90 + a
  return fitInside(W.value, H.value, t, a).map((p) => fromTurned(p, W.value, H.value, d))
}
function keepWhole() {
  whole.value = true
  corners.value = wholeCorners(turns.value, tilt.value)
  note.value = ''
  error.value = ''
}
function turn(dir) {
  if (state.value !== 'ready') return
  const t = (turns.value + (dir > 0 ? 1 : 3)) % 4
  if (whole.value) corners.value = wholeCorners(t, tilt.value)
  else {
    const c = corners.value
    corners.value = dir > 0 ? [c[3], c[0], c[1], c[2]] : [c[1], c[2], c[3], c[0]] // the page's top-left as seen now
  }
  turns.value = t
  error.value = ''
}
function setTilt(value) {
  if (state.value !== 'ready') return
  const a = Math.max(-45, Math.min(45, Math.round(Number(value) * 2) / 2 || 0))
  if (whole.value) corners.value = wholeCorners(turns.value, a)
  else {
    // The frame stays where it is on screen; the photo turns under it
    const before = view.value
    const after = viewOf(turns.value, a)
    const moved = corners.value.map((p) => onPhoto(after.from(before.to(p))))
    if (fine(moved.map(after.to), scale.value)) corners.value = moved
    else {
      whole.value = true
      corners.value = wholeCorners(turns.value, a)
    }
  }
  tilt.value = a
  error.value = ''
}
async function findPage() {
  if (state.value !== 'ready') return
  error.value = ''
  note.value = ''
  if (found === undefined) {
    state.value = 'finding'
    await new Promise((r) => requestAnimationFrame(() => setTimeout(r, 0))) // "Finding the page…" shows first
    const mine = session
    let q = null
    try {
      q = paperCorners(photo.value)
    } catch {
      q = null
    }
    if (mine !== session) return
    found = q
    state.value = 'ready'
  }
  if (!found) {
    note.value = NO_PAGE
    return
  }
  const v = view.value
  corners.value = orderCorners(found.map(v.to)).map((p) => onPhoto(v.from(p)))
  whole.value = false
}

// ── Moving a corner: by finger or mouse (anywhere near it), or with the arrow keys on a corner ──
let drag = null
function pointOf(e) {
  const r = svg.value.getBoundingClientRect()
  return { x: (e.clientX - r.left) / scale.value, y: (e.clientY - r.top) / scale.value }
}
function moveTo(i, p) {
  const v = view.value
  const next = corners.value.slice()
  next[i] = onPhoto(v.from(p))
  if (!fine(next.map(v.to), scale.value)) return false
  corners.value = next
  whole.value = false
  error.value = ''
  note.value = ''
  return true
}
function onDown(e) {
  if (state.value !== 'ready' || drag || !svg.value) return
  const p = pointOf(e)
  let best = -1
  let near = Infinity
  seen.value.forEach((q, i) => {
    const d = Math.hypot(q.x - p.x, q.y - p.y) * scale.value
    if (d < near) [best, near] = [i, d]
  })
  if (best < 0 || near > 44) return
  e.preventDefault()
  svg.value.setPointerCapture?.(e.pointerId)
  const q = seen.value[best]
  drag = { i: best, id: e.pointerId, dx: q.x - p.x, dy: q.y - p.y }
  dragging.value = best
}
function onMove(e) {
  if (!drag || e.pointerId !== drag.id) return
  e.preventDefault()
  const p = pointOf(e)
  moveTo(drag.i, { x: p.x + drag.dx, y: p.y + drag.dy })
}
function onUp(e) {
  if (!drag || e.pointerId !== drag.id) return
  drag = null
  dragging.value = -1
}
function onKeyCorner(e, i) {
  const step = (e.shiftKey ? 10 : 1) / scale.value
  const by = { ArrowLeft: [-step, 0], ArrowRight: [step, 0], ArrowUp: [0, -step], ArrowDown: [0, step] }[e.key]
  if (!by || state.value !== 'ready') return
  e.preventDefault()
  const q = seen.value[i]
  moveTo(i, { x: q.x + by[0], y: q.y + by[1] })
}
const CORNER_NAMES = ['top-left', 'top-right', 'bottom-right', 'bottom-left']

// ── Done: the page is made and checked ──
async function done() {
  if (state.value !== 'ready' || !photo.value) return
  state.value = 'saving'
  error.value = ''
  note.value = ''
  const mine = session
  await nextTick()
  try {
    const page = await makePage(photo.value.file, {
      edit: { turns: turns.value, tilt: tilt.value, corners: corners.value.map((p) => ({ ...p })), whole: whole.value },
      check: props.check,
      photo: photo.value,
    })
    if (mine !== session) {
      URL.revokeObjectURL(page.url)
      URL.revokeObjectURL(page.thumb)
      return
    }
    emit('done', page)
    open.value = false
  } catch (e) {
    if (mine !== session) return
    error.value = e instanceof NotADocument ? NO_WRITING : 'This photo could not be made into a page. Please try again.'
    state.value = 'ready'
  }
}

// ── Opening and closing ──
async function begin() {
  const mine = ++session
  state.value = 'loading'
  error.value = ''
  note.value = ''
  found = undefined
  turns.value = 0
  tilt.value = 0
  corners.value = null
  whole.value = true
  try {
    const p = await openPhoto(await usablePhoto(props.file))
    if (mine !== session) return p.close()
    photo.value = p
  } catch {
    if (mine === session) {
      state.value = 'failed'
      error.value = 'This photo could not be opened. Choose a JPG or PNG photo.'
    }
    return
  }
  const e = props.edit
  if (e?.corners?.length === 4) {
    turns.value = e.turns || 0
    tilt.value = e.tilt || 0
    whole.value = !!e.whole
    corners.value = e.corners.map((p) => ({ ...p }))
    state.value = 'ready'
    return
  }
  corners.value = wholeCorners(0, 0)
  state.value = 'ready'
  if (props.auto && photo.value.file.type !== 'image/png') await findPage() // a screenshot (PNG) is straight already
}
function end() {
  session++
  drag = null
  dragging.value = -1
  photo.value?.close()
  photo.value = null
  corners.value = null
  state.value = 'loading'
}

let observer = null
function measure() {
  const r = stage.value?.getBoundingClientRect()
  if (!r) return
  stageW.value = r.width
  stageH.value = r.height
}
function onKey(e) {
  if (e.key !== 'Escape') return
  e.stopPropagation()
  if (state.value !== 'saving') open.value = false
}
// While open: the page behind doesn't scroll, Escape closes this only, focus goes back to where it was
let giveBack = null
let opener = null
function hold() {
  if (giveBack) return
  opener = document.activeElement
  giveBack = holdPage()
  window.addEventListener('keydown', onKey, true)
}
function release() {
  if (!giveBack) return
  window.removeEventListener('keydown', onKey, true)
  giveBack()
  giveBack = null
  opener?.focus?.({ preventScroll: true })
  opener = null
}
watch([open, () => props.file], ([v, file]) => {
  if (v) hold()
  if (v && file) {
    begin()
    nextTick(() => {
      measure()
      observer?.disconnect()
      if (stage.value && typeof ResizeObserver === 'function') {
        observer = new ResizeObserver(measure)
        observer.observe(stage.value)
      }
      card.value?.focus({ preventScroll: true })
    })
  } else if (!v) {
    end()
    observer?.disconnect()
    observer = null
    release()
  }
})
onBeforeUnmount(() => {
  end()
  observer?.disconnect()
  release()
})

const tiltText = computed(() => `${tilt.value > 0 ? '+' : ''}${tilt.value}°`)
const busyText = computed(() =>
  state.value === 'loading' ? 'Opening the photo…' : state.value === 'finding' ? 'Finding the page…' : state.value === 'saving' ? 'Checking the page…' : '',
)
</script>

<template>
  <Teleport to="body">
    <Transition name="pe">
      <div v-if="open" ref="card" class="pe fixed inset-0 z-[75]" role="dialog" aria-modal="true" :aria-label="title" tabindex="-1" data-photo-editor>
        <header class="pe-head">
          <h2 class="min-w-0 flex-1 truncate text-[15px] font-semibold">{{ title }}</h2>
          <button type="button" class="pe-close" aria-label="Close without saving" :disabled="state === 'saving'" @click="open = false"><X class="size-5" /></button>
        </header>

        <div ref="stage" class="pe-stage">
          <template v-if="photo && corners">
            <img :src="photo.url" alt="" class="pe-img" :style="imgStyle" draggable="false" />
            <svg
              ref="svg"
              class="pe-over"
              :style="{ left: `${box.left}px`, top: `${box.top}px`, width: `${box.width}px`, height: `${box.height}px` }"
              :viewBox="`0 0 ${view.size.w} ${view.size.h}`"
              @pointerdown="onDown"
              @pointermove="onMove"
              @pointerup="onUp"
              @pointercancel="onUp"
            >
              <path :d="shade" fill="rgb(0 0 0 / 0.58)" fill-rule="evenodd" />
              <line
                v-for="(l, k) in grid"
                :key="k"
                :x1="l[0].x"
                :y1="l[0].y"
                :x2="l[1].x"
                :y2="l[1].y"
                stroke="rgb(255 255 255 / 0.45)"
                stroke-width="1"
                vector-effect="non-scaling-stroke"
              />
              <path :d="quadPath" fill="none" stroke="#5eead4" stroke-width="2" vector-effect="non-scaling-stroke" />
              <circle
                v-for="(p, i) in seen"
                :key="i"
                :cx="p.x"
                :cy="p.y"
                :r="handleR"
                class="pe-handle"
                :class="dragging === i && 'pe-handle-on'"
                tabindex="0"
                role="button"
                :aria-label="`The page's ${CORNER_NAMES[i]} corner: move it with the arrow keys`"
                :data-photo-corner="i"
                @keydown="onKeyCorner($event, i)"
              />
            </svg>
            <div v-if="loupe" class="pe-loupe" :style="loupe.at" aria-hidden="true">
              <img :src="photo.url" alt="" class="pe-img" :style="loupe.img" draggable="false" />
              <svg class="pe-loupe-lines" :style="loupe.lines" :viewBox="`0 0 ${view.size.w} ${view.size.h}`">
                <path :d="quadPath" fill="none" stroke="#5eead4" stroke-width="2" vector-effect="non-scaling-stroke" />
              </svg>
              <i class="pe-cross" />
            </div>
          </template>
          <div v-if="busyText" class="pe-busy" role="status"><Loader2 class="size-4 animate-spin" /> {{ busyText }}</div>
        </div>

        <div class="pe-foot">
          <div class="pe-tools" role="group" aria-label="Edit">
            <button type="button" class="pe-tool" :disabled="state !== 'ready'" data-photo-turn-left @click="turn(-1)"><RotateCcw class="size-5" /><span>Turn left</span></button>
            <button type="button" class="pe-tool" :disabled="state !== 'ready'" data-photo-turn-right @click="turn(1)"><RotateCw class="size-5" /><span>Turn right</span></button>
            <button type="button" class="pe-tool" :disabled="state !== 'ready'" data-photo-find @click="findPage"><WandSparkles class="size-5" /><span>Find page</span></button>
            <button type="button" class="pe-tool" :class="whole && 'pe-tool-on'" :disabled="state !== 'ready'" :aria-pressed="whole" data-photo-whole @click="keepWhole"><Maximize class="size-5" /><span>Whole photo</span></button>
          </div>

          <div class="pe-tilt">
            <label for="pe-tilt" class="pe-tilt-label">Straighten</label>
            <input
              id="pe-tilt"
              type="range"
              min="-45"
              max="45"
              step="0.5"
              :value="tilt"
              :disabled="state !== 'ready'"
              aria-describedby="pe-tilt-value"
              data-photo-tilt
              @input="setTilt($event.target.value)"
            />
            <button type="button" id="pe-tilt-value" class="pe-tilt-value" :disabled="state !== 'ready' || !tilt" :aria-label="tilt ? `Tilted ${tiltText}: tap to straighten back to 0°` : 'Not tilted'" @click="setTilt(0)">{{ tiltText }}</button>
          </div>

          <p v-if="error" class="pe-msg pe-warn" role="alert" data-photo-error>{{ error }}</p>
          <p v-else-if="note" class="pe-msg" role="status">{{ note }}</p>

          <div class="pe-acts">
            <button type="button" class="pe-cancel" :disabled="state === 'saving'" @click="open = false">Cancel</button>
            <button type="button" class="pe-done" :disabled="state !== 'ready'" :data-busy="state === 'saving'" data-photo-done @click="done">
              <Loader2 v-if="state === 'saving'" class="size-4 animate-spin" /> {{ state === 'saving' ? 'Checking…' : doneText }}
            </button>
          </div>
        </div>
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped>
/* The whole screen. Colours are literal: dark in light and dark mode alike, like the camera. */
.pe {
  display: flex;
  flex-direction: column;
  overflow: hidden;
  color: #fff;
  background: #0b0b0c;
  outline: none;
  padding: max(0.5rem, env(safe-area-inset-top)) 0 max(0.75rem, env(safe-area-inset-bottom));
}
.pe-head { display: flex; flex: none; align-items: center; gap: 0.75rem; height: 3.25rem; padding: 0 1rem; }
.pe-close {
  display: grid; place-items: center; width: 2.75rem; height: 2.75rem; flex: none; border-radius: 999px;
  color: #fff; background: rgb(255 255 255 / 0.08); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.14);
}
.pe-close:hover { background: rgb(255 255 255 / 0.14); }
.pe-close:disabled { opacity: 0.5; }

.pe-stage { position: relative; min-height: 0; flex: 1 1 auto; overflow: hidden; touch-action: none; user-select: none; -webkit-user-select: none; }
.pe-img { position: absolute; max-width: none; transform-origin: 50% 50%; pointer-events: none; image-orientation: from-image; }
.pe-over { position: absolute; overflow: visible; touch-action: none; cursor: crosshair; }
.pe-handle { fill: #fff; stroke: #0f766e; stroke-width: 2; vector-effect: non-scaling-stroke; cursor: grab; outline: none; filter: drop-shadow(0 1px 3px rgb(0 0 0 / 0.6)); }
.pe-handle:focus-visible { stroke: #fcd34d; stroke-width: 4; }
.pe-handle-on { fill: #5eead4; cursor: grabbing; }
.pe-loupe {
  position: absolute; z-index: 2; width: 112px; height: 112px; overflow: hidden; border-radius: 999px;
  background: #000; box-shadow: 0 0 0 3px #fff, 0 8px 24px rgb(0 0 0 / 0.6); pointer-events: none;
}
.pe-loupe-lines { position: absolute; overflow: visible; }
.pe-cross { position: absolute; left: 50%; top: 50%; width: 22px; height: 22px; transform: translate(-50%, -50%); }
.pe-cross::before, .pe-cross::after { content: ''; position: absolute; background: #fcd34d; box-shadow: 0 0 2px rgb(0 0 0 / 0.8); }
.pe-cross::before { left: 50%; top: 0; bottom: 0; width: 2px; transform: translateX(-50%); }
.pe-cross::after { top: 50%; left: 0; right: 0; height: 2px; transform: translateY(-50%); }
.pe-busy {
  position: absolute; left: 50%; bottom: 1rem; z-index: 3; display: inline-flex; align-items: center; gap: 0.5rem; transform: translateX(-50%);
  white-space: nowrap; border-radius: 999px; padding: 0.5rem 0.9rem; font-size: 0.8rem; font-weight: 600;
  background: rgb(0 0 0 / 0.7); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.2);
}

.pe-foot { flex: none; width: 100%; max-width: 32rem; margin: 0 auto; padding: 0.5rem 1rem 0; }
.pe-tools { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 0.4rem; }
.pe-tool {
  display: flex; min-width: 0; flex-direction: column; align-items: center; gap: 0.25rem; border-radius: 0.9rem; padding: 0.5rem 0.25rem;
  font-size: 0.68rem; font-weight: 600; line-height: 1.15; color: rgb(255 255 255 / 0.88); background: rgb(255 255 255 / 0.07);
  transition: background-color 0.15s ease, transform 0.1s ease;
}
.pe-tool span { max-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.pe-tool:hover { background: rgb(255 255 255 / 0.13); }
.pe-tool:active { transform: scale(0.96); }
.pe-tool:disabled { opacity: 0.45; }
.pe-tool-on { color: #0b1f1d; background: #5eead4; }
.pe-tool-on:hover { background: #99f6e4; }

.pe-tilt { display: grid; grid-template-columns: auto 1fr 3.25rem; align-items: center; gap: 0.75rem; margin-top: 0.75rem; }
.pe-tilt-label { font-size: 0.75rem; font-weight: 600; color: rgb(255 255 255 / 0.75); }
.pe-tilt input { width: 100%; height: 2rem; accent-color: #5eead4; background: transparent; }
.pe-tilt-value { height: 1.9rem; border-radius: 0.6rem; font-size: 0.78rem; font-weight: 700; font-variant-numeric: tabular-nums; color: #fff; background: rgb(255 255 255 / 0.08); }
.pe-tilt-value:disabled { color: rgb(255 255 255 / 0.55); background: transparent; }

.pe-msg { margin-top: 0.6rem; font-size: 0.78rem; line-height: 1.4; text-align: center; color: rgb(255 255 255 / 0.8); }
.pe-warn { color: #fcd34d; }

.pe-acts { display: grid; grid-template-columns: auto 1fr; gap: 0.6rem; margin-top: 0.75rem; }
.pe-cancel { height: 3rem; border-radius: 1rem; padding: 0 1.25rem; font-size: 0.9rem; font-weight: 600; color: #fff; background: rgb(255 255 255 / 0.1); }
.pe-cancel:hover { background: rgb(255 255 255 / 0.16); }
.pe-cancel:disabled { opacity: 0.5; }
.pe-done {
  display: inline-flex; height: 3rem; align-items: center; justify-content: center; gap: 0.5rem; border-radius: 1rem;
  font-size: 0.95rem; font-weight: 700; color: #0b1f1d; background: #5eead4; transition: background-color 0.15s ease, opacity 0.15s ease;
}
.pe-done:hover { background: #99f6e4; }
.pe-done:disabled { opacity: 0.6; }
.pe-close:focus-visible, .pe-tool:focus-visible, .pe-tilt-value:focus-visible, .pe-cancel:focus-visible, .pe-done:focus-visible, .pe-tilt input:focus-visible { outline: 2px solid #fcd34d; outline-offset: 2px; }

@media (min-height: 760px) {
  .pe-tool { padding: 0.65rem 0.25rem; font-size: 0.72rem; }
}

.pe-enter-active, .pe-leave-active { transition: opacity 0.2s ease; }
.pe-enter-from, .pe-leave-to { opacity: 0; }
</style>
