<script setup>
import { computed, nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { onBeforeRouteLeave, useRoute, useRouter } from 'vue-router'
import {
  ArrowLeft, Smartphone, Landmark, Banknote, Check, ChevronDown, Users, Building2, Home, Info, Pause, Play, Search, X,
  BellRing, Minus, CheckCircle2, CircleDashed, MapPin, Plus, Repeat,
} from '@lucide/vue'
import { useRentalStore, naturalCompare } from '@/stores/rental'
import { askConfirm } from '@/composables/useConfirm'
import { flashOn } from '@/lib/flash'
import { now } from '@/lib/now'
import { searcher } from '@/lib/search'
import {
  suggestUtilities, utilityApplies, utilityLook, kampalaDay, fullDate, FREQUENCIES, frequencyOf, perText, minUtilityAmount,
  daysFor, durationText,
} from '@/lib/utilities'
import { formatUGX, millionsUGX } from '@/utils/format'
import BaseSelect from '@/components/BaseSelect.vue'
import EmptyState from '@/components/EmptyState.vue'
import PayAccountsModal from '@/components/PayAccountsModal.vue'
import UtilityIcon from '@/components/utilities/UtilityIcon.vue'

// Add a utility (/landlord/utilities/new, ?name=Water starts with that name) or change one (/landlord/utilities/:id/edit),
// as a full page in five parts: what it is, the amount and how often it is paid (every day, week, month, 3 months,
// 6 months or year), how tenants pay, who pays, a note (and on / paused when editing).
// Beside it (under it on a phone) is what tenants will see: their utility card and the message they get when it is
// saved, word for word as the database writes it (database/79, save_utility). Saving opens the utility's own page.
//
// Who pays: every tenant, or only the places ticked. A whole rental (its rooms now and any added later), single rooms
// of a rental, or houses. It goes with the place: whoever rents a ticked house or room pays it.
const props = defineProps({ id: { type: String, default: '' } })
const route = useRoute()
const router = useRouter()
const rental = useRentalStore()

const METHODS = [
  { id: 'mobile_money', label: 'Mobile money', hint: 'MTN or Airtel, to your number', icon: Smartphone },
  { id: 'bank', label: 'Bank', hint: 'Into your bank account', icon: Landmark },
  { id: 'cash', label: 'Cash', hint: 'Handed to you', icon: Banknote },
]
const METHOD_OF = Object.fromEntries(METHODS.map((m) => [m.id, m]))

const editing = computed(() => Boolean(props.id))
const utility = computed(() => (props.id ? (rental.utilityById(props.id) ?? null) : null))
const detailPath = computed(() => `/landlord/utilities/${props.id}`)
const today = computed(() => kampalaDay(now.value))

// ── The form ──
const name = ref('')
const amountText = ref('')
const frequency = ref('monthly') // how often the amount is paid
const methods = ref(['mobile_money', 'cash'])
const scope = ref('all') // all | some
const rentalIds = ref([])
const propertyIds = ref([])
const note = ref('')
const active = ref(true)
const touched = ref(false)
const busy = ref(false)
const error = ref('')
const filled = ref(false)
const gone = ref(0) // places it was for that were deleted since
const nameBox = ref(null)
const amountBox = ref(null)
const open = ref(new Set()) // rentals whose rooms are shown
let start = '' // the form as it was filled in, to know if anything changed
let saved = false

const amount = computed(() => Math.round(Number(String(amountText.value).replace(/[^\d]/g, '')) || 0))
const snapshot = () =>
  JSON.stringify([
    name.value.trim(),
    amount.value,
    frequency.value,
    [...methods.value].sort(),
    scope.value,
    scope.value === 'some' ? [...rentalIds.value].sort() : [],
    scope.value === 'some' ? [...propertyIds.value].sort() : [],
    note.value.trim(),
    active.value,
  ])
const dirty = computed(() => filled.value && snapshot() !== start)

// Filled once: at once for a new utility; for one being changed, when everything has loaded (its places too: a
// utility read before the houses would otherwise look as if its places had been deleted)
function fill() {
  const u = utility.value
  if (filled.value || (editing.value && (!u || !rental.loaded))) return
  const preset = typeof route.query.name === 'string' ? route.query.name.trim().slice(0, 60) : ''
  name.value = u?.name ?? preset
  amountText.value = u ? Number(u.amount).toLocaleString('en-UG') : ''
  frequency.value = frequencyOf(u).value
  methods.value = u ? [...u.methods] : ['mobile_money', 'cash']
  const rIds = u?.rentalIds ?? []
  const pIds = u?.propertyIds ?? []
  // Chosen places stay "chosen places" even if every one of them has been deleted since: never everyone by surprise
  scope.value = rIds.length || pIds.length ? 'some' : 'all'
  rentalIds.value = rIds.filter((id) => rental.rentalById(id))
  propertyIds.value = pIds.filter((id) => rental.propertyById(id))
  gone.value = rIds.length + pIds.length - rentalIds.value.length - propertyIds.value.length
  note.value = u?.note ?? ''
  active.value = u ? u.active : true
  start = snapshot()
  filled.value = true
  // Rentals with only some rooms ticked open, so those rooms show
  open.value = new Set(rentals.value.filter((r) => r.state === 'some').map((r) => r.id))
  if (!u && preset) nextTick(() => amountBox.value?.focus())
}

// ── 1. Name: suggestions while typing ──
const listOpen = ref(false)
const hi = ref(-1) // the suggestion picked with the arrow keys
const taken = computed(() => rental.utilities.filter((u) => u.id !== props.id).map((u) => u.name))
const matches = computed(() => suggestUtilities(name.value, taken.value))
const popular = computed(() => suggestUtilities('', taken.value).slice(0, 8))
// Names compared as the database compares them: spaces tidied, capitals not counted
const tidy = (s) => String(s ?? '').trim().replace(/\s+/g, ' ').toLowerCase()
const sameAs = (a, b) => tidy(a) === tidy(b)
const showList = computed(() => listOpen.value && matches.value.length > 0 && !(matches.value.length === 1 && sameAs(matches.value[0].name, name.value)))
watch(name, () => (hi.value = -1))
// As the database saves it: spaces tidied, first letter capital
const displayName = computed(() => {
  const n = name.value.trim().replace(/\s+/g, ' ')
  return n ? n[0].toUpperCase() + n.slice(1) : ''
})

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

// ── 2. Amount (written with commas as it is typed), and how often it is paid ──
function onAmount(e) {
  const digits = String(e.target.value).replace(/[^\d]/g, '').replace(/^0+(?=\d)/, '').slice(0, 9)
  amountText.value = digits ? Number(digits).toLocaleString('en-UG') : ''
}
const freq = computed(() => frequencyOf({ frequency: frequency.value }))
const per = computed(() => freq.value.per) // "a month", "a week", "every 3 months"
const every = computed(() => freq.value.label.toLowerCase()) // "every month"
const minAmount = computed(() => minUtilityAmount(frequency.value))
const FREQ_OPTIONS = FREQUENCIES.map((f) => ({ value: f.value, label: f.label, hint: f.days === 1 ? '1 day' : `${f.days} days` }))
const QUICK_FOR = {
  daily: [500, 1000, 1500, 2000, 5000],
  weekly: [2000, 5000, 7000, 10000, 20000],
  monthly: [5000, 10000, 20000, 30000, 50000],
  quarterly: [15000, 30000, 60000, 90000, 150000],
  half_yearly: [30000, 60000, 120000, 180000, 300000],
  yearly: [60000, 120000, 240000, 360000, 600000],
}
const QUICK = computed(() => QUICK_FOR[frequency.value] ?? QUICK_FOR.monthly)
// Tenants pay any amount. An example: what one and a half times the amount pays for ("UGX 45,000 pays for 1 month 15 days")
const example = computed(() => {
  if (amount.value < minAmount.value || amount.value > 50_000_000) return null
  const u = { amount: amount.value, frequency: frequency.value }
  const money = freq.value.days === 1 ? amount.value * 3 : Math.round((amount.value * 1.5) / 100) * 100
  const days = daysFor(u, money)
  return days ? { money, text: durationText(days, u) } : null
})

// ── 3. How tenants pay ──
function toggleMethod(id) {
  methods.value = methods.value.includes(id) ? methods.value.filter((m) => m !== id) : [...methods.value, id]
}
const hasMomo = computed(() => rental.payAccountsOf().length > 0)
const hasBank = computed(() => rental.bankAccountsOf().length > 0)
const numbersOpen = ref(false)

// ── 4. Who pays ──
const tenantOf = (propertyId) => rental.tenantForProperty(propertyId) ?? null
const rentals = computed(() =>
  rental.rentals
    .slice()
    .sort((a, b) => naturalCompare(a.name, b.name))
    .map((r) => {
      const rooms = rental.roomsOf(r.id).map((p) => ({ id: p.id, name: p.name, tenant: tenantOf(p.id) }))
      const whole = rentalIds.value.includes(r.id)
      const picked = rooms.filter((p) => propertyIds.value.includes(p.id)).length
      // all: the whole rental, or every room ticked one by one · some: a few rooms · none
      const state = whole || (rooms.length > 0 && picked === rooms.length) ? 'all' : picked ? 'some' : 'none'
      return { id: r.id, name: r.name, location: r.location, rooms, whole, picked, state, renting: rooms.filter((p) => p.tenant).length }
    }),
)
// Houses on their own (and any room whose rental is gone)
const houses = computed(() =>
  rental.properties
    .filter((p) => !p.rentalId || !rental.rentalById(p.rentalId))
    .sort((a, b) => naturalCompare(a.name, b.name))
    .map((p) => ({ id: p.id, name: p.name, location: p.location, tenant: tenantOf(p.id) })),
)
const togglePlace = (id) => (propertyIds.value = propertyIds.value.includes(id) ? propertyIds.value.filter((x) => x !== id) : [...propertyIds.value, id])
// The rental's own tick: all of it (rooms added later too), or none of it
function toggleRental(r) {
  const roomIds = r.rooms.map((p) => p.id)
  propertyIds.value = propertyIds.value.filter((x) => !roomIds.includes(x))
  rentalIds.value = r.state === 'all' ? rentalIds.value.filter((x) => x !== r.id) : [...new Set([...rentalIds.value, r.id])]
}
// A room: untick one room of a whole rental → every other room stays ticked, one by one
function toggleRoom(r, p) {
  if (!r.whole) return togglePlace(p.id)
  rentalIds.value = rentalIds.value.filter((x) => x !== r.id)
  propertyIds.value = [...new Set([...propertyIds.value, ...r.rooms.filter((x) => x.id !== p.id).map((x) => x.id)])]
}
const roomOn = (r, p) => r.whole || propertyIds.value.includes(p.id)
function toggleOpen(id) {
  const s = new Set(open.value)
  if (s.has(id)) s.delete(id)
  else s.add(id)
  open.value = s
}
const everything = computed(() => (rentals.value.length || houses.value.length) && rentals.value.every((r) => r.state === 'all') && houses.value.every((h) => propertyIds.value.includes(h.id)))
function tickAll() {
  if (everything.value) {
    rentalIds.value = []
    propertyIds.value = []
    return
  }
  rentalIds.value = rentals.value.map((r) => r.id)
  propertyIds.value = houses.value.map((h) => h.id)
}

// Search (shown when there are many places): a rental's name shows all its rooms; a room or tenant shows that room
const q = ref('')
const searching = computed(() => q.value.trim().length > 0)
const roomTotal = computed(() => rentals.value.reduce((n, r) => n + r.rooms.length, 0) + houses.value.length)
const shownRentals = computed(() => {
  if (!searching.value) return rentals.value.map((r) => ({ ...r, list: r.rooms, found: false }))
  const hit = searcher(q.value)
  return rentals.value
    .map((r) => {
      if (hit(r.name, r.location)) return { ...r, list: r.rooms, found: false }
      const list = r.rooms.filter((p) => hit(p.name, p.tenant?.name, p.tenant?.phone))
      return list.length ? { ...r, list, found: true } : null
    })
    .filter(Boolean)
})
const shownHouses = computed(() => {
  if (!searching.value) return houses.value
  const hit = searcher(q.value)
  return houses.value.filter((h) => hit(h.name, h.location, h.tenant?.name, h.tenant?.phone))
})
const expanded = (r) => r.found || open.value.has(r.id)

// Who pays it now (as public.utility_applies): nothing ticked = nobody, never "everyone"
const nonePicked = computed(() => scope.value === 'some' && !rentalIds.value.length && !propertyIds.value.length)
const draft = computed(() => ({
  rentalIds: scope.value === 'some' ? rentalIds.value : [],
  propertyIds: scope.value === 'some' ? propertyIds.value : [],
}))
const payers = computed(() =>
  nonePicked.value
    ? []
    : rental.currentTenants
        .filter((t) => utilityApplies(draft.value, rental.propertyById(t.propertyId)))
        .sort((a, b) => naturalCompare(rental.placeName(a.propertyId), rental.placeName(b.propertyId))),
)
const inAll = computed(() => (amount.value >= minAmount.value ? amount.value * payers.value.length : 0)) // each period
const allTenants = computed(() => rental.currentTenants.length)
// What is ticked, in words: "1 whole rental · 3 rooms · 2 houses"
const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`
const tickedText = computed(() => {
  const whole = rentals.value.filter((r) => r.whole).length
  const rooms = rentals.value.reduce((n, r) => n + (r.whole ? 0 : r.picked), 0)
  const homes = houses.value.filter((h) => propertyIds.value.includes(h.id)).length
  const out = [whole && plural(whole, 'whole rental'), rooms && plural(rooms, 'room'), homes && plural(homes, 'house')].filter(Boolean)
  return out.length ? out.join(' · ') : 'Nothing ticked yet'
})
// Ticked places with nobody renting them now
const emptyTicked = computed(() => {
  if (scope.value !== 'some') return 0
  let n = 0
  for (const r of rentals.value) n += r.rooms.filter((p) => !p.tenant && roomOn(r, p)).length
  return n + houses.value.filter((h) => !h.tenant && propertyIds.value.includes(h.id)).length
})
const showWho = ref(false)
const initials = (n) => String(n ?? '').trim().split(/\s+/).map((w) => w[0] ?? '').slice(0, 2).join('').toUpperCase() || '?'
const AVATAR = ['#0f766e', '#0369a1', '#7c3aed', '#b45309', '#be123c', '#047857', '#4338ca', '#a16207']
const avatarStyle = (n) => ({ background: AVATAR[[...String(n ?? '')].reduce((s, c) => s + c.charCodeAt(0), 0) % AVATAR.length] })

// ── Checks ──
const dup = computed(() => displayName.value.length >= 2 && taken.value.some((n) => sameAs(n, name.value))) // told at once
const errors = computed(() => ({
  name: displayName.value.length < 2 ? 'Enter the name of the utility.' : displayName.value.length > 60 ? 'Use 60 letters or fewer.' : taken.value.some((n) => sameAs(n, name.value)) ? `You already have ${displayName.value}.` : '',
  amount: amount.value < minAmount.value ? `Enter the amount each tenant pays ${per.value} (at least ${formatUGX(minAmount.value)}).` : amount.value > 50_000_000 ? 'That amount is too large.' : '',
  methods: methods.value.length ? '' : 'Choose at least one way to pay.',
  scope: nonePicked.value ? 'Tick at least one house, room or rental, or choose Every tenant.' : '',
}))
const valid = computed(() => Object.values(errors.value).every((e) => !e))
const steps = computed(() => [
  { key: 'name', label: 'Name', done: !errors.value.name },
  { key: 'amount', label: 'Amount and how often', done: !errors.value.amount },
  { key: 'methods', label: 'Ways to pay', done: !errors.value.methods },
  { key: 'scope', label: 'Who pays it', done: !errors.value.scope },
])
const left = computed(() => steps.value.filter((s) => !s.done).length)
const bad = (key) => (touched.value && errors.value[key] ? 'true' : undefined)

// ── What tenants see: the message the database sends when this is saved (save_utility, database/79) ──
const money = computed(() => (amount.value >= minAmount.value ? formatUGX(amount.value) : 'UGX …'))
const notice = computed(() => {
  if (!active.value) return null
  const n = displayName.value || 'This utility'
  const from = fullDate(today.value)
  if (!editing.value) return { title: 'New utility', body: `Your landlord added ${displayName.value || 'a utility'}: ${money.value} ${per.value}, from ${from}. You can pay it on the Utilities page.` }
  const u = utility.value
  if (!u) return null
  if (!u.active) return { title: 'Utility on again', body: `${n} is on again: ${money.value} ${per.value}, from ${from}. You can pay it on the Utilities page.` }
  if (amount.value !== u.amount || frequency.value !== frequencyOf(u).value) {
    return {
      title: amount.value !== u.amount ? 'Utility amount changed' : 'Utility changed',
      body: `${n} is now ${money.value} ${per.value} (it was ${formatUGX(u.amount)} ${perText(u)}). Days you already paid for are not affected.`,
    }
  }
  return null
})
const toldText = computed(() => {
  const n = payers.value.length
  if (!notice.value) return active.value ? 'No message is sent: what tenants pay has not changed.' : 'Paused: nobody is asked to pay it, and no message is sent.'
  if (!n) return 'No tenant pays it yet, so nobody gets this message now.'
  return `${plural(n, 'tenant')} get${n === 1 ? 's' : ''} this message when you save.`
})

// ── Save ──
async function save() {
  touched.value = true
  error.value = ''
  if (busy.value) return
  if (!valid.value) {
    nextTick(() => document.querySelector('[data-bad="true"]')?.scrollIntoView({ behavior: 'smooth', block: 'center' }))
    return
  }
  busy.value = true
  try {
    const id = await rental.saveUtility({
      id: props.id || null,
      name: displayName.value,
      amount: amount.value,
      frequency: frequency.value,
      methods: METHODS.map((m) => m.id).filter((m) => methods.value.includes(m)),
      rentalIds: draft.value.rentalIds,
      propertyIds: draft.value.propertyIds,
      note: note.value,
      active: active.value,
    })
    saved = true
    const n = payers.value.length
    const path = `/landlord/utilities/${id || props.id}`
    if (editing.value) {
      flashOn(path, notice.value && n ? `Changes saved. ${n === 1 ? 'The tenant who pays it has' : `The ${n} tenants who pay it have`} been told.` : 'Changes saved.')
      // Back to the utility's page (the page before this one), or open it
      if (String(window.history.state?.back ?? '').split('?')[0] === path) router.back()
      else router.replace(path)
    } else {
      flashOn(path, `${displayName.value} added. ${n ? `${n === 1 ? 'The tenant who pays it has' : `The ${n} tenants who pay it have`} been told.` : 'No tenant pays it yet.'}`)
      router.replace(path)
    }
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}

// ── Leaving ──
function back() {
  if (window.history.state?.back) router.back()
  else router.push(editing.value ? detailPath.value : '/landlord/utilities')
}
onBeforeRouteLeave(() => {
  if (saved || !dirty.value) return true
  return askConfirm({
    title: 'Leave without saving?',
    text: editing.value ? 'Your changes to this utility are not saved.' : 'This utility is not added yet. What you entered is lost.',
    confirm: 'Leave',
    cancel: 'Keep editing',
    tone: 'danger',
  })
})
const beforeUnload = (e) => {
  if (saved || !dirty.value) return
  e.preventDefault()
  e.returnValue = ''
}
onMounted(() => window.addEventListener('beforeunload', beforeUnload))
onBeforeUnmount(() => window.removeEventListener('beforeunload', beforeUnload))

// Last, so that everything fill() reads already exists
watch([utility, () => rental.loaded], fill, { immediate: true })
// The same page kept for another utility (the router reuses it): start again with that one
watch(
  () => props.id,
  () => {
    filled.value = false
    touched.value = false
    error.value = ''
    q.value = ''
    showWho.value = false
    saved = false
    fill()
  },
)
</script>

<template>
  <div class="mx-auto max-w-5xl pb-32 lg:pb-10">
    <!-- Back, and what this page is -->
    <div class="mb-4 flex items-center gap-2">
      <button type="button" class="uf-back" data-utility-form-back @click="back"><ArrowLeft class="size-[1.1rem]" /> {{ editing && utility ? utility.name : 'Utilities' }}</button>
      <p class="ml-auto truncate text-xs font-semibold tracking-[0.12em] text-slate-400 uppercase">{{ editing ? 'Edit utility' : 'New utility' }}</p>
    </div>

    <!-- Still loading, or gone -->
    <div v-if="!filled && !rental.loaded" class="space-y-4" aria-busy="true" aria-label="Loading">
      <div class="uf-skel h-44 rounded-[1.75rem]" />
      <div class="uf-skel h-36 rounded-3xl" />
      <div class="uf-skel h-36 rounded-3xl" />
    </div>
    <div v-else-if="!filled" class="sheet">
      <EmptyState kind="missing" title="This utility is no longer here" text="It may have been deleted." to="/landlord/utilities" action="Back to utilities" />
    </div>

    <template v-else>
      <!-- The utility as it is being made -->
      <section class="page-hero rise px-5 py-6 sm:px-8 sm:py-7" data-utility-hero>
        <div class="flex items-center gap-4">
          <span class="uf-hero-ico"><UtilityIcon :name="displayName" size="xl" /></span>
          <div class="min-w-0 flex-1">
            <p class="text-xs font-semibold tracking-[0.14em] text-white/70 uppercase">{{ editing ? 'Edit utility' : 'Add a utility' }}</p>
            <h1 class="mt-1 truncate text-[1.5rem] leading-tight font-bold tracking-tight sm:text-3xl">{{ displayName || 'Name your utility' }}</h1>
            <p class="mt-1 text-sm text-white/80">{{ editing ? 'Change it here. Tenants are told when what they pay changes.' : `Tenants pay it ${every} on top of rent, and get a receipt.` }}</p>
          </div>
        </div>
        <div class="uf-stats mt-5">
          <div class="hero-stat uf-stat">
            <p class="hero-stat-label">Each tenant</p>
            <p class="uf-stat-value tabular-nums">{{ amount >= minAmount ? amount.toLocaleString('en-UG') : '—' }}</p>
            <p class="uf-stat-sub" data-hero-per>UGX {{ per }}</p>
          </div>
          <div class="hero-stat uf-stat">
            <p class="hero-stat-label">Pay it</p>
            <p class="uf-stat-value tabular-nums" data-hero-payers>{{ payers.length }}</p>
            <p class="uf-stat-sub">tenant{{ payers.length === 1 ? '' : 's' }} now</p>
          </div>
          <div class="hero-stat uf-stat" :title="inAll ? formatUGX(inAll) : ''">
            <p class="hero-stat-label">In all</p>
            <p class="uf-stat-value tabular-nums">{{ inAll ? millionsUGX(inAll) : '—' }}</p>
            <p class="uf-stat-sub">UGX {{ per }}</p>
          </div>
        </div>
      </section>

      <div class="mt-6 grid gap-6 lg:grid-cols-[minmax(0,1fr)_21rem] lg:items-start">
        <form id="utility-form" class="space-y-4" novalidate data-utility-form @submit.prevent="save">
          <!-- 1. What it is -->
          <section class="uf-card rise" style="--d: 40ms" :data-bad="bad('name')">
            <header class="uf-head">
              <span class="uf-num" :class="!errors.name && 'uf-num-done'"><Check v-if="!errors.name" class="size-4" stroke-width="3" /><template v-else>1</template></span>
              <div class="min-w-0">
                <h2 class="uf-title"><label for="ut-name">What is it?</label></h2>
                <p class="uf-sub">Pick one, or type your own name.</p>
              </div>
            </header>
            <div class="relative">
              <UtilityIcon :name="name" size="sm" class="pointer-events-none absolute top-1/2 left-2 z-[1] -translate-y-1/2" />
              <input
                id="ut-name"
                ref="nameBox"
                v-model="name"
                class="input ut-name h-14 pr-11 pl-[3.35rem] text-base font-semibold"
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
            </div>
            <p v-if="(touched || dup) && errors.name" class="field-error mt-1.5">{{ errors.name }}</p>
            <p v-else-if="!editing && !showList && displayName.length >= 2 && !matches.some((s) => sameAs(s.name, name))" class="mt-1.5 text-xs text-slate-500">Your own name: it is saved as “{{ displayName }}”.</p>
            <!-- Popular ones, one tap away -->
            <div v-if="!name.trim() && popular.length" class="mt-3 flex flex-wrap gap-1.5" data-popular>
              <button v-for="s in popular" :key="s.name" type="button" class="uf-pop" @click="pick(s)">
                <component :is="utilityLook(s.name).icon" class="size-3.5" /> {{ s.name }}
              </button>
            </div>
          </section>

          <!-- 2. Amount -->
          <section class="uf-card rise" style="--d: 80ms" :data-bad="bad('amount')">
            <header class="uf-head">
              <span class="uf-num" :class="!errors.amount && 'uf-num-done'"><Check v-if="!errors.amount" class="size-4" stroke-width="3" /><template v-else>2</template></span>
              <div class="min-w-0">
                <h2 class="uf-title">How much, and how often?</h2>
                <p class="uf-sub">What each tenant pays, and how often they pay it.</p>
              </div>
            </header>
            <label class="label" for="ut-frequency">How often is it paid?</label>
            <BaseSelect id="ut-frequency" v-model="frequency" :options="FREQ_OPTIONS" :icon="Repeat" :search-from="99" data-frequency />
            <label class="label mt-3.5" for="ut-amount">Amount</label>
            <div class="ut-money">
              <span class="ut-cur">UGX</span>
              <input id="ut-amount" ref="amountBox" :value="amountText" class="ut-amount tabular-nums" inputmode="numeric" placeholder="0" autocomplete="off" data-cap="off" @input="onAmount" />
              <span class="ut-per" data-per>{{ per }}</span>
            </div>
            <div class="mt-2.5 flex flex-wrap gap-1.5">
              <button v-for="v in QUICK" :key="v" type="button" class="ut-chip" :class="amount === v && 'ut-chip-on'" @click="amountText = v.toLocaleString('en-UG')">{{ v.toLocaleString('en-UG') }}</button>
            </div>
            <p v-if="touched && errors.amount" class="field-error mt-1.5">{{ errors.amount }}</p>
            <p v-else-if="amount >= minAmount && payers.length" class="mt-2 text-xs text-slate-500">
              {{ formatUGX(amount) }} × {{ plural(payers.length, 'tenant') }} = <strong class="text-slate-800">{{ formatUGX(inAll) }}</strong> {{ per }}
            </p>
            <p v-if="example" class="ut-tip mt-2.5" data-frequency-example>
              <Info class="mt-px size-3.5 shrink-0" />
              <span>Tenants can pay any amount: the days it pays for are worked out for them. {{ formatUGX(example.money) }} pays for {{ example.text }}.</span>
            </p>
          </section>

          <!-- 3. How tenants pay -->
          <section class="uf-card rise" style="--d: 120ms" :data-bad="bad('methods')">
            <header class="uf-head">
              <span class="uf-num" :class="!errors.methods && 'uf-num-done'"><Check v-if="!errors.methods" class="size-4" stroke-width="3" /><template v-else>3</template></span>
              <div class="min-w-0">
                <h2 class="uf-title">How can tenants pay it?</h2>
                <p class="uf-sub">Tick every way you take. They choose one when they pay.</p>
              </div>
            </header>
            <div class="grid gap-2 sm:grid-cols-3" role="group" aria-label="Ways to pay">
              <button
                v-for="m in METHODS"
                :key="m.id"
                type="button"
                class="ut-method"
                :class="methods.includes(m.id) && 'ut-method-on'"
                :aria-pressed="methods.includes(m.id)"
                :data-method="m.id"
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
            <p v-if="methods.includes('mobile_money') && !hasMomo" class="ut-warn mt-2.5">
              <Info class="size-3.5 shrink-0" />
              <span class="flex-1">You have no mobile money number yet, so tenants can't pay this way.</span>
              <button type="button" class="ut-warn-btn" @click="numbersOpen = true">Add number</button>
            </p>
            <p v-if="methods.includes('bank') && !hasBank" class="ut-warn mt-2.5">
              <Info class="size-3.5 shrink-0" />
              <span class="flex-1">You have no bank account yet, so tenants can't pay by bank.</span>
              <button type="button" class="ut-warn-btn" @click="numbersOpen = true">Add account</button>
            </p>
          </section>

          <!-- 4. Who pays -->
          <section class="uf-card rise" style="--d: 160ms" :data-bad="bad('scope')" data-who-pays>
            <header class="uf-head">
              <span class="uf-num" :class="!errors.scope && 'uf-num-done'"><Check v-if="!errors.scope" class="size-4" stroke-width="3" /><template v-else>4</template></span>
              <div class="min-w-0">
                <h2 class="uf-title">Who pays it?</h2>
                <p class="uf-sub">Every tenant, or only the houses and rooms you tick.</p>
              </div>
            </header>

            <div class="grid gap-2 sm:grid-cols-2" role="radiogroup" aria-label="Who pays it">
              <button type="button" role="radio" class="uf-choice" :class="scope === 'all' && 'uf-choice-on'" :aria-checked="scope === 'all'" data-scope="all" @click="scope = 'all'">
                <span class="uf-choice-ico"><Users class="size-[1.1rem]" /></span>
                <span class="min-w-0 flex-1 text-left">
                  <span class="block text-sm font-semibold">Every tenant</span>
                  <span class="block text-[11px] leading-snug opacity-75">All {{ allTenants }} now, and whoever moves in later</span>
                </span>
                <span class="uf-dot" />
              </button>
              <button type="button" role="radio" class="uf-choice" :class="scope === 'some' && 'uf-choice-on'" :aria-checked="scope === 'some'" data-scope="some" @click="scope = 'some'">
                <span class="uf-choice-ico"><Building2 class="size-[1.1rem]" /></span>
                <span class="min-w-0 flex-1 text-left">
                  <span class="block text-sm font-semibold">Choose places</span>
                  <span class="block text-[11px] leading-snug opacity-75">Only the houses, rooms or rentals you tick</span>
                </span>
                <span class="uf-dot" />
              </button>
            </div>

            <!-- The places to tick -->
            <div v-if="scope === 'some'" class="uf-picker mt-3" data-places>
              <p v-if="gone" class="ut-warn mb-3"><Info class="size-3.5 shrink-0" /> {{ plural(gone, 'place') }} it was for {{ gone === 1 ? 'was' : 'were' }} deleted. Tick where it applies now.</p>

              <div v-if="rentals.length || houses.length" class="uf-toolbar">
                <div v-if="roomTotal > 6" class="relative min-w-0 flex-1">
                  <Search class="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-slate-400" />
                  <input v-model="q" class="input h-10 rounded-xl pr-9 pl-9 text-sm" placeholder="Search a place or tenant" aria-label="Search a place or tenant" data-places-search />
                  <button v-if="q" type="button" class="uf-clear" aria-label="Clear search" @click="q = ''"><X class="size-3.5" /></button>
                </div>
                <p v-else class="min-w-0 flex-1 truncate text-xs font-medium text-slate-500" data-ticked>{{ tickedText }}</p>
                <button type="button" class="uf-tickall" data-tick-all @click="tickAll">{{ everything ? 'Clear all' : 'Tick all' }}</button>
              </div>
              <p v-if="roomTotal > 6" class="mt-2 px-1 text-xs font-medium text-slate-500" data-ticked>{{ tickedText }}</p>

              <div class="mt-2.5 space-y-2">
                <!-- Rentals: tick the whole rental, or open it and tick rooms -->
                <div v-for="r in shownRentals" :key="r.id" class="uf-group" :class="r.state !== 'none' && 'uf-group-on'" :data-rental="r.id">
                  <div class="flex items-stretch">
                    <button
                      type="button"
                      role="checkbox"
                      class="uf-row uf-row-head min-w-0 flex-1"
                      :aria-checked="r.state === 'all' ? 'true' : r.state === 'some' ? 'mixed' : 'false'"
                      @click="toggleRental(r)"
                    >
                      <span class="uf-box" :class="r.state !== 'none' && 'uf-box-on'">
                        <Minus v-if="r.state === 'some'" class="size-3" stroke-width="3.5" /><Check v-else class="size-3" stroke-width="3" />
                      </span>
                      <span class="icon-tile tile-teal uf-gtile"><Building2 class="size-4" /></span>
                      <span class="min-w-0 flex-1 text-left">
                        <span class="block truncate text-sm font-bold text-slate-900">{{ r.name }}</span>
                        <span class="block truncate text-xs text-slate-500">
                          {{ plural(r.rooms.length, 'room') }} · {{ r.renting }} rented<template v-if="r.whole"> · <span class="font-semibold text-brand-700">whole rental</span></template><template v-else-if="r.picked"> · <span class="font-semibold text-brand-700">{{ r.picked }} of {{ r.rooms.length }} ticked</span></template>
                        </span>
                      </span>
                    </button>
                    <button
                      v-if="r.rooms.length"
                      type="button"
                      class="uf-expand"
                      :class="expanded(r) && 'uf-expand-open'"
                      :aria-expanded="expanded(r)"
                      :aria-label="`${expanded(r) ? 'Hide' : 'Show'} the rooms of ${r.name}`"
                      :data-expand="r.id"
                      @click="toggleOpen(r.id)"
                    >
                      <span class="hidden text-xs font-semibold sm:inline">Rooms</span><ChevronDown class="size-4" />
                    </button>
                  </div>
                  <ul v-if="expanded(r)" class="uf-rooms">
                    <li v-for="p in r.list" :key="p.id">
                      <button type="button" role="checkbox" class="uf-row" :aria-checked="roomOn(r, p)" :data-room="p.id" @click="toggleRoom(r, p)">
                        <span class="uf-box" :class="roomOn(r, p) && 'uf-box-on'"><Check class="size-3" stroke-width="3" /></span>
                        <span v-if="p.tenant" class="uf-ava" :style="avatarStyle(p.tenant.name)">{{ initials(p.tenant.name) }}</span>
                        <span v-else class="uf-ava uf-ava-empty"><Home class="size-3.5" /></span>
                        <span class="min-w-0 flex-1 text-left">
                          <span class="block truncate text-sm font-semibold text-slate-900">{{ p.name }}</span>
                          <span class="block truncate text-xs" :class="p.tenant ? 'text-slate-500' : 'text-slate-400'">{{ p.tenant ? p.tenant.name : 'Empty: whoever moves in pays it' }}</span>
                        </span>
                      </button>
                    </li>
                  </ul>
                  <p v-if="r.whole && expanded(r)" class="uf-note">Rooms you add to {{ r.name }} later pay it too.</p>
                </div>

                <!-- Houses -->
                <div v-if="shownHouses.length" class="uf-group" :class="shownHouses.some((h) => propertyIds.includes(h.id)) && 'uf-group-on'">
                  <p v-if="rentals.length" class="uf-group-label"><Home class="size-3.5" /> Houses</p>
                  <ul class="uf-rooms uf-rooms-flat">
                    <li v-for="h in shownHouses" :key="h.id">
                      <button type="button" role="checkbox" class="uf-row" :aria-checked="propertyIds.includes(h.id)" :data-house="h.id" @click="togglePlace(h.id)">
                        <span class="uf-box" :class="propertyIds.includes(h.id) && 'uf-box-on'"><Check class="size-3" stroke-width="3" /></span>
                        <span v-if="h.tenant" class="uf-ava" :style="avatarStyle(h.tenant.name)">{{ initials(h.tenant.name) }}</span>
                        <span v-else class="uf-ava uf-ava-empty"><Home class="size-3.5" /></span>
                        <span class="min-w-0 flex-1 text-left">
                          <span class="block truncate text-sm font-semibold text-slate-900">{{ h.name }}</span>
                          <span class="block truncate text-xs" :class="h.tenant ? 'text-slate-500' : 'text-slate-400'">{{ h.tenant ? h.tenant.name : 'Empty: whoever moves in pays it' }}</span>
                        </span>
                        <span v-if="h.location" class="hidden max-w-[9rem] shrink-0 items-center gap-1 truncate text-[11px] text-slate-400 sm:flex"><MapPin class="size-3 shrink-0" />{{ h.location }}</span>
                      </button>
                    </li>
                  </ul>
                </div>

                <p v-if="searching && !shownRentals.length && !shownHouses.length" class="rounded-2xl bg-slate-50 px-4 py-5 text-center text-sm text-slate-500">Nothing matches “{{ q.trim() }}”.</p>
                <div v-if="!rentals.length && !houses.length" class="rounded-2xl bg-slate-50 px-4 py-5 text-center text-sm text-slate-500">
                  You have no houses or rooms yet. Choose <strong class="text-slate-800">Every tenant</strong>, or add your places first.
                  <RouterLink to="/landlord/properties" class="mt-2 flex items-center justify-center gap-1 font-semibold text-brand-700"><Plus class="size-4" /> Add a house</RouterLink>
                </div>
              </div>
            </div>
            <p v-if="touched && errors.scope" class="field-error mt-2">{{ errors.scope }}</p>

            <!-- Who pays it now -->
            <div class="uf-payers mt-4" data-payers>
              <div class="flex items-center gap-3">
                <div v-if="payers.length" class="uf-stack" aria-hidden="true">
                  <span v-for="t in payers.slice(0, 4)" :key="t.id" class="uf-ava uf-ava-sm" :style="avatarStyle(t.name)">{{ initials(t.name) }}</span>
                  <span v-if="payers.length > 4" class="uf-ava uf-ava-sm uf-ava-more">+{{ payers.length - 4 }}</span>
                </div>
                <span v-else class="uf-ava uf-ava-empty"><Users class="size-3.5" /></span>
                <div class="min-w-0 flex-1">
                  <p class="text-sm font-semibold text-slate-900" data-payers-count>
                    {{ nonePicked ? 'Nobody pays it yet' : payers.length ? `${plural(payers.length, 'tenant')} pay${payers.length === 1 ? 's' : ''} it now` : 'No tenant pays it now' }}<template v-if="inAll"> · <span class="text-brand-700 tabular-nums">{{ formatUGX(inAll) }}</span> {{ per }}</template>
                  </p>
                  <p class="text-xs text-slate-500">
                    <template v-if="nonePicked">Tick the places that pay it.</template>
                    <template v-else-if="scope === 'all'">Tenants who move in later pay it too.</template>
                    <template v-else-if="emptyTicked">{{ plural(emptyTicked, 'ticked place') }} {{ emptyTicked === 1 ? 'is' : 'are' }} empty: whoever moves in pays it.</template>
                    <template v-else>It goes with the place: whoever rents it pays it.</template>
                  </p>
                </div>
                <button v-if="payers.length" type="button" class="uf-link" :aria-expanded="showWho" data-see-who @click="showWho = !showWho">{{ showWho ? 'Hide' : 'See who' }}</button>
              </div>
              <ul v-if="showWho && payers.length" class="uf-plist mt-3">
                <li v-for="t in payers" :key="t.id" class="flex items-center gap-2.5 py-2">
                  <span class="uf-ava uf-ava-sm" :style="avatarStyle(t.name)">{{ initials(t.name) }}</span>
                  <span class="min-w-0 flex-1 truncate text-sm font-medium text-slate-800">{{ t.name }}</span>
                  <span class="max-w-[50%] shrink-0 truncate text-xs text-slate-500">{{ rental.placeName(t.propertyId) }}</span>
                </li>
              </ul>
            </div>
          </section>

          <!-- 5. Note (and on / paused) -->
          <section class="uf-card rise" style="--d: 200ms">
            <header class="uf-head">
              <span class="uf-num" :class="note.trim() && 'uf-num-done'"><Check v-if="note.trim()" class="size-4" stroke-width="3" /><template v-else>5</template></span>
              <div class="min-w-0">
                <h2 class="uf-title"><label for="ut-note">Note for tenants</label> <span class="text-sm font-normal text-slate-400">(optional)</span></h2>
                <p class="uf-sub">Shown to tenants with the utility.</p>
              </div>
            </header>
            <textarea id="ut-note" v-model="note" class="input min-h-[5.5rem] py-2.5" maxlength="300" placeholder="e.g. Pay by the 5th of each month" />
            <p class="mt-1 text-right text-[11px] text-slate-400 tabular-nums">{{ note.length }}/300</p>

            <button v-if="editing" type="button" class="ut-switch mt-3" :class="active ? 'ut-switch-on' : 'ut-switch-off'" :aria-pressed="active" data-active-switch @click="active = !active">
              <span class="ut-switch-ico"><component :is="active ? Play : Pause" class="size-4" /></span>
              <span class="min-w-0 flex-1 text-left">
                <span class="block text-sm font-semibold">{{ active ? `On: tenants pay it ${every}` : 'Paused: nobody pays it' }}</span>
                <span class="block text-xs opacity-75">{{ active ? 'Tap to pause it' : 'Tap to turn it on again (tenants pay from today)' }}</span>
              </span>
              <span class="ut-knob" aria-hidden="true"><span /></span>
            </button>
          </section>

          <p v-if="error" class="form-error lg:hidden" role="alert">{{ error }}</p>
        </form>

        <!-- What tenants see, and Save (on a phone: under the form, with Save in the bar at the bottom) -->
        <aside class="space-y-4 lg:sticky lg:top-6">
          <div class="uf-preview rise" style="--d: 120ms" data-preview>
            <p class="uf-preview-label"><Smartphone class="size-3.5" /> What your tenants see</p>
            <div class="uf-screen">
              <div v-if="notice" class="uf-notif" data-preview-notice>
                <span class="uf-notif-ico"><BellRing class="size-4" /></span>
                <div class="min-w-0 flex-1">
                  <p class="flex items-center justify-between gap-2 text-[11px] text-slate-400"><span class="font-semibold text-slate-700">Renta UG</span><span>now</span></p>
                  <p class="text-[13px] font-bold text-slate-900">{{ notice.title }}</p>
                  <p class="mt-0.5 text-xs leading-relaxed text-slate-600">{{ notice.body }}</p>
                </div>
              </div>
              <div class="uf-tcard" :class="!active && 'uf-tcard-off'">
                <div class="flex items-center gap-3">
                  <UtilityIcon :name="displayName" />
                  <div class="min-w-0 flex-1">
                    <p class="truncate text-[15px] font-bold text-slate-900">{{ displayName || 'Your utility' }}</p>
                    <p class="text-sm font-semibold text-slate-700 tabular-nums">{{ money }} <span class="font-medium text-slate-400">{{ per }}</span></p>
                  </div>
                  <span class="uf-due" :class="!active && 'uf-due-off'">{{ active ? 'To pay' : 'Paused' }}</span>
                </div>
                <p class="mt-2.5 text-xs text-slate-500">{{ active ? `Paid ${every}, any amount at a time` : 'Nothing to pay while it is paused' }}</p>
                <div v-if="methods.length" class="mt-2 flex flex-wrap gap-1.5">
                  <span v-for="m in METHODS.filter((x) => methods.includes(x.id))" :key="m.id" class="uf-way"><component :is="m.icon" class="size-3" /> {{ m.label }}</span>
                </div>
                <p v-if="note.trim()" class="uf-bubble">{{ note.trim() }}</p>
              </div>
            </div>
            <p class="uf-told"><BellRing class="mt-0.5 size-3.5 shrink-0" /> <span data-told>{{ toldText }}</span></p>
          </div>

          <div class="uf-savebox max-lg:hidden">
            <ul class="space-y-2">
              <li v-for="s in steps" :key="s.key" class="flex items-center gap-2 text-sm" :class="s.done ? 'text-slate-800' : 'text-slate-400'">
                <CheckCircle2 v-if="s.done" class="size-4 text-emerald-600" /><CircleDashed v-else class="size-4" /> {{ s.label }}
              </li>
            </ul>
            <p v-if="error" class="form-error mt-4" role="alert">{{ error }}</p>
            <button type="submit" form="utility-form" class="btn-primary mt-4 h-12 w-full rounded-2xl text-[15px]" :data-busy="busy" :disabled="busy" data-utility-save>
              <Check class="size-4" stroke-width="3" /> {{ busy ? 'Saving…' : editing ? 'Save changes' : 'Add utility' }}
            </button>
            <button type="button" class="btn-secondary mt-2 h-11 w-full rounded-2xl" :disabled="busy" @click="back">Cancel</button>
          </div>
        </aside>
      </div>

      <!-- Phone: the total and Save, always in reach -->
      <div class="uf-bar lg:hidden">
        <div class="mx-auto flex max-w-5xl items-center gap-3 px-4">
          <div class="min-w-0 flex-1">
            <p class="text-[11px] font-semibold tracking-wide uppercase" :class="left ? 'text-slate-400' : 'text-emerald-600'">{{ left ? `${left} step${left === 1 ? '' : 's'} left` : 'Ready to save' }}</p>
            <p class="truncate text-[15px] font-bold text-slate-900 tabular-nums">{{ inAll ? `${formatUGX(inAll)} ${per}` : amount >= minAmount ? `${formatUGX(amount)} each` : displayName || 'New utility' }}</p>
          </div>
          <button type="submit" form="utility-form" class="btn-primary h-12 shrink-0 rounded-2xl px-6 text-[15px]" :data-busy="busy" :disabled="busy" data-utility-save-bar>
            {{ busy ? 'Saving…' : editing ? 'Save' : 'Add utility' }}
          </button>
        </div>
      </div>
    </template>

    <PayAccountsModal v-model="numbersOpen" />
  </div>
</template>

<style scoped>
.uf-back { display: inline-flex; height: 2.75rem; max-width: 70%; align-items: center; gap: 0.4rem; border-radius: 1rem; padding: 0 1rem 0 0.75rem; font-size: 0.875rem; font-weight: 600; color: var(--color-slate-700); background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200), 0 1px 2px rgb(15 23 42 / 0.05); transition: transform 0.12s ease, background-color 0.15s ease; }
.uf-back:hover { background: var(--color-slate-50); }
.uf-back:active { transform: scale(0.96); }

.uf-skel { background: var(--color-slate-100); animation: skel 1.4s ease-in-out infinite; }
html.dark .uf-skel { background: #141414; }
@keyframes skel { 50% { opacity: 0.55; } }

/* Header */
.uf-hero-ico { display: flex; flex-shrink: 0; border-radius: 1.5rem; padding: 0.3rem; background: rgb(255 255 255 / 0.12); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.22); }
.uf-stats { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.5rem; }
.uf-stat { min-width: 0; padding: 0.7rem 0.75rem; }
.uf-stat-value { margin-top: 0.2rem; overflow: hidden; font-size: 1.1rem; font-weight: 700; letter-spacing: -0.01em; text-overflow: ellipsis; white-space: nowrap; }
.uf-stat-sub { margin-top: 0.05rem; font-size: 0.6875rem; font-weight: 500; color: rgb(255 255 255 / 0.65); white-space: nowrap; }
@media (min-width: 640px) {
  .uf-stats { gap: 0.75rem; }
  .uf-stat { padding: 0.875rem 1rem; }
  .uf-stat-value { font-size: 1.35rem; }
}

/* A part of the form */
.uf-card { border-radius: 1.5rem; padding: 1.15rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200), 0 1px 2px rgb(15 23 42 / 0.04), 0 18px 36px -30px rgb(15 23 42 / 0.4); transition: box-shadow 0.2s ease; }
.uf-card[data-bad='true'] { box-shadow: inset 0 0 0 1.5px #fca5a5, 0 18px 36px -30px rgb(185 28 28 / 0.45); }
html.dark .uf-card { box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.11), inset 0 1px 0 rgb(255 255 255 / 0.05); }
html.dark .uf-card[data-bad='true'] { box-shadow: inset 0 0 0 1.5px rgb(248 113 113 / 0.55); }
@media (min-width: 640px) { .uf-card { padding: 1.4rem 1.5rem 1.5rem; } }
.uf-head { display: flex; align-items: flex-start; gap: 0.8rem; margin-bottom: 1rem; }
.uf-num { display: flex; width: 2rem; height: 2rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 9999px; font-size: 0.875rem; font-weight: 700; color: var(--color-slate-500); background: var(--color-slate-100); transition: background 0.25s ease, color 0.25s ease, box-shadow 0.25s ease; }
.uf-num-done { color: #fff; background: linear-gradient(140deg, #2dd4bf, #0f766e); box-shadow: 0 6px 14px -6px rgb(15 118 110 / 0.7); }
.uf-title { font-size: 1.0625rem; font-weight: 700; letter-spacing: -0.01em; line-height: 1.35; color: var(--color-slate-900); }
.uf-sub { margin-top: 0.1rem; font-size: 0.8125rem; color: var(--color-slate-500); }

/* 1. Name */
.ut-chev { position: absolute; top: 50%; right: 0.5rem; display: flex; width: 2.3rem; height: 2.3rem; transform: translateY(-50%); align-items: center; justify-content: center; border-radius: 0.75rem; color: var(--color-slate-400); transition: transform 0.2s ease, color 0.15s ease; }
.ut-chev:hover { color: var(--color-slate-700); }
.ut-chev-open { transform: translateY(-50%) rotate(180deg); color: var(--color-brand-600); }
.ut-drop { position: absolute; top: calc(100% + 0.4rem); right: 0; left: 0; z-index: 20; max-height: 17rem; overflow-y: auto; overscroll-behavior: contain; border-radius: 1rem; padding: 0.3rem; background: var(--color-white); box-shadow: 0 0 0 1px var(--color-slate-200), 0 22px 40px -20px rgb(15 23 42 / 0.5); }
.ut-opt { display: flex; width: 100%; align-items: center; gap: 0.7rem; border-radius: 0.75rem; padding: 0.4rem 0.5rem; transition: background-color 0.12s ease; }
.ut-opt:hover, .ut-opt-hi { background: var(--color-slate-50); }
html.dark .ut-opt:hover, html.dark .ut-opt-hi { background: #161616; }
.ut-opt-hi { box-shadow: inset 0 0 0 1.5px var(--color-brand-200); }
.drop-enter-active, .drop-leave-active { transition: opacity 0.16s ease, transform 0.18s cubic-bezier(0.22, 1, 0.36, 1); }
.drop-enter-from, .drop-leave-to { opacity: 0; transform: translateY(-4px); }
.uf-pop { display: inline-flex; height: 2rem; align-items: center; gap: 0.35rem; border-radius: 9999px; padding: 0 0.75rem; font-size: 0.75rem; font-weight: 600; color: var(--color-slate-700); background: var(--color-slate-100); transition: background-color 0.15s ease, color 0.15s ease, transform 0.12s ease; }
.uf-pop:hover { color: var(--color-brand-700); background: var(--color-brand-50); }
.uf-pop:active { transform: scale(0.96); }

/* 2. Amount */
.ut-money { display: flex; align-items: center; gap: 0.6rem; height: 4rem; border-radius: 1.1rem; padding: 0 1.1rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-300); transition: box-shadow 0.15s ease; }
.ut-money:focus-within { box-shadow: inset 0 0 0 2px var(--color-brand-500), 0 0 0 4px var(--color-brand-100); }
.ut-cur { font-size: 0.8rem; font-weight: 700; letter-spacing: 0.06em; color: var(--color-slate-400); }
.ut-per { flex-shrink: 0; font-size: 0.8rem; font-weight: 500; color: var(--color-slate-400); }
.ut-amount { min-width: 0; flex: 1; border: 0; background: transparent; font-size: 1.75rem; font-weight: 800; letter-spacing: -0.01em; color: var(--color-slate-900); outline: none; box-shadow: none; }
.ut-chip { height: 2rem; border-radius: 9999px; padding: 0 0.8rem; font-size: 0.75rem; font-weight: 600; color: var(--color-slate-600); background: var(--color-slate-100); transition: background-color 0.15s ease, color 0.15s ease; }
.ut-chip:hover { background: var(--color-slate-200); }
.ut-chip-on { color: var(--color-brand-700); background: var(--color-brand-50); box-shadow: inset 0 0 0 1px var(--color-brand-200); }
.ut-tip { display: flex; align-items: flex-start; gap: 0.45rem; border-radius: 0.85rem; padding: 0.55rem 0.75rem; font-size: 0.75rem; line-height: 1.5; color: var(--color-brand-800); background: var(--color-brand-50); }

/* 3. Ways to pay */
.ut-method { position: relative; display: flex; align-items: center; gap: 0.75rem; border-radius: 1rem; padding: 0.75rem 0.85rem; color: var(--color-slate-700); background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); transition: box-shadow 0.15s ease, background-color 0.15s ease, transform 0.12s ease; }
.ut-method:active { transform: scale(0.98); }
.ut-method:hover { box-shadow: inset 0 0 0 1px var(--color-slate-300); }
.ut-method-ico { display: flex; width: 2.25rem; height: 2.25rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 0.75rem; color: var(--color-slate-500); background: var(--color-slate-100); transition: inherit; }
.ut-method-on { color: var(--color-brand-800); background: var(--color-brand-50); box-shadow: inset 0 0 0 2px var(--color-brand-500); }
.ut-method-on:hover { box-shadow: inset 0 0 0 2px var(--color-brand-500); }
.ut-method-on .ut-method-ico { color: #fff; background: linear-gradient(140deg, #14b8a6, #0f766e); }
.ut-tick { display: flex; width: 1.25rem; height: 1.25rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 9999px; color: transparent; box-shadow: inset 0 0 0 1.5px var(--color-slate-300); transition: inherit; }
.ut-method-on .ut-tick { color: #fff; background: var(--color-brand-600); box-shadow: none; }
@media (min-width: 640px) {
  .ut-method { flex-direction: column; gap: 0.45rem; padding: 1rem 0.6rem 0.85rem; }
  .ut-tick { position: absolute; top: 0.5rem; right: 0.5rem; }
}
.ut-warn { display: flex; align-items: center; gap: 0.5rem; border-radius: 0.85rem; padding: 0.5rem 0.5rem 0.5rem 0.75rem; font-size: 0.75rem; color: #92400e; background: #fffbeb; box-shadow: inset 0 0 0 1px #fde68a; }
html.dark .ut-warn { color: #fcd34d; background: #000000; box-shadow: inset 0 0 0 1px #78350f; }
.ut-warn-btn { flex-shrink: 0; height: 1.9rem; border-radius: 9999px; padding: 0 0.75rem; font-size: 0.75rem; font-weight: 700; color: #fff; background: #d97706; }
.ut-warn-btn:hover { background: #b45309; }

/* 4. Who pays */
.uf-choice { position: relative; display: flex; align-items: center; gap: 0.75rem; border-radius: 1rem; padding: 0.8rem 0.9rem; color: var(--color-slate-700); background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); transition: box-shadow 0.15s ease, background-color 0.15s ease, transform 0.12s ease; }
.uf-choice:hover { box-shadow: inset 0 0 0 1px var(--color-slate-300); }
.uf-choice:active { transform: scale(0.98); }
.uf-choice-ico { display: flex; width: 2.25rem; height: 2.25rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 0.75rem; color: var(--color-slate-500); background: var(--color-slate-100); transition: inherit; }
.uf-choice-on, .uf-choice-on:hover { color: var(--color-brand-800); background: var(--color-brand-50); box-shadow: inset 0 0 0 2px var(--color-brand-500); }
.uf-choice-on .uf-choice-ico { color: #fff; background: linear-gradient(140deg, #14b8a6, #0f766e); }
.uf-dot { width: 1.25rem; height: 1.25rem; flex-shrink: 0; border-radius: 9999px; box-shadow: inset 0 0 0 1.5px var(--color-slate-300); transition: box-shadow 0.15s ease; }
.uf-choice-on .uf-dot { box-shadow: inset 0 0 0 5.5px var(--color-brand-600); }

.uf-picker { border-radius: 1.15rem; padding: 0.7rem; background: var(--color-slate-50); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
html.dark .uf-picker { background: #0b0b0b; }
.uf-toolbar { display: flex; align-items: center; gap: 0.5rem; }
.uf-clear { position: absolute; top: 50%; right: 0.45rem; display: flex; width: 1.6rem; height: 1.6rem; transform: translateY(-50%); align-items: center; justify-content: center; border-radius: 9999px; color: var(--color-slate-500); background: var(--color-slate-100); }
.uf-tickall { height: 2.25rem; flex-shrink: 0; border-radius: 9999px; padding: 0 0.9rem; font-size: 0.75rem; font-weight: 700; color: var(--color-brand-700); background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-brand-200); transition: background-color 0.15s ease; }
.uf-tickall:hover { background: var(--color-brand-50); }
.uf-group { overflow: hidden; border-radius: 1rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); transition: box-shadow 0.15s ease; }
.uf-group-on { box-shadow: inset 0 0 0 1.5px var(--color-brand-300); }
.uf-group-label { display: flex; align-items: center; gap: 0.35rem; padding: 0.6rem 0.85rem 0.15rem; font-size: 0.6875rem; font-weight: 700; letter-spacing: 0.08em; text-transform: uppercase; color: var(--color-slate-400); }
.uf-row { display: flex; width: 100%; align-items: center; gap: 0.7rem; padding: 0.65rem 0.85rem; transition: background-color 0.12s ease; }
.uf-row:hover { background: var(--color-slate-50); }
html.dark .uf-row:hover { background: #121212; }
.uf-row-head { padding-top: 0.75rem; padding-bottom: 0.75rem; }
.uf-gtile { width: 2.1rem; height: 2.1rem; border-radius: 0.7rem; }
.uf-expand { display: flex; flex-shrink: 0; align-items: center; gap: 0.25rem; margin: 0.45rem 0.45rem 0.45rem 0; border-radius: 0.75rem; padding: 0 0.6rem; color: var(--color-slate-500); background: var(--color-slate-100); transition: background-color 0.15s ease, color 0.15s ease; }
.uf-expand:hover { color: var(--color-slate-800); }
.uf-expand :deep(svg) { transition: transform 0.2s ease; }
.uf-expand-open { color: var(--color-brand-700); background: var(--color-brand-50); }
.uf-expand-open :deep(svg) { transform: rotate(180deg); }
.uf-rooms { border-top: 1px solid var(--color-slate-100); }
.uf-rooms-flat { border-top: 0; }
.uf-rooms > li + li { border-top: 1px solid var(--color-slate-100); }
html.dark .uf-rooms, html.dark .uf-rooms > li + li { border-color: rgb(255 255 255 / 0.07); }
.uf-rooms:not(.uf-rooms-flat) .uf-row { padding-left: 1.6rem; }
.uf-note { border-top: 1px solid var(--color-slate-100); padding: 0.5rem 0.85rem; font-size: 0.75rem; color: var(--color-brand-700); background: var(--color-brand-50); }
.uf-box { display: flex; width: 1.3rem; height: 1.3rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 0.42rem; color: transparent; box-shadow: inset 0 0 0 1.5px var(--color-slate-300); transition: background-color 0.15s ease, box-shadow 0.15s ease; }
.uf-box-on { color: #fff; background: var(--color-brand-600); box-shadow: none; }
html.dark .uf-box-on { color: #000; }
.uf-ava { display: flex; width: 2rem; height: 2rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 9999px; font-size: 0.6875rem; font-weight: 700; letter-spacing: 0.02em; color: #fff; }
.uf-ava-sm { width: 1.75rem; height: 1.75rem; font-size: 0.625rem; }
.uf-ava-empty { color: var(--color-slate-400); background: var(--color-slate-100); }
.uf-ava-more { color: var(--color-slate-600); background: var(--color-slate-100); }
.uf-stack { display: flex; flex-shrink: 0; }
.uf-stack > .uf-ava { box-shadow: 0 0 0 2px var(--color-white); }
.uf-stack > .uf-ava + .uf-ava { margin-left: -0.5rem; }
.uf-payers { border-radius: 1rem; padding: 0.8rem 0.85rem; background: var(--color-slate-50); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
html.dark .uf-payers { background: #0b0b0b; }
.uf-link { flex-shrink: 0; height: 2rem; border-radius: 9999px; padding: 0 0.8rem; font-size: 0.75rem; font-weight: 700; color: var(--color-brand-700); background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-brand-200); }
.uf-plist { max-height: 16rem; overflow-y: auto; border-top: 1px solid var(--color-slate-200); padding-top: 0.25rem; }
.uf-plist > li + li { border-top: 1px solid var(--color-slate-100); }
html.dark .uf-plist > li + li { border-color: rgb(255 255 255 / 0.07); }

/* 5. On / paused */
.ut-switch { display: flex; width: 100%; align-items: center; gap: 0.75rem; border-radius: 1rem; padding: 0.8rem 0.9rem; transition: background-color 0.2s ease, color 0.2s ease, box-shadow 0.2s ease; }
.ut-switch-on { color: #065f46; background: #ecfdf5; box-shadow: inset 0 0 0 1px #a7f3d0; }
.ut-switch-off { color: var(--color-slate-600); background: var(--color-slate-100); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
html.dark .ut-switch-on { color: #6ee7b7; background: #000000; box-shadow: inset 0 0 0 1px rgb(52 211 153 / 0.4); }
.ut-switch-ico { display: flex; width: 2.1rem; height: 2.1rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 0.7rem; background: rgb(255 255 255 / 0.7); }
html.dark .ut-switch-ico { background: rgb(255 255 255 / 0.08); }
.ut-knob { position: relative; width: 2.6rem; height: 1.5rem; flex-shrink: 0; border-radius: 9999px; background: #cbd5e1; transition: background-color 0.2s ease; }
html.dark .ut-knob { background: #424242; }
.ut-knob span { position: absolute; top: 0.2rem; left: 0.2rem; width: 1.1rem; height: 1.1rem; border-radius: 9999px; background: #fff; box-shadow: 0 1px 3px rgb(0 0 0 / 0.25); transition: transform 0.22s cubic-bezier(0.22, 1, 0.36, 1); }
.ut-switch-on .ut-knob { background: #10b981; }
.ut-switch-on .ut-knob span { transform: translateX(1.1rem); }

/* What tenants see */
.uf-preview { border-radius: 1.5rem; padding: 1rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200), 0 18px 36px -30px rgb(15 23 42 / 0.4); }
html.dark .uf-preview { box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.11); }
.uf-preview-label { display: flex; align-items: center; gap: 0.4rem; padding: 0 0.15rem 0.7rem; font-size: 0.6875rem; font-weight: 700; letter-spacing: 0.1em; text-transform: uppercase; color: var(--color-slate-400); }
.uf-screen { border-radius: 1.25rem; padding: 0.65rem; background: linear-gradient(180deg, var(--color-slate-100), var(--color-slate-50)); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
html.dark .uf-screen { background: linear-gradient(180deg, #141414, #070707); }
.uf-notif { display: flex; gap: 0.6rem; border-radius: 1rem; padding: 0.7rem; background: var(--color-white); box-shadow: 0 8px 20px -14px rgb(15 23 42 / 0.45); animation: notif-in 0.45s cubic-bezier(0.22, 1, 0.36, 1); }
html.dark .uf-notif { box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.1); }
@keyframes notif-in { from { opacity: 0; transform: translateY(-6px) scale(0.98); } }
.uf-notif-ico { display: flex; width: 2rem; height: 2rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 0.65rem; color: #fff; background: linear-gradient(140deg, #2dd4bf, #0f766e); }
.uf-tcard { margin-top: 0.6rem; border-radius: 1.1rem; padding: 0.85rem; background: var(--color-white); box-shadow: 0 8px 20px -16px rgb(15 23 42 / 0.4); transition: opacity 0.2s ease; }
html.dark .uf-tcard { box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.1); }
.uf-tcard-off { opacity: 0.7; }
.uf-tcard-off :deep(.icon-tile) { filter: grayscale(0.85); }
.uf-due { flex-shrink: 0; border-radius: 9999px; padding: 0.15rem 0.55rem; font-size: 0.6875rem; font-weight: 700; color: #92400e; background: #fef3c7; }
html.dark .uf-due { color: #fcd34d; background: #33280f; }
.uf-due-off { color: var(--color-slate-600); background: var(--color-slate-100); }
.uf-way { display: inline-flex; align-items: center; gap: 0.25rem; border-radius: 9999px; padding: 0.2rem 0.55rem; font-size: 0.6875rem; font-weight: 600; color: var(--color-slate-600); background: var(--color-slate-100); }
.uf-bubble { position: relative; margin-top: 0.7rem; border-radius: 0.2rem 0.9rem 0.9rem 0.9rem; padding: 0.5rem 0.7rem; font-size: 0.75rem; line-height: 1.5; color: var(--color-brand-800); background: var(--color-brand-50); overflow-wrap: anywhere; }
.uf-told { display: flex; gap: 0.45rem; padding: 0.8rem 0.15rem 0; font-size: 0.75rem; line-height: 1.5; color: var(--color-slate-500); }
.uf-savebox { border-radius: 1.5rem; padding: 1.1rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200), 0 18px 36px -30px rgb(15 23 42 / 0.4); }
html.dark .uf-savebox { box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.11); }

/* Phone: the bar at the bottom */
.uf-bar { position: fixed; right: 0; bottom: 0; left: 0; z-index: 30; padding: 0.7rem 0 calc(0.7rem + env(safe-area-inset-bottom)); background: rgb(255 255 255 / 0.96); backdrop-filter: blur(14px); -webkit-backdrop-filter: blur(14px); box-shadow: 0 -1px 0 var(--color-slate-200), 0 -14px 30px -22px rgb(15 23 42 / 0.45); }
html.dark .uf-bar { background: rgb(0 0 0 / 0.92); box-shadow: 0 -1px 0 #2e2e2e; }

@media (prefers-reduced-motion: reduce) {
  .ut-knob span, .drop-enter-active, .drop-leave-active, .uf-notif, .uf-skel, .uf-expand :deep(svg) { transition: none; animation: none; }
}
</style>
