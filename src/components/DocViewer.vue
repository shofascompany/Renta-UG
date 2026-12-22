<script setup>
import { computed, markRaw, nextTick, onBeforeUnmount, reactive, ref, shallowReactive, watch } from 'vue'
import { X, ZoomIn, ZoomOut, FileText, EllipsisVertical, Download, Loader2 } from '@lucide/vue'
import { holdPage } from '@/lib/pageScroll'
import { openPdf } from '@/lib/pdfjs'
import { saveFile } from '@/lib/saveFile'
import { useAnchoredMenu } from '@/composables/useAnchoredMenu'
import DocPages from '@/components/DocPages.vue'

// Photos and PDFs opened inside the app, full screen (the tenancy agreement, for landlords and tenants; the pages
// about to be uploaded): nothing opens in the browser or leaves the app. Every page on its own, one per screen:
// scrolling moves to the next page, pinching zooms in and out, and the page number shows at the side while
// scrolling (components/DocPages.vue). A PDF is its pages; a photo is one page; several files follow one another.
//   items: [{ name, kind: 'image' | 'pdf', url?, load?: () => Promise<url | null>, saveAs? }]   (load: a private link,
//          asked for when the file is opened; saveAs: the file's name when it is downloaded)
//   start: the file shown first
//   actions: [{ key, label, icon?, tone? (classes for the icon's disc), danger?, run }]: a ⋮ menu next to the zoom
//            buttons (the landlord's tenancy agreement: Change, Delete). None: no ⋮.
//   downloadable: a download icon at the top (the landlord's tenancy agreement): the file on screen is saved to the
//            device, named item.saveAs (or its name)
//   primary: { label, run }: one big button at the bottom ("Use this agreement"); it closes the viewer, then runs
// Colours are literal: the viewer is dark in light and dark mode alike.
const open = defineModel({ type: Boolean, default: false })
const props = defineProps({
  items: { type: Array, default: () => [] },
  start: { type: Number, default: 0 },
  title: { type: String, default: '' },
  actions: { type: Array, default: () => [] },
  downloadable: Boolean,
  primary: { type: Object, default: null },
})

// ── The ⋮ menu: while it is open, the keys are its own (Escape closes only it; the arrows move in it) ──
const menuOpen = ref(false)
const menuAnchor = ref(null)
const menuPanel = ref(null)
const { style: menuStyle, upwards: menuUp } = useAnchoredMenu(menuOpen, menuAnchor, menuPanel, { align: 'right' })
function pick(a) {
  menuOpen.value = false
  a.run?.()
}

const LINK_LIFE = 50 * 60_000 // private links work for an hour: older ones are asked for again
const links = reactive({}) // item → { url, at } | { failed: true }; missing while loading
const pdfs = shallowReactive({}) // item → { status: 'loading' | 'ready' | 'error', id, doc?, sizes?, close? }
const page = ref(0) // the page on screen
const zoom = ref(1)
const card = ref(null)
const pagesView = ref(null)
let gen = 0 // goes up when the viewer has closed or the files changed: work still under way for the old ones stops
let opened = 0 // tells PDFs opened again apart

async function fetchLink(i) {
  const it = props.items[i]
  if (!it) return null
  if (links[i]?.url) return links[i].url
  const mine = gen
  delete links[i]
  try {
    const url = it.url ?? (await it.load?.())
    if (mine !== gen) return null
    links[i] = url ? { url, at: Date.now() } : { failed: true }
  } catch {
    if (mine === gen) links[i] = { failed: true }
  }
  return links[i]?.url ?? null
}

// A file: its link, then (a PDF) the document and the size of each of its pages
async function load(i) {
  const url = await fetchLink(i)
  if (!url || props.items[i]?.kind !== 'pdf' || pdfs[i]) return
  const mine = gen
  const id = ++opened
  pdfs[i] = markRaw({ status: 'loading', id })
  let pdf = null
  try {
    pdf = await openPdf(url)
    if (mine !== gen) return pdf.close()
    const doc = await pdf.task.promise
    const sizes = []
    for (let n = 1; n <= doc.numPages; n++) {
      const vp = (await doc.getPage(n)).getViewport({ scale: 1 })
      sizes.push({ w: vp.width, h: vp.height })
    }
    if (mine !== gen) return pdf.close()
    pdfs[i] = markRaw({ status: 'ready', id, doc: markRaw(doc), sizes, close: pdf.close })
  } catch {
    pdf?.close()
    if (mine === gen) pdfs[i] = markRaw({ status: 'error', id })
  }
}
const loadAll = () => props.items.forEach((_, i) => load(i))

// Everything let go (closed, or new files): open PDFs are freed; fresh links are kept for next time
function letGo({ links: allLinks = false } = {}) {
  gen++
  for (const k of Object.keys(pdfs)) {
    pdfs[k]?.close?.()
    delete pdfs[k]
  }
  for (const k of Object.keys(links)) {
    if (allLinks || links[k]?.failed || Date.now() - (links[k]?.at ?? 0) > LINK_LIFE) delete links[k]
  }
}
function retry(i) {
  pdfs[i]?.close?.()
  delete pdfs[i]
  delete links[i]
  load(i)
}
function failed(i) {
  links[i] = { failed: true } // a photo that didn't load: "Try again" asks for its link again
}

// Every page of every file, in order
const pages = computed(() => {
  const out = []
  props.items.forEach((it, i) => {
    const l = links[i]
    if (l?.failed) return out.push({ key: `e${i}`, item: i, kind: 'error' })
    if (it.kind === 'pdf') {
      const p = pdfs[i]
      if (p?.status === 'error') return out.push({ key: `e${i}`, item: i, kind: 'error', label: "The PDF couldn't open" })
      if (p?.status !== 'ready') return out.push({ key: `l${i}`, item: i, kind: 'loading', label: l ? 'Opening the PDF…' : 'Opening…' })
      p.sizes.forEach((s, n) => out.push({ key: `p${i}.${p.id}-${n + 1}`, item: i, kind: 'pdf', doc: p.doc, n: n + 1, w: s.w, h: s.h }))
      return
    }
    if (!l) return out.push({ key: `l${i}`, item: i, kind: 'loading' })
    out.push({ key: `i${i}-${l.url}`, item: i, kind: 'image', url: l.url })
  })
  return out
})
const startItem = computed(() => Math.min(Math.max(0, props.start), Math.max(0, props.items.length - 1)))
const startPage = computed(() => Math.max(0, pages.value.findIndex((p) => p.item === startItem.value)))
const onPage = computed(() => pages.value[page.value] ?? null)
const allShown = computed(() => pages.value.every((p) => p.kind === 'pdf' || p.kind === 'image'))
const counter = computed(() => (allShown.value && pages.value.length > 1 ? `Page ${page.value + 1} of ${pages.value.length}` : ''))
const canZoom = computed(() => onPage.value?.kind === 'pdf' || onPage.value?.kind === 'image')

// ── Download (the icon at the top): the file on screen, saved to the device ──
const saving = ref(false)
const saveError = ref('')
let saveTimer = null
async function download() {
  if (saving.value) return
  const i = onPage.value?.item ?? startItem.value
  const it = props.items[i]
  if (!it) return
  saving.value = true
  saveError.value = ''
  clearTimeout(saveTimer)
  try {
    const url = await fetchLink(i)
    if (!url) throw new Error('no link')
    const res = await fetch(url)
    if (!res.ok) throw new Error('not saved')
    await saveFile(await res.blob(), it.saveAs || it.name || 'Document')
  } catch {
    saveError.value = "It couldn't be downloaded. Check your internet and try again."
    saveTimer = setTimeout(() => (saveError.value = ''), 5000)
  } finally {
    saving.value = false
  }
}
// The big button at the bottom: the viewer closes first, so what it opens shows over the page
function runPrimary() {
  const p = props.primary
  open.value = false
  p?.run?.()
}

// While open: Escape closes this only (not a sheet behind it); the arrow keys turn the pages, + / − zoom; the page
// behind holds still
function onKey(e) {
  if (menuOpen.value) return // the ⋮ menu answers (lib: useAnchoredMenu)
  if (e.key === 'Escape') {
    e.stopPropagation()
    open.value = false
    return
  }
  const v = pagesView.value
  if (!v || e.altKey || e.ctrlKey || e.metaKey) return
  const act = {
    ArrowDown: v.next,
    ArrowRight: v.next,
    PageDown: v.next,
    ArrowUp: v.prev,
    ArrowLeft: v.prev,
    PageUp: v.prev,
    Home: () => v.go(0),
    End: () => v.go(pages.value.length - 1),
    '+': () => v.zoomStep(1),
    '=': () => v.zoomStep(1),
    '-': () => v.zoomStep(-1),
  }[e.key]
  if (!act) return
  e.preventDefault()
  act()
}
let giveBack = null
let opener = null
function hold() {
  if (giveBack) return
  giveBack = holdPage()
  opener = document.activeElement
  window.addEventListener('keydown', onKey, true)
  nextTick(() => card.value?.focus({ preventScroll: true }))
}
function release() {
  if (!giveBack) return
  window.removeEventListener('keydown', onKey, true)
  giveBack()
  giveBack = null
  opener?.focus?.({ preventScroll: true })
  opener = null
}
watch(
  open,
  (v) => {
    if (v) {
      page.value = startPage.value
      zoom.value = 1
      loadAll()
      hold()
    } else {
      menuOpen.value = false
      saveError.value = ''
      release()
    }
  },
  { immediate: true },
)
// New files (a page changed before uploading, a new agreement…): opened again. While open, the same files listed
// again (the list was refreshed) stay as they are.
const sameFiles = (a, b) => (a ?? []).map((it) => `${it.kind}|${it.name}|${it.url ?? ''}`).join('\n') === (b ?? []).map((it) => `${it.kind}|${it.name}|${it.url ?? ''}`).join('\n')
watch(
  () => props.items,
  (list, old) => {
    if (open.value && sameFiles(list, old)) return
    letGo({ links: true })
    if (open.value) loadAll()
  },
)
onBeforeUnmount(() => {
  clearTimeout(saveTimer)
  release()
  letGo()
})
</script>

<template>
  <Teleport to="body">
    <Transition name="dv" @after-leave="letGo()">
      <div v-if="open" ref="card" class="dv fixed inset-0 z-[80]" role="dialog" aria-modal="true" :aria-label="title || 'Document'" tabindex="-1" data-doc-viewer>
        <header class="dv-head">
          <button type="button" class="dv-btn" aria-label="Close" data-doc-viewer-close @click="open = false"><X class="size-5" /></button>
          <div class="min-w-0 flex-1">
            <p class="truncate text-[15px] font-semibold">{{ title || items[onPage?.item ?? 0]?.name }}</p>
            <p v-if="saveError" class="truncate text-xs text-rose-300" role="alert" data-doc-viewer-save-error>{{ saveError }}</p>
            <p v-else-if="counter" class="truncate text-xs text-white/65" data-doc-viewer-counter>{{ counter }}</p>
          </div>
          <div class="flex items-center gap-1.5">
            <button
              v-if="downloadable && items.length"
              type="button"
              class="dv-btn"
              :aria-label="saving ? 'Downloading' : 'Download'"
              title="Download"
              :aria-busy="saving ? 'true' : undefined"
              data-doc-download
              @click="download"
            >
              <Loader2 v-if="saving" class="size-[1.15rem] animate-spin" /><Download v-else class="size-[1.15rem]" />
            </button>
            <button type="button" class="dv-btn" aria-label="Zoom out" :disabled="zoom <= 1" data-doc-zoom-out @click="pagesView?.zoomStep(-1)"><ZoomOut class="size-[1.15rem]" /></button>
            <button type="button" class="dv-btn" aria-label="Zoom in" :disabled="!canZoom || zoom >= 4" data-doc-zoom-in @click="pagesView?.zoomStep(1)"><ZoomIn class="size-[1.15rem]" /></button>
            <span v-if="actions.length" ref="menuAnchor" class="inline-flex">
              <button
                type="button"
                class="dv-btn"
                :class="menuOpen && 'dv-btn-on'"
                aria-label="More options"
                title="More"
                aria-haspopup="menu"
                :aria-expanded="menuOpen ? 'true' : 'false'"
                data-doc-viewer-menu
                @click="menuOpen = !menuOpen"
              >
                <EllipsisVertical class="size-[1.15rem]" />
              </button>
            </span>
          </div>
        </header>

        <!-- The ⋮ menu (pinned under its button; above the viewer) -->
        <Transition name="menu-pop">
          <div v-if="menuOpen && actions.length" ref="menuPanel" class="menu-panel w-56" :class="menuUp && 'menu-up'" :style="[menuStyle, { zIndex: 85 }]" role="menu" :aria-label="`${title || 'Document'}: options`">
            <div class="menu-scroll">
              <button
                v-for="a in actions"
                :key="a.key"
                type="button"
                class="menu-item"
                :class="a.danger && 'menu-item-danger'"
                role="menuitem"
                :data-doc-action="a.key"
                @click="pick(a)"
              >
                <span class="menu-ico" :class="a.tone"><component :is="a.icon" v-if="a.icon" class="size-4" /></span>
                <span class="flex-1 text-left">{{ a.label }}</span>
              </button>
            </div>
          </div>
        </Transition>

        <main class="dv-body">
          <DocPages
            v-if="items.length"
            ref="pagesView"
            :pages="pages"
            :start="startPage"
            @page="page = $event"
            @zoom="zoom = $event"
            @retry="retry"
            @failed="failed"
          />
          <div v-else class="dv-state"><FileText class="size-9 opacity-80" /><p>Nothing to show.</p></div>
        </main>
        <footer v-if="primary" class="dv-foot">
          <button type="button" class="dv-primary" data-doc-primary @click="runPrimary">{{ primary.label }}</button>
        </footer>
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped>
.dv { display: flex; flex-direction: column; color: #fff; background: #0b0f14; outline: none; }
.dv-head { display: flex; flex: none; align-items: center; gap: 0.75rem; padding: max(0.6rem, env(safe-area-inset-top)) 0.75rem 0.6rem; background: rgb(255 255 255 / 0.04); box-shadow: 0 1px 0 rgb(255 255 255 / 0.08); }
.dv-btn { display: grid; width: 2.6rem; height: 2.6rem; flex: none; place-items: center; border-radius: 999px; color: #fff; background: rgb(255 255 255 / 0.1); transition: background-color 0.15s ease, opacity 0.15s ease; }
.dv-btn:hover { background: rgb(255 255 255 / 0.18); }
.dv-btn:disabled { opacity: 0.35; }
.dv-btn-on { background: rgb(255 255 255 / 0.22); }
.dv-btn:focus-visible { outline: 2px solid #5eead4; outline-offset: 2px; }
.dv-body { position: relative; min-height: 0; flex: 1 1 auto; margin-bottom: env(safe-area-inset-bottom, 0px); }
.dv-body:has(+ .dv-foot) { margin-bottom: 0; } /* the button at the bottom keeps clear of the phone's edge itself */
/* The big button at the bottom ("Use this agreement") */
.dv-foot { flex: none; display: flex; justify-content: center; padding: 0.6rem 1rem max(0.9rem, env(safe-area-inset-bottom)); background: rgb(255 255 255 / 0.04); box-shadow: 0 -1px 0 rgb(255 255 255 / 0.08); }
.dv-primary {
  width: 100%; max-width: 28rem; height: 3.1rem; border-radius: 1rem; font-size: 0.95rem; font-weight: 600; color: #fff;
  background: linear-gradient(140deg, #14b8a6, #0f766e); box-shadow: 0 12px 26px -14px rgb(20 184 166 / 0.9), inset 0 0 0 1px rgb(255 255 255 / 0.18);
  transition: filter 0.15s ease, transform 0.12s ease;
}
.dv-primary:hover { filter: brightness(1.08); }
.dv-primary:active { transform: scale(0.98); }
.dv-primary:focus-visible { outline: 2px solid #5eead4; outline-offset: 2px; }
.dv-state { display: flex; height: 100%; flex-direction: column; align-items: center; justify-content: center; gap: 0.5rem; padding: 1.5rem; text-align: center; }
.dv-enter-active, .dv-leave-active { transition: opacity 0.22s ease; }
.dv-enter-from, .dv-leave-to { opacity: 0; }
</style>
