<script setup>
import { nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'

// Tabs at the top of a page. The marker slides to the chosen tab.
//   <TopTabs v-model="tab" :tabs="[{ key: 'main', label: 'Utilities' }, { key: 'records', label: 'Records', badge: 2 }]" />
//   variant  'pill'  tabs in a soft box, the chosen one on a raised card (landlords)
//            'text'  words only, a line slides under the chosen one (tenants)
const model = defineModel({ type: String, required: true })
const props = defineProps({
  tabs: { type: Array, required: true },
  variant: { type: String, default: 'pill' },
  label: { type: String, default: 'Pages' },
})

const root = ref(null)
const bar = ref({ x: 0, w: 0, ready: false })
function place() {
  const el = root.value?.querySelector(`[data-tab="${model.value}"]`)
  if (!el) return
  bar.value = { x: el.offsetLeft, w: el.offsetWidth, ready: true }
}
watch(model, () => nextTick(place))
watch(() => props.tabs.map((t) => `${t.key}:${t.label}:${t.badge ?? ''}`).join('|'), () => nextTick(place))

let watcher = null
onMounted(() => {
  place()
  if (typeof ResizeObserver !== 'undefined') {
    watcher = new ResizeObserver(place)
    watcher.observe(root.value)
  }
  document.fonts?.ready?.then(place).catch(() => {})
})
onBeforeUnmount(() => watcher?.disconnect())

// Arrow keys move between the tabs
function onKey(e) {
  const i = props.tabs.findIndex((t) => t.key === model.value)
  const step = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : 0
  if (!step || i < 0) return
  e.preventDefault()
  const next = props.tabs[(i + step + props.tabs.length) % props.tabs.length]
  model.value = next.key
  nextTick(() => root.value?.querySelector(`[data-tab="${next.key}"]`)?.focus())
}
</script>

<template>
  <div ref="root" class="tt" :class="`tt-${variant}`" role="tablist" :aria-label="label" @keydown="onKey">
    <span class="tt-bar" :class="bar.ready && 'tt-ready'" :style="{ transform: `translateX(${bar.x}px)`, width: `${bar.w}px` }" aria-hidden="true" />
    <button
      v-for="t in tabs"
      :key="t.key"
      type="button"
      role="tab"
      class="tt-tab"
      :class="model === t.key && 'tt-on'"
      :data-tab="t.key"
      :aria-selected="model === t.key"
      :tabindex="model === t.key ? 0 : -1"
      @click="model = t.key"
    >
      <span class="tt-word">{{ t.label }}</span>
      <span v-if="t.badge" class="tt-badge tabular-nums">{{ t.badge }}</span>
    </button>
  </div>
</template>

<style scoped>
.tt { position: relative; display: flex; }
.tt-tab { position: relative; z-index: 1; display: inline-flex; align-items: center; justify-content: center; gap: 0.4rem; white-space: nowrap; transition: color 0.25s ease; }
.tt-tab:focus-visible { outline: 2px solid var(--color-brand-500); outline-offset: 2px; }
.tt-bar { position: absolute; left: 0; opacity: 0; pointer-events: none; }
.tt-bar.tt-ready { opacity: 1; transition: transform 0.38s cubic-bezier(0.22, 1, 0.36, 1), width 0.38s cubic-bezier(0.22, 1, 0.36, 1); }
.tt-badge { display: inline-flex; min-width: 1.15rem; height: 1.15rem; align-items: center; justify-content: center; border-radius: 9999px; padding: 0 0.3rem; font-size: 0.65rem; font-weight: 700; color: #fff; background: #f59e0b; }

/* Landlords: a soft box, the chosen tab on a raised card */
.tt-pill { gap: 0.25rem; border-radius: 1.15rem; padding: 0.3rem; background: var(--color-slate-100); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
.tt-pill .tt-tab { flex: 1 1 auto; min-width: 0; height: 2.6rem; border-radius: 0.9rem; padding: 0 0.6rem; font-size: 0.875rem; font-weight: 600; color: var(--color-slate-500); }
.tt-pill .tt-badge { position: absolute; top: 0.15rem; right: 0.2rem; }
@media (max-width: 479.98px) {
  .tt-pill .tt-tab { padding: 0 0.45rem; font-size: 0.8125rem; }
}
.tt-pill .tt-tab:hover { color: var(--color-slate-800); }
.tt-pill .tt-on { color: var(--color-slate-900); }
.tt-pill .tt-word { overflow: hidden; text-overflow: ellipsis; }
.tt-pill .tt-bar { top: 0.3rem; bottom: 0.3rem; border-radius: 0.9rem; background: var(--color-white); box-shadow: 0 1px 2px rgb(15 23 42 / 0.08), 0 6px 16px -10px rgb(15 23 42 / 0.35); }

/* Tenants: words only, a line slides under the chosen one */
.tt-text { gap: 1.75rem; border-bottom: 1px solid var(--color-slate-200); }
.tt-text .tt-tab { height: 2.9rem; padding: 0 0.1rem; font-size: 1rem; font-weight: 600; color: var(--color-slate-400); }
.tt-text .tt-tab:hover { color: var(--color-slate-700); }
.tt-text .tt-on { color: var(--color-slate-900); }
.tt-text .tt-bar { bottom: -1px; height: 2.5px; border-radius: 9999px; background: var(--color-brand-600); }

@media (prefers-reduced-motion: reduce) {
  .tt-bar.tt-ready, .tt-tab { transition: none; }
}
</style>
