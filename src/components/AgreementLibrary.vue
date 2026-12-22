<script setup>
// The agreements already in use (the library icon in the camera, components/AgreementUpload.vue): every house's and
// rental's agreement and every current tenant's own, newest first (lib/agreement.js: agreementsInUse), as covers with
// their first page. Tap one: use it ('use': its pages become the pages to upload, to edit and add to first). Press and
// hold it (right-click on computers): View (inside the app, with "Use this agreement" at the bottom) or Use.
// The first pages are drawn only for the covers that come into view, one after the other, and kept while the app is
// open (they are small).
import { computed, markRaw, nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { ArrowLeft, Building2, Check, Eye, FileText, Home, Loader2, UserRound } from '@lucide/vue'
import DocViewer from '@/components/DocViewer.vue'
import PressMenu from '@/components/PressMenu.vue'
import { useRentalStore } from '@/stores/rental'
import { usePressMenu } from '@/composables/usePressMenu'
import { confirmState } from '@/composables/useConfirm'
import { agreementSaveName, isPdfFile } from '@/lib/agreement'

const open = defineModel({ type: Boolean, default: false })
const props = defineProps({
  items: { type: Array, default: () => [] }, // agreementsInUse()
})
const emit = defineEmits(['use'])
const rental = useRentalStore()

// ── Covers: the first page of each, drawn once it shows (one at a time) ──
const covers = ref({}) // key → { url, pages } | { failed: true } | { loading: true }
const coverKey = (it) => it.ag.files[0]?.filePath ?? it.key
const pagesOf = (it) => {
  const c = covers.value[coverKey(it)]
  if (it.ag.kind === 'photos') return it.ag.files.length
  return it.ag.files.length === 1 ? (c?.pages ?? 0) : 0
}
const cache = new Map() // kept between openings: filePath → { url, pages } (blob URLs, freed when the page goes)
const waiting = []
let drawing = false
async function drawNext() {
  if (drawing) return
  const it = waiting.shift()
  if (!it) return
  drawing = true
  const key = coverKey(it)
  try {
    const first = it.ag.files[0]
    const url = await rental.fileUrl('agreements', first.filePath)
    if (!url) throw new Error('link')
    let cover
    if (isPdfFile(first)) {
      const { pdfThumb } = await import('@/lib/pdfImages')
      cover = await pdfThumb(url, 420)
    } else cover = { url, pages: it.ag.files.length, link: true } // a photo: shown from its private link
    if (!cover.link) cache.set(key, cover)
    covers.value = { ...covers.value, [key]: cover }
  } catch {
    covers.value = { ...covers.value, [key]: { failed: true } }
  } finally {
    drawing = false
    drawNext()
  }
}
function want(it) {
  const key = coverKey(it)
  if (covers.value[key]) return
  if (cache.has(key)) {
    covers.value = { ...covers.value, [key]: cache.get(key) }
    return
  }
  covers.value = { ...covers.value, [key]: { loading: true } }
  waiting.push(it)
  drawNext()
}
// Each cover asks for its page when it comes into view
let seen = null
const els = new Map()
function coverRef(it, el) {
  const old = els.get(it.key)
  if (old && old !== el) seen?.unobserve(old)
  if (!el) return els.delete(it.key)
  els.set(it.key, el)
  el.dataset.key = it.key
  seen?.observe(el)
}
const grid = ref(null)
watch(
  () => open.value && grid.value,
  (on) => {
    seen?.disconnect()
    seen = null
    if (!on) return
    seen = new IntersectionObserver(
      (list) => {
        for (const e of list) {
          if (!e.isIntersecting) continue
          const it = props.items.find((x) => x.key === e.target.dataset.key)
          if (it) want(it)
          seen?.unobserve(e.target)
        }
      },
      { root: grid.value, rootMargin: '200px 0px' },
    )
    els.forEach((el) => seen.observe(el))
  },
  { flush: 'post' },
)

const kindIcon = { house: markRaw(Home), rental: markRaw(Building2), tenant: markRaw(UserRound) }
const kindText = { house: 'House', rental: 'Rental', tenant: 'Tenant' }

// ── Tap: use it. Press and hold: View or Use ──
const menu = usePressMenu()
function use(it) {
  if (it) emit('use', it)
}
const viewing = ref(null)
const viewerOpen = ref(false)
const viewItems = computed(() =>
  (viewing.value?.ag.files ?? []).map((a, i, all) => ({
    name: all.length > 1 && !isPdfFile(a) ? `Page ${i + 1}` : 'Tenancy agreement',
    kind: isPdfFile(a) ? 'pdf' : 'image',
    saveAs: agreementSaveName(a, i, all.length),
    load: () => rental.fileUrl('agreements', a.filePath),
  })),
)
function view(it) {
  viewing.value = it
  viewerOpen.value = true
}
const primary = computed(() => (viewing.value ? { label: 'Use this agreement', run: () => use(viewing.value) } : null))

// ── While open: Escape goes back (unless something is open over it); focus on the page ──
const pageEl = ref(null)
function onKey(e) {
  if (e.key !== 'Escape' || viewerOpen.value || menu.open.value || confirmState.open) return
  e.stopPropagation()
  open.value = false
}
watch(open, (v) => {
  if (v) {
    window.addEventListener('keydown', onKey, true)
    nextTick(() => pageEl.value?.focus({ preventScroll: true }))
  } else {
    window.removeEventListener('keydown', onKey, true)
    menu.open.value = false
    viewerOpen.value = false
  }
})
onBeforeUnmount(() => {
  window.removeEventListener('keydown', onKey, true)
  seen?.disconnect()
  cache.forEach((c) => c.url && URL.revokeObjectURL(c.url))
  cache.clear()
})
</script>

<template>
  <Teleport to="body">
    <Transition name="al-open">
      <div v-if="open" ref="pageEl" class="al-page fixed inset-0 z-[65]" role="dialog" aria-modal="true" aria-label="Agreements in use" tabindex="-1" data-agreement-library>
        <header class="al-head">
          <button type="button" class="al-back" aria-label="Back" title="Back" data-agreement-library-back @click="open = false"><ArrowLeft class="size-5" /></button>
          <div class="min-w-0 flex-1">
            <h2 class="truncate text-[17px] leading-tight font-semibold text-slate-900">Agreements in use</h2>
            <p class="mt-0.5 truncate text-xs text-slate-500">Tap one to use it · hold it to view it first</p>
          </div>
        </header>

        <div ref="grid" class="al-scroll">
          <ul v-if="items.length" class="al-grid" role="list">
            <li v-for="(it, n) in items" :key="it.key" class="al-item" :style="{ '--d': `${Math.min(n, 12) * 35}ms` }">
              <button
                type="button"
                class="al-card"
                v-bind="menu.row(it)"
                :aria-label="`${it.name}: ${it.where}. Use this agreement`"
                :data-agreement-library-item="it.key"
                @click="menu.consumed() || use(it)"
              >
                <span :ref="(el) => coverRef(it, el)" class="al-cover" aria-hidden="true">
                  <img v-if="covers[coverKey(it)]?.url" :src="covers[coverKey(it)].url" alt="" draggable="false" decoding="async" @error="covers[coverKey(it)] = { failed: true }" />
                  <span v-else class="al-paper" :class="covers[coverKey(it)]?.loading && 'is-loading'">
                    <Loader2 v-if="covers[coverKey(it)]?.loading" class="size-5 animate-spin" />
                    <FileText v-else class="size-7" />
                  </span>
                  <span class="al-kind" :title="kindText[it.kind]"><component :is="kindIcon[it.kind]" class="size-3.5" /></span>
                  <span v-if="pagesOf(it)" class="al-pages">{{ pagesOf(it) }} page{{ pagesOf(it) === 1 ? '' : 's' }}</span>
                </span>
                <span class="mt-2 block truncate text-sm font-semibold text-slate-900">{{ it.name }}</span>
                <span class="mt-0.5 block truncate text-xs text-slate-500">{{ it.where }}</span>
              </button>
            </li>
          </ul>
          <div v-else class="al-empty">
            <span class="icon-disc disc-slate"><FileText class="size-5" /></span>
            <p class="text-sm text-slate-500">No other agreements yet. Agreements you upload for houses, rentals and tenants show here.</p>
          </div>
        </div>
      </div>
    </Transition>
  </Teleport>

  <PressMenu :menu="menu" label="Agreement options">
    <template #default="{ item, close }">
      <button type="button" class="menu-item" role="menuitem" data-agreement-library-view @click="close(); view(item)">
        <span class="menu-ico bg-brand-50 text-brand-700"><Eye class="size-4" /></span>
        <span class="flex-1 text-left">View agreement</span>
      </button>
      <button type="button" class="menu-item" role="menuitem" data-agreement-library-use @click="close(); use(item)">
        <span class="menu-ico bg-emerald-50 text-emerald-700"><Check class="size-4" /></span>
        <span class="flex-1 text-left">Use this agreement</span>
      </button>
    </template>
  </PressMenu>

  <DocViewer v-model="viewerOpen" :items="viewItems" :title="viewing?.name ?? 'Tenancy agreement'" downloadable :primary="primary" />
</template>

<style scoped>
.al-page { display: flex; flex-direction: column; background: var(--color-white); outline: none; }
.al-head {
  display: flex; flex: none; align-items: center; gap: 0.75rem; width: 100%; max-width: 56rem; margin: 0 auto;
  padding: max(0.6rem, env(safe-area-inset-top)) 1rem 0.6rem;
}
.al-back {
  display: grid; width: 2.6rem; height: 2.6rem; flex: none; place-items: center; border-radius: 999px;
  color: var(--color-slate-700); background: var(--color-slate-100); transition: background-color 0.15s ease, transform 0.12s ease;
}
.al-back:hover { background: var(--color-slate-200); }
.al-back:active { transform: scale(0.94); }
.al-back:focus-visible { outline: 2px solid var(--color-brand-500); outline-offset: 2px; }
.al-scroll { min-height: 0; flex: 1 1 auto; overflow-y: auto; overscroll-behavior: contain; -webkit-overflow-scrolling: touch; }

/* The covers, two side by side on phones, more on wider screens */
.al-grid {
  display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 1.25rem 0.9rem; width: 100%; max-width: 56rem; margin: 0 auto;
  padding: 0.5rem 1rem max(1.5rem, env(safe-area-inset-bottom));
}
@media (min-width: 40rem) { .al-grid { grid-template-columns: repeat(3, minmax(0, 1fr)); } }
@media (min-width: 56rem) { .al-grid { grid-template-columns: repeat(4, minmax(0, 1fr)); } }
.al-item { animation: al-rise 0.42s cubic-bezier(0.22, 1, 0.36, 1) var(--d, 0ms) backwards; }
@keyframes al-rise { from { opacity: 0; transform: translateY(10px); } }
.al-card { display: block; width: 100%; border-radius: 1rem; text-align: left; -webkit-tap-highlight-color: transparent; }
.al-card:focus-visible { outline: 2px solid var(--color-brand-500); outline-offset: 4px; }

/* A cover: the first page, as a sheet of paper */
.al-cover {
  position: relative; display: block; aspect-ratio: 3 / 4; overflow: hidden; border-radius: 0.85rem; background: #fff;
  box-shadow: 0 16px 32px -20px rgb(15 23 42 / 0.6), 0 0 0 1px rgb(15 23 42 / 0.08);
  transition: transform 0.18s cubic-bezier(0.22, 1, 0.36, 1), box-shadow 0.18s ease;
}
html.dark .al-cover { box-shadow: 0 16px 32px -20px rgb(0 0 0 / 0.9), 0 0 0 1px rgb(255 255 255 / 0.12); }
.al-card:hover .al-cover { box-shadow: 0 20px 36px -18px rgb(15 23 42 / 0.6), 0 0 0 1px rgb(15 23 42 / 0.12); }
.al-card:active .al-cover { transform: scale(0.96); }
.al-cover img { display: block; width: 100%; height: 100%; object-fit: cover; object-position: top; pointer-events: none; }
.al-paper { display: grid; width: 100%; height: 100%; place-items: center; color: #cbd5e1; background: linear-gradient(160deg, #ffffff, #f1f5f9); }
.al-paper.is-loading { color: #94a3b8; }
/* Whose it is: a small glass disc, top left */
.al-kind {
  position: absolute; top: 0.45rem; left: 0.45rem; display: grid; width: 1.75rem; height: 1.75rem; place-items: center; border-radius: 999px;
  color: #fff; background: rgb(15 23 42 / 0.62); -webkit-backdrop-filter: blur(8px); backdrop-filter: blur(8px);
  box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.18);
}
/* How many pages: a glass pill, bottom right */
.al-pages {
  position: absolute; right: 0.45rem; bottom: 0.45rem; border-radius: 999px; padding: 0.2rem 0.55rem; font-size: 0.68rem; font-weight: 700;
  font-variant-numeric: tabular-nums; color: #fff; background: rgb(15 23 42 / 0.62); -webkit-backdrop-filter: blur(8px); backdrop-filter: blur(8px);
  box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.18);
}
.al-empty { display: flex; max-width: 24rem; flex-direction: column; align-items: center; gap: 0.75rem; margin: 3rem auto; padding: 0 1.5rem; text-align: center; }

.al-open-enter-active, .al-open-leave-active { transition: opacity 0.22s ease, transform 0.32s cubic-bezier(0.22, 1, 0.36, 1); }
.al-open-enter-from, .al-open-leave-to { opacity: 0; transform: translateY(3%); }
@media (prefers-reduced-motion: reduce) {
  .al-open-enter-active, .al-open-leave-active, .al-cover { transition: none; }
  .al-item { animation: none; }
}
</style>
