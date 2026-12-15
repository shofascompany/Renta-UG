<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import { FileWarning, RefreshCw } from '@lucide/vue'

// The pages of a document (the tenancy agreement) in the viewer (components/DocViewer.vue), one page per screen:
// - Each page on its own, as large as the screen allows. Scrolling moves one whole page at a time (it snaps).
// - Two fingers pinching out / in zoom that page in / out (up to 4×); zoomed in, one finger moves around the page
//   and the pages don't scroll until it is zoomed back out. Double-tap zooms in there, or back out.
//   Computers: Ctrl + wheel (a trackpad pinch), double-click, and dragging with the mouse.
// - While the pages scroll, a marker at the side shows the page number, as far down the side as that page is in the
//   document; it fades away once scrolling stops.
// PDF pages are drawn by pdf.js: the page on screen and the ones next to it, sharper when zoomed in. Photos show as
// they are.
//   pages: [{ key, item, kind: 'pdf' | 'image' | 'loading' | 'error', doc?, n?, w?, h? (pdf), url? (image), label? }]
//   start: the page shown first (from 0)
//   emits page (the one on screen, from 0), zoom (once a zoom settles), retry (item), failed (item: a photo that
//   couldn't load)
// The browser's own zoom is off in the app (index.html), so pinching is handled here.
const props = defineProps({
  pages: { type: Array, default: () => [] },
  start: { type: Number, default: 0 },
})
const emit = defineEmits(['page', 'zoom', 'retry', 'failed'])

const MARGIN = 8 // around a page (px)
const MAX_ZOOM = 4
const STEPS = [1, 1.5, 2, 3, 4] // the + / − buttons
const TAP_ZOOM = 2.5
const MAX_PIXELS = 16_000_000 // the most a phone is asked to draw for one page

const scroller = ref(null)
const box = reactive({ w: 0, h: 0 }) // the screen area of one page
const current = ref(0)
const view = reactive({ page: -1, z: 1, tx: 0, ty: 0 }) // the zoomed page (-1: none), its zoom and how far it moved
const zoomed = computed(() => view.page >= 0)
const natural = reactive({}) // photo key → its size { w, h }
const ready = reactive({}) // page key → drawn / loaded (its spinner goes)
const marker = reactive({ on: false, progress: 0 })
const canvases = {} // page key → its <canvas>
const drawnAs = {} // page key → the size it was drawn at
const jobs = {} // page key → { spec, task } being drawn

const clamp = (v, a, b) => Math.min(b, Math.max(a, v))
const now = () => performance.now()
const reduceMotion = () => window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false
const isPage = (p) => p?.kind === 'pdf' || p?.kind === 'image'
const canZoom = computed(() => isPage(props.pages[view.page >= 0 ? view.page : current.value]))

// ── Sizes: a page as large as the screen allows, in the middle ──
function sizeOf(i) {
  const p = props.pages[i]
  if (p?.kind === 'pdf' && p.w && p.h) return { w: p.w, h: p.h }
  return (p && natural[p.key]) || { w: 1, h: Math.SQRT2 } // a photo still loading: an A4 page
}
function fit(i) {
  const s = sizeOf(i)
  const k = Math.max(0, Math.min((box.w - 2 * MARGIN) / s.w, (box.h - 2 * MARGIN) / s.h))
  const w = s.w * k
  const h = s.h * k
  return { left: (box.w - w) / 2, top: (box.h - h) / 2, w, h }
}
function sheetStyle(i) {
  const f = fit(i)
  const s = { left: `${f.left}px`, top: `${f.top}px`, width: `${f.w}px`, height: `${f.h}px` }
  if (view.page === i) s.transform = `translate(${view.tx}px, ${view.ty}px) scale(${view.z})`
  return s
}

// How far a zoomed page can move: no gap at an edge; smaller than the screen that way, it stays in the middle
function limits(i, z) {
  const f = fit(i)
  const range = (start, size, screen) => {
    const big = size * z
    if (big <= screen) {
      const mid = (screen - big) / 2 - start
      return [mid, mid]
    }
    return [screen - big - start, -start]
  }
  const [x0, x1] = range(f.left, f.w, box.w)
  const [y0, y1] = range(f.top, f.h, box.h)
  return { x0, x1, y0, y1 }
}
// Past an edge while a finger holds it: it gives a little, then springs back
const give = (v, a, b) => (v < a ? a - (a - v) * 0.35 : v > b ? b + (v - b) * 0.35 : v)
// The move that keeps the point of the page under (fx, fy) where it is, at zoom z
function around(i, z, fx, fy, from = view) {
  const f = fit(i)
  const ux = (fx - f.left - from.tx) / from.z
  const uy = (fy - f.top - from.ty) / from.z
  return { tx: fx - f.left - ux * z, ty: fy - f.top - uy * z }
}
function kept(i, z, t) {
  const l = limits(i, z)
  return { z, tx: clamp(t.tx, l.x0, l.x1), ty: clamp(t.ty, l.y0, l.y1) }
}

// ── The page on screen ──
function setCurrent(i) {
  if (i === current.value) return
  current.value = i
  emit('page', i)
}
let quietUntil = 0 // scrolled by the viewer itself (opening at a page, a new screen size): no marker
let markerTimer = null
function onScroll() {
  const el = scroller.value
  if (!el || !box.h || zoomed.value) return
  setCurrent(clamp(Math.round(el.scrollTop / box.h), 0, Math.max(0, props.pages.length - 1)))
  if (now() < quietUntil || props.pages.length < 2) return
  const room = el.scrollHeight - el.clientHeight
  marker.progress = room > 0 ? clamp(el.scrollTop / room, 0, 1) : 0
  marker.on = true
  clearTimeout(markerTimer)
  markerTimer = setTimeout(() => (marker.on = false), 900)
}
function hideMarker() {
  clearTimeout(markerTimer)
  marker.on = false
}
function scrollQuietly(top) {
  const el = scroller.value
  if (!el) return
  quietUntil = now() + 200
  el.scrollTop = top
}

let moved = false // the person has scrolled or zoomed: the first page shown is theirs to change
function toStart() {
  if (moved || !box.h || !props.pages.length) return
  const i = clamp(props.start, 0, props.pages.length - 1)
  scrollQuietly(i * box.h)
  setCurrent(i)
}

function go(i) {
  if (zoomed.value || !box.h || !props.pages.length) return
  moved = true
  scroller.value?.scrollTo({ top: clamp(i, 0, props.pages.length - 1) * box.h, behavior: reduceMotion() ? 'instant' : 'smooth' })
}

// ── Zoom ──
// Zooming a page: the pages stop scrolling, and that page fills the screen exactly (a scroll may have been under way)
function beginZoom(i) {
  if (view.page === i) return true
  if (!isPage(props.pages[i]) || !box.h) return false
  const el = scroller.value
  el.style.overflowY = 'hidden'
  el.style.touchAction = 'none'
  scrollQuietly(i * box.h)
  setCurrent(i)
  Object.assign(view, { page: i, z: 1, tx: 0, ty: 0 })
  moved = true
  hideMarker()
  return true
}
// Back to the whole page: the pages scroll again
function unzoom() {
  const i = view.page
  stopMotion()
  Object.assign(view, { page: -1, z: 1, tx: 0, ty: 0 })
  const el = scroller.value
  if (el) {
    el.style.overflowY = ''
    el.style.touchAction = ''
  }
  emit('zoom', 1)
  if (i >= 0) draw(i) // drawn at its normal size again (gives the memory back)
}
function zoomSettled() {
  emit('zoom', view.z)
  draw(view.page) // sharp at this zoom
}

let anim = 0
let glideAnim = 0
function stopMotion() {
  cancelAnimationFrame(anim)
  cancelAnimationFrame(glideAnim)
  anim = glideAnim = 0
}
function tweenTo(target, done) {
  stopMotion()
  const from = { z: view.z, tx: view.tx, ty: view.ty }
  const ms = reduceMotion() ? 0 : 220
  const t0 = now()
  const step = (t) => {
    const k = ms ? clamp((t - t0) / ms, 0, 1) : 1
    const e = 1 - (1 - k) ** 3
    view.z = from.z + (target.z - from.z) * e
    view.tx = from.tx + (target.tx - from.tx) * e
    view.ty = from.ty + (target.ty - from.ty) * e
    if (k < 1) anim = requestAnimationFrame(step)
    else {
      anim = 0
      done?.()
    }
  }
  anim = requestAnimationFrame(step)
}
const zoomOut = () => tweenTo({ z: 1, tx: 0, ty: 0 }, unzoom)
// After a gesture: zoomed out past the whole page → the whole page; at most 4×; never past an edge
function settle(fx = box.w / 2, fy = box.h / 2) {
  const i = view.page
  if (i < 0) return
  if (view.z <= 1.01) return zoomOut()
  const z = Math.min(view.z, MAX_ZOOM)
  tweenTo(kept(i, z, z === view.z ? view : around(i, z, fx, fy)), zoomSettled)
}
function zoomTo(i, z, fx, fy) {
  if (z <= 1) return view.page >= 0 && zoomOut()
  if (!beginZoom(i)) return
  tweenTo(kept(i, z, around(i, z, fx, fy)), zoomSettled)
}
function toggleZoomAt(fx, fy) {
  if (view.page >= 0 && view.z > 1.01) return zoomOut()
  zoomTo(view.page >= 0 ? view.page : current.value, TAP_ZOOM, fx, fy)
}
// The + / − buttons: the next step, around the middle of the screen
function zoomStep(dir) {
  const i = view.page >= 0 ? view.page : current.value
  const z0 = view.page === i ? view.z : 1
  const z = dir > 0 ? (STEPS.find((s) => s > z0 + 0.01) ?? MAX_ZOOM) : ([...STEPS].reverse().find((s) => s < z0 - 0.01) ?? 1)
  zoomTo(i, z, box.w / 2, box.h / 2)
}

// A zoomed page let go while moving: it glides on and slows down
function glide(i, v) {
  const l = limits(i, view.z)
  const past = view.tx < l.x0 || view.tx > l.x1 || view.ty < l.y0 || view.ty > l.y1
  if (past || reduceMotion() || Math.hypot(v.x, v.y) < 0.05) return settle()
  let last = now()
  const step = (t) => {
    const dt = Math.min(32, t - last)
    last = t
    view.tx = clamp(view.tx + v.x * dt, l.x0, l.x1)
    view.ty = clamp(view.ty + v.y * dt, l.y0, l.y1)
    const k = 0.995 ** dt
    v = { x: v.x * k, y: v.y * k }
    if (Math.hypot(v.x, v.y) > 0.02) glideAnim = requestAnimationFrame(step)
    else {
      glideAnim = 0
      zoomSettled()
    }
  }
  glideAnim = requestAnimationFrame(step)
}
function speed(track) {
  const last = track.at(-1)
  const first = track.find((p) => last.t - p.t <= 100) ?? last
  const dt = last.t - first.t
  return dt > 0 ? { x: (last.x - first.x) / dt, y: (last.y - first.y) / dt } : { x: 0, y: 0 }
}

// ── Fingers ──
// One finger, not zoomed: the browser scrolls (and snaps). Two fingers: pinch. One finger on a zoomed page: move it.
const at = (p) => {
  const r = scroller.value.getBoundingClientRect()
  return { x: p.clientX - r.left, y: p.clientY - r.top }
}
let g = null // the gesture under way
let tap = null // a finger that may turn out to be a tap
let lastTap = null
let lastTouch = 0
let lastPinch = 0
function startPinch(e) {
  const i = view.page >= 0 ? view.page : current.value
  if (!beginZoom(i)) return (g = null)
  stopMotion()
  const a = at(e.touches[0])
  const b = at(e.touches[1])
  const m = { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 }
  g = { type: 'pinch', i, d0: Math.hypot(a.x - b.x, a.y - b.y) || 1, from: { z: view.z, tx: view.tx, ty: view.ty }, m0: m, m }
  lastPinch = now()
}
function startPan(touch, time) {
  const a = at(touch)
  g = { type: 'pan', i: view.page, start: a, tx0: view.tx, ty0: view.ty, track: [{ ...a, t: time }] }
}
function onTouchStart(e) {
  moved = true
  lastTouch = now()
  if (e.touches.length >= 2) {
    tap = lastTap = null
    startPinch(e)
  } else if (e.touches.length === 1) {
    tap = { ...at(e.touches[0]), t: e.timeStamp }
    if (view.page >= 0) {
      stopMotion()
      startPan(e.touches[0], e.timeStamp)
    } else g = null
  }
}
function onTouchMove(e) {
  if (tap && e.touches.length === 1) {
    const a = at(e.touches[0])
    if (Math.hypot(a.x - tap.x, a.y - tap.y) > 10) tap = null
  }
  if (!g) return
  if (g.type === 'pinch' && e.touches.length >= 2) {
    const a = at(e.touches[0])
    const b = at(e.touches[1])
    const m = { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 }
    let z = (g.from.z * Math.hypot(a.x - b.x, a.y - b.y)) / g.d0
    z = z < 1 ? Math.max(0.5, 1 - (1 - z) * 0.5) : z > MAX_ZOOM ? MAX_ZOOM + (z - MAX_ZOOM) * 0.3 : z
    // The point of the page first between the fingers stays between them, and moves with them
    const f = fit(g.i)
    const ux = (g.m0.x - f.left - g.from.tx) / g.from.z
    const uy = (g.m0.y - f.top - g.from.ty) / g.from.z
    Object.assign(view, { z, tx: m.x - f.left - ux * z, ty: m.y - f.top - uy * z })
    g.m = m
  } else if (g.type === 'pan' && e.touches.length === 1) {
    const a = at(e.touches[0])
    const l = limits(g.i, view.z)
    view.tx = give(g.tx0 + a.x - g.start.x, l.x0, l.x1)
    view.ty = give(g.ty0 + a.y - g.start.y, l.y0, l.y1)
    g.track.push({ ...a, t: e.timeStamp })
    if (g.track.length > 8) g.track.shift()
  }
}
function onTouchEnd(e) {
  lastTouch = now()
  if (g?.type === 'pinch') {
    lastPinch = now()
    if (e.touches.length >= 2) startPinch(e) // a third finger lifted: the other two go on pinching
    else if (e.touches.length === 1 && view.z > 1.01) startPan(e.touches[0], e.timeStamp) // one finger stays: it moves the page
    else {
      const m = g.m
      g = null
      settle(m.x, m.y)
    }
  } else if (g?.type === 'pan' && !e.touches.length) {
    const { i, track } = g
    g = null
    glide(i, speed(track))
  }
  if (e.touches.length) return
  // Two quick taps in the same place: zoom in there, or back out
  if (tap && e.timeStamp - tap.t < 300) {
    if (lastTap && tap.t - lastTap.t < 400 && Math.hypot(tap.x - lastTap.x, tap.y - lastTap.y) < 40) {
      lastTap = null
      toggleZoomAt(tap.x, tap.y)
    } else lastTap = tap
  } else lastTap = null
  tap = null
}

// ── Mouse and trackpad (computers) ──
function onDblClick(e) {
  if (now() - lastTouch < 700 || now() - lastPinch < 400) return // a finger's double-tap: done above
  const p = at(e)
  toggleZoomAt(p.x, p.y)
}
let drag = null
function onPointerDown(e) {
  if (e.pointerType !== 'mouse' || e.button !== 0 || view.page < 0) return
  stopMotion()
  drag = { id: e.pointerId, x: e.clientX, y: e.clientY, tx0: view.tx, ty0: view.ty }
  scroller.value.setPointerCapture?.(e.pointerId)
}
function onPointerMove(e) {
  if (drag?.id !== e.pointerId) return
  const l = limits(view.page, view.z)
  view.tx = clamp(drag.tx0 + e.clientX - drag.x, l.x0, l.x1)
  view.ty = clamp(drag.ty0 + e.clientY - drag.y, l.y0, l.y1)
}
function onPointerUp(e) {
  if (drag?.id !== e.pointerId) return
  drag = null
  zoomSettled()
}
let wheelTimer = null
function onWheel(e) {
  const unit = e.deltaMode === 1 ? 16 : e.deltaMode === 2 ? box.h : 1
  if (e.ctrlKey) {
    // A trackpad pinch (or Ctrl + wheel): zoom around the pointer
    e.preventDefault()
    const p = at(e)
    const i = view.page >= 0 ? view.page : current.value
    if (!beginZoom(i)) return
    stopMotion()
    const z = clamp(view.z * Math.exp(-e.deltaY * unit * 0.01), 1, MAX_ZOOM)
    Object.assign(view, kept(i, z, around(i, z, p.x, p.y)))
    clearTimeout(wheelTimer)
    wheelTimer = setTimeout(() => (view.z <= 1.01 ? unzoom() : zoomSettled()), 200)
  } else if (view.page >= 0) {
    // Zoomed: the wheel moves around the page
    e.preventDefault()
    const l = limits(view.page, view.z)
    view.tx = clamp(view.tx - e.deltaX * unit, l.x0, l.x1)
    view.ty = clamp(view.ty - e.deltaY * unit, l.y0, l.y1)
    clearTimeout(wheelTimer)
    wheelTimer = setTimeout(zoomSettled, 200)
  } else moved = true
}

// ── Drawing the PDF pages: the one on screen first, then the ones next to it ──
function setCanvas(key, el) {
  if (el) canvases[key] = el
  else if (canvases[key]) delete canvases[key]
}
async function draw(i) {
  const p = props.pages[i]
  const canvas = p && canvases[p.key]
  if (p?.kind !== 'pdf' || !canvas || !box.w) return
  const f = fit(i)
  if (f.w < 1 || f.h < 1) return
  const z = view.page === i ? Math.min(view.z, MAX_ZOOM) : 1
  // Sharp on the screen (up to twice its pixels, times the zoom), never more than a phone can draw
  let ratio = Math.min(window.devicePixelRatio || 1, 2) * z
  if (f.w * f.h * ratio * ratio > MAX_PIXELS) ratio = Math.sqrt(MAX_PIXELS / (f.w * f.h))
  const spec = `${Math.round(f.w)}x${Math.round(f.h)}@${ratio.toFixed(2)}`
  if (drawnAs[p.key] === spec || jobs[p.key]?.spec === spec) return
  jobs[p.key]?.task?.cancel()
  const job = { spec, task: null }
  jobs[p.key] = job
  try {
    const page = await p.doc.getPage(p.n)
    if (jobs[p.key] !== job) return
    const vp = page.getViewport({ scale: (f.w / p.w) * ratio })
    // Drawn aside, then copied in at once: the page on screen never goes blank while it is drawn again
    const off = document.createElement('canvas')
    off.width = Math.max(1, Math.floor(vp.width))
    off.height = Math.max(1, Math.floor(vp.height))
    job.task = page.render({ canvas: off, viewport: vp })
    await job.task.promise
    if (jobs[p.key] !== job || canvases[p.key] !== canvas) return
    canvas.width = off.width
    canvas.height = off.height
    canvas.getContext('2d').drawImage(off, 0, 0)
    off.width = off.height = 0
    drawnAs[p.key] = spec
    ready[p.key] = true
  } catch {
    /* cancelled (zoomed again, closed): drawn again when needed */
  } finally {
    if (jobs[p.key] === job) delete jobs[p.key]
  }
}
let round = 0
async function drawAround() {
  const mine = ++round
  const c = current.value
  for (const i of [c, c + 1, c - 1, c + 2]) {
    if (mine !== round) return
    await draw(i)
  }
  // Pages far away give their memory back (drawn again when they come near)
  props.pages.forEach((p, i) => {
    const canvas = canvases[p.key]
    if (p.kind !== 'pdf' || !canvas || Math.abs(i - c) <= 3 || !drawnAs[p.key]) return
    jobs[p.key]?.task?.cancel()
    canvas.width = canvas.height = 0
    delete drawnAs[p.key]
    ready[p.key] = false
  })
}
function onImage(p, e) {
  const img = e.target
  if (img.naturalWidth && img.naturalHeight) natural[p.key] = { w: img.naturalWidth, h: img.naturalHeight }
  ready[p.key] = true
}

// ── Size of the screen; new pages ──
let ro = null
function measure() {
  const el = scroller.value
  if (!el) return
  const r = el.getBoundingClientRect()
  if (r.width === box.w && r.height === box.h) return
  const keep = current.value
  const first = !box.h
  if (view.page >= 0) unzoom()
  box.w = r.width
  box.h = r.height
  nextTick(() => {
    if (first || !moved) toStart()
    else scrollQuietly(keep * box.h)
    drawAround()
  })
}
watch(
  () => props.pages,
  (list) => {
    const keys = new Set(list.map((p) => p.key))
    for (const k of Object.keys(jobs)) if (!keys.has(k)) jobs[k]?.task?.cancel()
    for (const k of Object.keys(drawnAs)) if (!keys.has(k)) delete drawnAs[k]
    if (view.page >= 0 && !isPage(list[view.page])) unzoom()
    if (current.value > list.length - 1) setCurrent(Math.max(0, list.length - 1))
    nextTick(() => {
      toStart()
      drawAround()
    })
  },
)
watch(() => props.start, () => nextTick(toStart))
watch(current, () => drawAround())

// Fingers: only listened to (passive), so the browser scrolls the pages at once even while a page is being drawn.
// Nothing needs stopping: zoomed, the pages can't scroll (overflow hidden, touch-action none). The wheel isn't
// passive: Ctrl + wheel would otherwise zoom the whole app on a computer.
const listeners = [
  ['touchstart', onTouchStart, true],
  ['touchmove', onTouchMove, true],
  ['touchend', onTouchEnd, true],
  ['touchcancel', onTouchEnd, true],
  ['wheel', onWheel, false],
]
onMounted(() => {
  const el = scroller.value
  for (const [type, fn, passive] of listeners) el.addEventListener(type, fn, { passive })
  ro = new ResizeObserver(measure)
  ro.observe(el)
  measure()
  emit('page', current.value)
})
onBeforeUnmount(() => {
  const el = scroller.value
  for (const [type, fn] of listeners) el?.removeEventListener(type, fn)
  ro?.disconnect()
  stopMotion()
  clearTimeout(markerTimer)
  clearTimeout(wheelTimer)
  round++
  Object.values(jobs).forEach((j) => j.task?.cancel())
})

defineExpose({ go, next: () => go(current.value + 1), prev: () => go(current.value - 1), zoomStep, canZoom })
</script>

<template>
  <div class="dp">
    <div
      ref="scroller"
      class="dp-scroll"
      :class="zoomed && 'dp-zoomed'"
      data-doc-pages
      @scroll.passive="onScroll"
      @dblclick="onDblClick"
      @pointerdown="onPointerDown"
      @pointermove="onPointerMove"
      @pointerup="onPointerUp"
      @pointercancel="onPointerUp"
    >
      <div v-for="(p, i) in pages" :key="p.key" class="dp-slot" :data-doc-page="i + 1">
        <div v-if="p.kind === 'loading'" class="dp-state" role="status"><span class="dp-spin" /> {{ p.label || 'Opening…' }}</div>
        <div v-else-if="p.kind === 'error'" class="dp-state" role="alert">
          <FileWarning class="size-9 opacity-80" />
          <p class="font-semibold">{{ p.label || "It couldn't open" }}</p>
          <p class="text-sm opacity-70">Check your internet connection and try again.</p>
          <button type="button" class="dp-retry" @click="emit('retry', p.item)"><RefreshCw class="size-4" /> Try again</button>
        </div>
        <div v-else class="dp-sheet" :style="sheetStyle(i)" data-doc-sheet>
          <img
            v-if="p.kind === 'image'"
            :src="p.url"
            :alt="`Page ${i + 1} of ${pages.length}`"
            class="dp-fill"
            draggable="false"
            decoding="async"
            @load="onImage(p, $event)"
            @error="emit('failed', p.item)"
          />
          <canvas v-else :ref="(el) => setCanvas(p.key, el)" class="dp-fill" role="img" :aria-label="`Page ${i + 1} of ${pages.length}`" />
          <span v-if="!ready[p.key]" class="dp-spin dp-sheet-spin" aria-hidden="true" />
        </div>
      </div>
    </div>

    <!-- While scrolling: the page number, at that page's place down the side -->
    <div v-if="pages.length > 1" class="dp-bar" :class="marker.on && 'on'" aria-hidden="true" data-doc-page-bar>
      <span class="dp-track" />
      <span class="dp-mark" :style="{ '--p': marker.progress }" data-doc-page-marker>{{ current + 1 }} / {{ pages.length }}</span>
    </div>
  </div>
</template>

<style scoped>
.dp { position: absolute; inset: 0; overflow: hidden; }
/* One page per screen: scrolling snaps to each page, one at a time */
.dp-scroll {
  position: absolute;
  inset: 0;
  overflow-x: hidden;
  overflow-y: auto;
  overscroll-behavior: contain;
  scroll-snap-type: y mandatory;
  touch-action: pan-y;
  scrollbar-width: none;
  outline: none;
  -webkit-overflow-scrolling: touch;
}
.dp-scroll::-webkit-scrollbar { display: none; }
.dp-zoomed { cursor: grab; }
.dp-zoomed:active { cursor: grabbing; }
.dp-slot { position: relative; height: 100%; overflow: hidden; scroll-snap-align: start; scroll-snap-stop: always; }
.dp-sheet {
  position: absolute;
  overflow: hidden;
  transform-origin: 0 0;
  border-radius: 0.25rem;
  background: #fff;
  box-shadow: 0 12px 34px -14px rgb(0 0 0 / 0.7);
  user-select: none;
  -webkit-user-select: none;
  -webkit-touch-callout: none;
}
.dp-fill { display: block; width: 100%; height: 100%; object-fit: contain; -webkit-user-drag: none; }
.dp-state { display: flex; height: 100%; flex-direction: column; align-items: center; justify-content: center; gap: 0.5rem; padding: 1.5rem; text-align: center; color: rgb(255 255 255 / 0.9); }
.dp-retry { display: inline-flex; align-items: center; gap: 0.4rem; margin-top: 0.5rem; min-height: 2.5rem; padding: 0 1.1rem; border-radius: 999px; font-size: 0.85rem; font-weight: 600; color: #fff; background: rgb(255 255 255 / 0.14); }
.dp-retry:focus-visible { outline: 2px solid #5eead4; outline-offset: 2px; }
.dp-spin { display: inline-block; width: 1.25rem; height: 1.25rem; border-radius: 999px; border: 2px solid rgb(255 255 255 / 0.3); border-top-color: #fff; animation: dp-spin 0.8s linear infinite; }
.dp-sheet-spin { position: absolute; top: 50%; left: 50%; margin: -0.625rem 0 0 -0.625rem; border-color: rgb(15 23 42 / 0.15); border-top-color: #0f766e; }
@keyframes dp-spin { to { transform: rotate(360deg); } }

/* The page marker: shown only while scrolling */
.dp-bar { position: absolute; top: 0; right: 0; bottom: 0; width: 4.5rem; pointer-events: none; opacity: 0; transition: opacity 0.3s ease 0.1s; }
.dp-bar.on { opacity: 1; transition-delay: 0s; transition-duration: 0.15s; }
.dp-track { position: absolute; top: 0.75rem; right: 0.6rem; bottom: 0.75rem; width: 3px; border-radius: 999px; background: rgb(100 116 139 / 0.5); }
.dp-mark {
  position: absolute;
  top: calc(0.75rem + (100% - 1.5rem - 2rem) * var(--p, 0));
  right: 0.45rem;
  display: grid;
  height: 2rem;
  min-width: 3.4rem;
  place-items: center;
  padding: 0 0.65rem;
  border-radius: 999px;
  font-size: 0.8rem;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
  color: #fff;
  background: #0f766e;
  box-shadow: 0 0 0 1px rgb(255 255 255 / 0.25), 0 8px 20px -6px rgb(0 0 0 / 0.65);
}
@media (prefers-reduced-motion: reduce) {
  .dp-spin { animation-duration: 2s; }
  .dp-bar, .dp-bar.on { transition: none; }
}
</style>
