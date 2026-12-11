<script setup>
import { computed, nextTick, ref, watch } from 'vue'
import { Smartphone, Landmark, Banknote, Check, ChevronDown, Users, Building2, Home, Info, Pause, Play } from '@lucide/vue'
import { useRentalStore, naturalCompare } from '@/stores/rental'
import { suggestUtilities, utilityApplies } from '@/lib/utilities'
import { formatUGX } from '@/utils/format'
import BaseModal from '@/components/BaseModal.vue'
import UtilityIcon from './UtilityIcon.vue'

// Add a utility (utility = null) or change one. The name box suggests utilities as you type; when nothing matches
// the list hides and the typed name is used as it is.
const open = defineModel({ type: Boolean, default: false })
const props = defineProps({
  utility: { type: Object, default: null },
  presetName: { type: String, default: '' }, // add: start with this name (a suggestion tapped on the page)
})
const emit = defineEmits(['saved'])
const rental = useRentalStore()

const METHODS = [
  { id: 'mobile_money', label: 'Mobile money', hint: 'MTN or Airtel, to your number', icon: Smartphone },
  { id: 'bank', label: 'Bank', hint: 'Into your bank account', icon: Landmark },
  { id: 'cash', label: 'Cash', hint: 'Handed to you', icon: Banknote },
]

// ── The form ──
const name = ref('')
const amountText = ref('')
const methods = ref(['mobile_money', 'cash'])
const scope = ref('all') // all | some
const rentalIds = ref([])
const propertyIds = ref([])
const note = ref('')
const active = ref(true)
const touched = ref(false)
const busy = ref(false)
const error = ref('')
const nameBox = ref(null)
const amountBox = ref(null)

watch(
  open,
  (v) => {
    if (!v) return
    const u = props.utility
    name.value = u?.name ?? props.presetName ?? ''
    amountText.value = u ? Number(u.amount).toLocaleString('en-UG') : ''
    methods.value = u ? [...u.methods] : ['mobile_money', 'cash']
    rentalIds.value = u ? [...u.rentalIds] : []
    propertyIds.value = u ? [...u.propertyIds] : []
    scope.value = rentalIds.value.length || propertyIds.value.length ? 'some' : 'all'
    note.value = u?.note ?? ''
    active.value = u ? u.active : true
    touched.value = false
    error.value = ''
    listOpen.value = false
    hi.value = -1
    // A tapped suggestion: straight to the amount
    if (!u && props.presetName) nextTick(() => setTimeout(() => amountBox.value?.focus(), 320))
  },
  { immediate: true },
)

// ── Name: suggestions while typing ──
const listOpen = ref(false)
const hi = ref(-1) // the suggestion picked with the arrow keys
const taken = computed(() => rental.utilities.filter((u) => u.id !== props.utility?.id).map((u) => u.name))
const matches = computed(() => suggestUtilities(name.value, taken.value))
const sameAs = (a, b) => a.trim().toLowerCase() === b.trim().toLowerCase()
const showList = computed(() => listOpen.value && matches.value.length > 0 && !(matches.value.length === 1 && sameAs(matches.value[0].name, name.value)))
watch(name, () => (hi.value = -1))

function pick(s) {
  name.value = s.name
  listOpen.value = false
  nextTick(() => amountBox.value?.focus())
}
function onNameKey(e) {
  if (e.key === 'Escape' && showList.value) {
    e.stopPropagation()
    listOpen.value = false
    return
  }
  if (!showList.value) {
    if (e.key === 'ArrowDown') listOpen.value = true
    return
  }
  if (e.key === 'ArrowDown') {
    e.preventDefault()
    hi.value = Math.min(matches.value.length - 1, hi.value + 1)
  } else if (e.key === 'ArrowUp') {
    e.preventDefault()
    hi.value = Math.max(-1, hi.value - 1)
  } else if (e.key === 'Enter' && hi.value >= 0) {
    e.preventDefault()
    pick(matches.value[hi.value])
  }
}
// The part of a suggestion that matches what is typed, in bold
function parts(label) {
  const q = name.value.trim()
  const i = q ? label.toLowerCase().indexOf(q.toLowerCase()) : -1
  return i < 0 ? [label, '', ''] : [label.slice(0, i), label.slice(i, i + q.length), label.slice(i + q.length)]
}

// ── Amount: written with commas as it is typed ──
const amount = computed(() => Math.round(Number(String(amountText.value).replace(/[^\d]/g, '')) || 0))
function onAmount(e) {
  const digits = String(e.target.value).replace(/[^\d]/g, '').replace(/^0+(?=\d)/, '').slice(0, 9)
  amountText.value = digits ? Number(digits).toLocaleString('en-UG') : ''
}
const QUICK = [5000, 10000, 20000, 30000, 50000]

// ── How tenants pay ──
function toggleMethod(id) {
  methods.value = methods.value.includes(id) ? methods.value.filter((m) => m !== id) : [...methods.value, id]
}
const hasMomo = computed(() => rental.payAccountsOf().length > 0)
const hasBank = computed(() => rental.bankAccountsOf().length > 0)

// ── Who pays: every tenant, or only some rentals / houses (shown when there is more than one place) ──
const manyPlaces = computed(() => rental.properties.length > 1 || rental.rentals.length > 0)
const rentals = computed(() =>
  rental.rentals
    .slice()
    .sort((a, b) => naturalCompare(a.name, b.name))
    .map((r) => {
      const rooms = rental.roomsOf(r.id)
      return { ...r, rooms: rooms.length, renting: rooms.filter((p) => rental.tenantForProperty(p.id)).length }
    }),
)
const houses = computed(() => rental.properties.filter((p) => !p.rentalId).sort((a, b) => naturalCompare(a.name, b.name)))
const toggleIn = (list, id) => (list.value = list.value.includes(id) ? list.value.filter((x) => x !== id) : [...list.value, id])
const draft = computed(() => ({
  rentalIds: scope.value === 'some' ? rentalIds.value : [],
  propertyIds: scope.value === 'some' ? propertyIds.value : [],
}))
const payers = computed(() => rental.currentTenants.filter((t) => utilityApplies(draft.value, rental.propertyById(t.propertyId))).length)

// ── Save ──
const errors = computed(() => ({
  name: name.value.trim().length < 2 ? 'Enter the name of the utility.' : name.value.trim().length > 60 ? 'Use 60 letters or fewer.' : taken.value.some((n) => sameAs(n, name.value)) ? `You already have ${name.value.trim()}.` : '',
  amount: amount.value < 100 ? 'Enter the amount each tenant pays a month (at least UGX 100).' : amount.value > 50_000_000 ? 'That amount is too large.' : '',
  methods: methods.value.length ? '' : 'Choose at least one way to pay.',
  scope: scope.value === 'some' && !rentalIds.value.length && !propertyIds.value.length ? 'Choose who pays it.' : '',
}))
const valid = computed(() => Object.values(errors.value).every((e) => !e))
const editing = computed(() => Boolean(props.utility))

async function save() {
  touched.value = true
  error.value = ''
  if (!valid.value || busy.value) return
  busy.value = true
  try {
    const id = await rental.saveUtility({
      id: props.utility?.id ?? null,
      name: name.value,
      amount: amount.value,
      methods: METHODS.map((m) => m.id).filter((m) => methods.value.includes(m)),
      rentalIds: draft.value.rentalIds,
      propertyIds: draft.value.propertyIds,
      note: note.value,
      active: active.value,
    })
    emit('saved', { id, created: !editing.value, name: name.value.trim() })
    open.value = false
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <BaseModal v-model="open" :title="editing ? 'Edit utility' : 'Add utility'" width="max-w-lg">
    <form class="space-y-6" novalidate @submit.prevent="save">
      <!-- Name, with suggestions -->
      <div>
        <label class="label" for="ut-name">Utility</label>
        <div class="relative">
          <UtilityIcon :name="name" size="sm" class="pointer-events-none absolute top-1/2 left-2 -translate-y-1/2" />
          <input
            id="ut-name"
            ref="nameBox"
            v-model="name"
            class="input ut-name h-13 pr-11 pl-[3.35rem] text-base font-semibold"
            placeholder="Water, electricity, garbage…"
            maxlength="60"
            autocomplete="off"
            role="combobox"
            aria-autocomplete="list"
            aria-controls="ut-suggest"
            :aria-expanded="showList"
            @focus="listOpen = true"
            @click="listOpen = true"
            @input="listOpen = true"
            @blur="listOpen = false"
            @keydown="onNameKey"
          />
          <button type="button" class="ut-chev" :class="showList && 'ut-chev-open'" tabindex="-1" aria-label="Show suggestions" @mousedown.prevent="listOpen = !listOpen; nameBox?.focus()">
            <ChevronDown class="size-4" />
          </button>
        </div>
        <Transition name="drop">
          <ul v-if="showList" id="ut-suggest" class="ut-drop" role="listbox" @mousedown.prevent>
            <li v-for="(s, i) in matches" :key="s.name">
              <button type="button" role="option" class="ut-opt" :class="i === hi && 'ut-opt-hi'" :aria-selected="i === hi" @click="pick(s)">
                <UtilityIcon :name="s.name" size="sm" />
                <span class="min-w-0 flex-1 truncate text-left text-sm text-slate-700">{{ parts(s.name)[0] }}<strong class="font-bold text-slate-900">{{ parts(s.name)[1] }}</strong>{{ parts(s.name)[2] }}</span>
              </button>
            </li>
          </ul>
        </Transition>
        <p v-if="touched && errors.name" class="field-error mt-1.5">{{ errors.name }}</p>
        <p v-else-if="!showList && name.trim().length >= 2 && !matches.some((s) => sameAs(s.name, name))" class="mt-1.5 text-xs text-slate-500">Not in the list: it will be added as “{{ name.trim() }}”.</p>
      </div>

      <!-- Amount each month -->
      <div>
        <label class="label" for="ut-amount">Amount each tenant pays a month</label>
        <div class="ut-money">
          <span class="ut-cur">UGX</span>
          <input id="ut-amount" ref="amountBox" :value="amountText" class="ut-amount tabular-nums" inputmode="numeric" placeholder="0" autocomplete="off" data-cap="off" @input="onAmount" />
        </div>
        <div class="mt-2 flex flex-wrap gap-1.5">
          <button v-for="q in QUICK" :key="q" type="button" class="ut-chip" :class="amount === q && 'ut-chip-on'" @click="amountText = q.toLocaleString('en-UG')">{{ q.toLocaleString('en-UG') }}</button>
        </div>
        <p v-if="touched && errors.amount" class="field-error mt-1.5">{{ errors.amount }}</p>
      </div>

      <!-- Ways to pay -->
      <fieldset>
        <legend class="label">How tenants can pay it</legend>
        <div class="grid gap-2 sm:grid-cols-3">
          <button
            v-for="m in METHODS"
            :key="m.id"
            type="button"
            class="ut-method"
            :class="methods.includes(m.id) && 'ut-method-on'"
            :aria-pressed="methods.includes(m.id)"
            @click="toggleMethod(m.id)"
          >
            <span class="ut-method-ico"><component :is="m.icon" class="size-[1.1rem]" /></span>
            <span class="min-w-0 flex-1 text-left sm:flex-none sm:text-center">
              <span class="block text-sm font-semibold">{{ m.label }}</span>
              <span class="block text-[11px] leading-snug opacity-70">{{ m.hint }}</span>
            </span>
            <span class="ut-tick"><Check class="size-3" stroke-width="3" /></span>
          </button>
        </div>
        <p v-if="touched && errors.methods" class="field-error mt-1.5">{{ errors.methods }}</p>
        <p v-if="methods.includes('mobile_money') && !hasMomo" class="ut-warn mt-2"><Info class="size-3.5 shrink-0" /> Add your mobile money number (Payments → Mobile money numbers) so tenants can pay this way.</p>
        <p v-if="methods.includes('bank') && !hasBank" class="ut-warn mt-2"><Info class="size-3.5 shrink-0" /> Add your bank account (Payments → Mobile money numbers) so tenants can pay by bank.</p>
      </fieldset>

      <!-- Who pays -->
      <fieldset v-if="manyPlaces">
        <legend class="label">Who pays it</legend>
        <div class="ut-seg">
          <button type="button" :class="scope === 'all' && 'ut-seg-on'" :aria-pressed="scope === 'all'" @click="scope = 'all'"><Users class="size-4" /> Every tenant</button>
          <button type="button" :class="scope === 'some' && 'ut-seg-on'" :aria-pressed="scope === 'some'" @click="scope = 'some'"><Building2 class="size-4" /> Some places</button>
        </div>
        <div v-if="scope === 'some'" class="ut-places mt-2.5">
          <button v-for="r in rentals" :key="r.id" type="button" class="ut-place" :class="rentalIds.includes(r.id) && 'ut-place-on'" :aria-pressed="rentalIds.includes(r.id)" @click="toggleIn(rentalIds, r.id)">
            <span class="ut-box"><Check class="size-3" stroke-width="3" /></span>
            <Building2 class="size-4 shrink-0 text-slate-400" />
            <span class="min-w-0 flex-1 text-left">
              <span class="block truncate text-sm font-medium text-slate-900">{{ r.name }}</span>
              <span class="block truncate text-xs text-slate-500">{{ r.rooms }} room{{ r.rooms === 1 ? '' : 's' }} · {{ r.renting }} rented</span>
            </span>
          </button>
          <button v-for="h in houses" :key="h.id" type="button" class="ut-place" :class="propertyIds.includes(h.id) && 'ut-place-on'" :aria-pressed="propertyIds.includes(h.id)" @click="toggleIn(propertyIds, h.id)">
            <span class="ut-box"><Check class="size-3" stroke-width="3" /></span>
            <Home class="size-4 shrink-0 text-slate-400" />
            <span class="min-w-0 flex-1 text-left">
              <span class="block truncate text-sm font-medium text-slate-900">{{ h.name }}</span>
              <span class="block truncate text-xs text-slate-500">{{ rental.tenantForProperty(h.id)?.name ?? 'Empty' }}</span>
            </span>
          </button>
        </div>
        <p v-if="touched && errors.scope" class="field-error mt-1.5">{{ errors.scope }}</p>
        <p class="mt-2 text-xs text-slate-500">{{ payers }} tenant{{ payers === 1 ? '' : 's' }} pay{{ payers === 1 ? 's' : '' }} it now<template v-if="amount >= 100"> · {{ formatUGX(amount * payers) }} a month</template>.</p>
      </fieldset>

      <!-- Note -->
      <div>
        <label class="label" for="ut-note">Note for tenants <span class="font-normal text-slate-400">(optional)</span></label>
        <textarea id="ut-note" v-model="note" class="input min-h-[4.5rem] py-2.5" maxlength="300" placeholder="e.g. Pay by the 5th of each month" />
      </div>

      <!-- On / paused -->
      <button v-if="editing" type="button" class="ut-switch" :class="active ? 'ut-switch-on' : 'ut-switch-off'" :aria-pressed="active" @click="active = !active">
        <span class="ut-switch-ico"><component :is="active ? Play : Pause" class="size-4" /></span>
        <span class="min-w-0 flex-1 text-left">
          <span class="block text-sm font-semibold">{{ active ? 'On: tenants pay it every month' : 'Paused: nobody pays it' }}</span>
          <span class="block text-xs opacity-75">{{ active ? 'Tap to pause it' : 'Tap to turn it on again (tenants pay from this month)' }}</span>
        </span>
        <span class="ut-knob" aria-hidden="true"><span /></span>
      </button>

      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <div class="grid grid-cols-2 gap-2.5">
        <button type="button" class="btn-secondary h-12 rounded-2xl" :disabled="busy" @click="open = false">Cancel</button>
        <button type="submit" class="btn-primary h-12 rounded-2xl" :data-busy="busy" :disabled="busy">
          {{ busy ? 'Saving…' : editing ? 'Save changes' : 'Add utility' }}
        </button>
      </div>
    </form>
  </BaseModal>
</template>

<style scoped>
.h-13 { height: 3.25rem; }
.ut-chev { position: absolute; top: 50%; right: 0.45rem; display: flex; width: 2.2rem; height: 2.2rem; transform: translateY(-50%); align-items: center; justify-content: center; border-radius: 0.7rem; color: var(--color-slate-400); transition: transform 0.2s ease, color 0.15s ease; }
.ut-chev:hover { color: var(--color-slate-700); }
.ut-chev-open { transform: translateY(-50%) rotate(180deg); color: var(--color-brand-600); }
.ut-drop { margin-top: 0.4rem; max-height: 15.5rem; overflow-y: auto; overscroll-behavior: contain; border-radius: 1rem; padding: 0.3rem; background: var(--color-white); box-shadow: 0 0 0 1px var(--color-slate-200), 0 18px 36px -22px rgb(15 23 42 / 0.45); }
.ut-opt { display: flex; width: 100%; align-items: center; gap: 0.7rem; border-radius: 0.75rem; padding: 0.4rem 0.5rem; transition: background-color 0.12s ease; }
.ut-opt:hover, .ut-opt-hi { background: var(--color-slate-50); }
.ut-opt-hi { box-shadow: inset 0 0 0 1.5px var(--color-brand-200); }
.drop-enter-active, .drop-leave-active { transition: opacity 0.16s ease, transform 0.18s cubic-bezier(0.22, 1, 0.36, 1); }
.drop-enter-from, .drop-leave-to { opacity: 0; transform: translateY(-4px); }

.ut-money { display: flex; align-items: center; gap: 0.6rem; height: 3.6rem; border-radius: 1rem; padding: 0 1rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-300); transition: box-shadow 0.15s ease; }
.ut-money:focus-within { box-shadow: inset 0 0 0 2px var(--color-brand-500); }
.ut-cur { font-size: 0.8rem; font-weight: 700; letter-spacing: 0.06em; color: var(--color-slate-400); }
.ut-amount { min-width: 0; flex: 1; border: 0; background: transparent; font-size: 1.5rem; font-weight: 800; letter-spacing: -0.01em; color: var(--color-slate-900); outline: none; }
.ut-chip { height: 1.9rem; border-radius: 9999px; padding: 0 0.75rem; font-size: 0.75rem; font-weight: 600; color: var(--color-slate-600); background: var(--color-slate-100); transition: background-color 0.15s ease, color 0.15s ease; }
.ut-chip:hover { background: var(--color-slate-200); }
.ut-chip-on { color: var(--color-brand-700); background: var(--color-brand-50); box-shadow: inset 0 0 0 1px var(--color-brand-200); }

.ut-method { position: relative; display: flex; align-items: center; gap: 0.75rem; border-radius: 1rem; padding: 0.75rem 0.85rem; color: var(--color-slate-700); background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); transition: box-shadow 0.15s ease, background-color 0.15s ease, transform 0.12s ease; }
.ut-method:active { transform: scale(0.98); }
.ut-method:hover { box-shadow: inset 0 0 0 1px var(--color-slate-300); }
.ut-method-ico { display: flex; width: 2.25rem; height: 2.25rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 0.75rem; color: var(--color-slate-500); background: var(--color-slate-100); transition: inherit; }
.ut-method-on { color: var(--color-brand-800); background: var(--color-brand-50); box-shadow: inset 0 0 0 2px var(--color-brand-500); }
.ut-method-on .ut-method-ico { color: #fff; background: linear-gradient(140deg, #14b8a6, #0f766e); }
.ut-tick { display: flex; width: 1.25rem; height: 1.25rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 9999px; color: transparent; box-shadow: inset 0 0 0 1.5px var(--color-slate-300); transition: inherit; }
.ut-method-on .ut-tick { color: #fff; background: var(--color-brand-600); box-shadow: none; }
@media (min-width: 640px) {
  .ut-method { flex-direction: column; gap: 0.45rem; padding: 0.95rem 0.6rem 0.8rem; }
  .ut-tick { position: absolute; top: 0.5rem; right: 0.5rem; }
}
.ut-warn { display: flex; align-items: flex-start; gap: 0.4rem; border-radius: 0.75rem; padding: 0.5rem 0.7rem; font-size: 0.75rem; color: #92400e; background: #fffbeb; }
.ut-warn :deep(svg) { margin-top: 0.1rem; }
html.dark .ut-warn { color: #fcd34d; background: #000000; box-shadow: inset 0 0 0 1px #78350f; }

.ut-seg { display: grid; grid-template-columns: 1fr 1fr; gap: 0.25rem; border-radius: 1rem; padding: 0.25rem; background: var(--color-slate-100); }
.ut-seg button { display: inline-flex; height: 2.5rem; align-items: center; justify-content: center; gap: 0.4rem; border-radius: 0.8rem; font-size: 0.85rem; font-weight: 600; color: var(--color-slate-500); transition: background-color 0.2s ease, color 0.2s ease, box-shadow 0.2s ease; }
.ut-seg .ut-seg-on { color: var(--color-slate-900); background: var(--color-white); box-shadow: 0 1px 2px rgb(15 23 42 / 0.08), 0 6px 14px -10px rgb(15 23 42 / 0.4); }
.ut-places { max-height: 15rem; overflow-y: auto; border-radius: 1rem; box-shadow: inset 0 0 0 1px var(--color-slate-200); }
.ut-place { display: flex; width: 100%; align-items: center; gap: 0.7rem; padding: 0.65rem 0.85rem; transition: background-color 0.12s ease; }
.ut-place + .ut-place { border-top: 1px solid var(--color-slate-100); }
.ut-place:hover { background: var(--color-slate-50); }
.ut-box { display: flex; width: 1.25rem; height: 1.25rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 0.4rem; color: transparent; box-shadow: inset 0 0 0 1.5px var(--color-slate-300); transition: background-color 0.15s ease; }
.ut-place-on .ut-box { color: #fff; background: var(--color-brand-600); box-shadow: none; }

.ut-switch { display: flex; width: 100%; align-items: center; gap: 0.75rem; border-radius: 1rem; padding: 0.8rem 0.9rem; transition: background-color 0.2s ease, color 0.2s ease, box-shadow 0.2s ease; }
.ut-switch-on { color: #065f46; background: #ecfdf5; box-shadow: inset 0 0 0 1px #a7f3d0; }
.ut-switch-off { color: var(--color-slate-600); background: var(--color-slate-100); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
html.dark .ut-switch-on { color: #6ee7b7; background: #000000; box-shadow: inset 0 0 0 1px rgb(52 211 153 / 0.4); }
.ut-switch-ico { display: flex; width: 2.1rem; height: 2.1rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 0.7rem; background: rgb(255 255 255 / 0.7); }
html.dark .ut-switch-ico { background: rgb(255 255 255 / 0.08); }
.ut-knob { position: relative; width: 2.6rem; height: 1.5rem; flex-shrink: 0; border-radius: 9999px; background: #cbd5e1; transition: background-color 0.2s ease; }
.ut-knob span { position: absolute; top: 0.2rem; left: 0.2rem; width: 1.1rem; height: 1.1rem; border-radius: 9999px; background: #fff; box-shadow: 0 1px 3px rgb(0 0 0 / 0.25); transition: transform 0.22s cubic-bezier(0.22, 1, 0.36, 1); }
.ut-switch-on .ut-knob { background: #10b981; }
.ut-switch-on .ut-knob span { transform: translateX(1.1rem); }
@media (prefers-reduced-motion: reduce) {
  .ut-knob span, .drop-enter-active, .drop-leave-active { transition: none; }
}
</style>
