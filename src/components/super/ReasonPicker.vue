<script setup>
import { computed, nextTick, ref, watch } from 'vue'
import { ChevronDown, Search, Check, Plus, PenLine } from '@lucide/vue'
import { searcher } from '@/lib/search'

// A dropdown of reasons with a search box. "Other reason" lets the person type one that isn't listed: it joins the
// list straight away and is picked (the server keeps it for next time once the action is done).
// v-model: the chosen reason, or ''.
const chosen = defineModel({ type: String, default: '' })
const props = defineProps({
  reasons: { type: Array, default: () => [] },
  label: { type: String, default: 'Why?' },
  placeholder: { type: String, default: 'Choose a reason' },
  otherPlaceholder: { type: String, default: 'What happened?' },
  max: { type: Number, default: 120 },
  inputId: { type: String, default: 'reason' },
})

const clean = (v) => String(v ?? '').replace(/\s+/g, ' ').trim()
const same = (a, b) => clean(a).toLowerCase() === clean(b).toLowerCase()

// The list: what the server sent, plus reasons typed here (first, so they are easy to see)
const added = ref([])
const list = computed(() => [...added.value, ...props.reasons.filter((r) => !added.value.some((a) => same(a, r)))])

const open = ref(false)
const query = ref('')
const active = ref(0)
const other = ref(false)
const typed = ref('')
const otherError = ref('')
const searchBox = ref(null)
const otherBox = ref(null)
const listEl = ref(null)

const matches = computed(() => {
  const hit = searcher(query.value)
  return list.value.filter((r) => hit(r))
})
const listed = computed(() => list.value.some((r) => same(r, query.value)))
watch(query, () => (active.value = 0))

function toggle() {
  open.value = !open.value
  other.value = false
  query.value = ''
  if (!open.value) return
  nextTick(() => {
    active.value = Math.max(0, matches.value.indexOf(chosen.value))
    searchBox.value?.focus()
    scrollActive()
  })
}

function pick(r) {
  chosen.value = r
  open.value = false
  other.value = false
  query.value = ''
}

function move(step) {
  if (!matches.value.length) return
  active.value = (active.value + step + matches.value.length) % matches.value.length
  scrollActive()
}
function scrollActive() {
  nextTick(() => listEl.value?.querySelector('[data-active="true"]')?.scrollIntoView({ block: 'nearest' }))
}
function pickActive() {
  const r = matches.value[active.value]
  if (r) pick(r)
  else startOther()
}

// "Other reason": whatever was searched for is already typed in
function startOther() {
  other.value = true
  otherError.value = ''
  typed.value = clean(query.value).slice(0, props.max)
  nextTick(() => otherBox.value?.focus())
}
function addOther() {
  const t = clean(typed.value)
  if (t.length < 3) return (otherError.value = 'Type at least 3 letters.')
  if (t.length > props.max) return (otherError.value = `Keep it under ${props.max} characters.`)
  const known = list.value.find((r) => same(r, t))
  if (!known) added.value = [t, ...added.value]
  pick(known ?? t)
}
</script>

<template>
  <div class="text-left">
    <label :for="`${inputId}-button`" class="block text-sm font-medium text-slate-700">{{ label }}</label>
    <button
      :id="`${inputId}-button`"
      type="button"
      class="trigger mt-1.5 flex h-12 w-full items-center gap-2 rounded-xl px-3.5 text-left"
      :class="{ 'is-open': open }"
      aria-haspopup="listbox"
      :aria-expanded="open"
      @click="toggle"
    >
      <span class="min-w-0 flex-1 truncate" :class="chosen ? 'font-medium text-slate-900' : 'text-slate-400'">{{ chosen || placeholder }}</span>
      <ChevronDown class="size-4.5 shrink-0 text-slate-400 transition-transform" :class="{ 'rotate-180': open }" aria-hidden="true" />
    </button>

    <div v-if="open" class="panel mt-2 rounded-2xl p-2" @keydown.esc.stop.prevent="open = false">
      <div class="relative">
        <Search class="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-slate-400" aria-hidden="true" />
        <input
          :id="`${inputId}-search`"
          ref="searchBox"
          v-model="query"
          class="input h-11 pl-9 text-sm"
          placeholder="Search reasons"
          autocomplete="off"
          role="combobox"
          aria-label="Search reasons"
          :aria-controls="`${inputId}-list`"
          aria-expanded="true"
          :aria-activedescendant="matches.length ? `${inputId}-opt-${active}` : undefined"
          @keydown.down.prevent="move(1)"
          @keydown.up.prevent="move(-1)"
          @keydown.enter.prevent="pickActive"
        />
      </div>

      <ul :id="`${inputId}-list`" ref="listEl" class="mt-2 max-h-56 overflow-y-auto overscroll-contain" role="listbox" :aria-label="label">
        <li
          v-for="(r, i) in matches"
          :id="`${inputId}-opt-${i}`"
          :key="r"
          role="option"
          :aria-selected="r === chosen"
          :data-active="i === active"
          class="opt flex cursor-pointer items-center gap-2 rounded-xl px-3 py-2.5 text-sm"
          :class="{ act: i === active, on: r === chosen }"
          @mousemove="active = i"
          @click="pick(r)"
        >
          <span class="min-w-0 flex-1">{{ r }}</span>
          <Check v-if="r === chosen" class="size-4 shrink-0 text-brand-700" aria-hidden="true" />
        </li>
        <li v-if="!matches.length" class="px-3 py-4 text-center text-sm text-slate-500">No reason matches “{{ clean(query) }}”.</li>
      </ul>

      <div class="other mt-2 pt-2">
        <button v-if="!other" type="button" class="other-btn flex w-full items-center gap-2 rounded-xl px-3 py-2.5 text-left text-sm font-semibold" @click="startOther">
          <Plus class="size-4 shrink-0" aria-hidden="true" />
          <span class="min-w-0 truncate">Other reason<template v-if="clean(query) && !listed">: “{{ clean(query) }}”</template></span>
        </button>
        <div v-else class="px-1 pb-1">
          <label :for="`${inputId}-other`" class="flex items-center gap-1.5 text-xs font-semibold text-slate-600"><PenLine class="size-3.5" /> Type the reason</label>
          <div class="mt-1.5 flex gap-2">
            <input
              :id="`${inputId}-other`"
              ref="otherBox"
              v-model="typed"
              class="input h-11 min-w-0 flex-1 text-sm"
              :maxlength="max"
              :placeholder="otherPlaceholder"
              autocomplete="off"
              @input="otherError = ''"
              @keydown.enter.prevent="addOther"
            />
            <button type="button" class="btn-primary h-11 shrink-0 px-4" :disabled="clean(typed).length < 3" @click="addOther">Add</button>
          </div>
          <p v-if="otherError" class="mt-1.5 text-xs font-medium text-rose-600" role="alert">{{ otherError }}</p>
          <p v-else class="mt-1.5 text-xs text-slate-500">It's added to the list, so it can be picked next time.</p>
        </div>
      </div>
    </div>
  </div>
</template>

<style scoped>
.trigger { background: var(--color-white); box-shadow: inset 0 0 0 1.5px var(--color-slate-200); transition: box-shadow 0.15s ease; }
.trigger:hover { box-shadow: inset 0 0 0 1.5px #5eead4; }
.trigger.is-open, .trigger:focus-visible { outline: none; box-shadow: inset 0 0 0 1.5px #14b8a6, 0 0 0 3px rgb(20 184 166 / 0.15); }
.panel { background: var(--color-white); box-shadow: 0 0 0 1px var(--color-slate-200), 0 18px 36px -24px rgb(15 23 42 / 0.45); }
.opt { color: var(--color-slate-700); }
.opt.act { background: var(--color-slate-100); }
.opt.on { font-weight: 600; color: var(--color-slate-900); background: var(--color-brand-50); }
.other { border-top: 1px solid var(--color-slate-100); }
.other-btn { color: var(--color-brand-700); }
.other-btn:hover { background: var(--color-brand-50); }
</style>
