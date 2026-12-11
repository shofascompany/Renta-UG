<script setup>
import BaseSelect from '@/components/BaseSelect.vue'
import { computed, onBeforeUnmount, reactive, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { Plus, Search, Building2, House, DoorOpen, HousePlus, Minus, ArrowLeft, ListFilter, Check, X, LayoutGrid, UserCheck, AlertCircle } from '@lucide/vue'
import DropMenu from '@/components/admin/DropMenu.vue'
import { useRentalStore, naturalCompare } from '@/stores/rental'
import { useFilter } from '@/composables/useFilter'
import { searcher } from '@/lib/search'
import { useRentAnalytics } from '@/composables/useRentAnalytics'
import { formatUGX } from '@/utils/format'
import BaseModal from '@/components/BaseModal.vue'
import AdminHeader from '@/components/admin/AdminHeader.vue'
import ListRow from '@/components/admin/ListRow.vue'
import PayStatus from '@/components/PayStatus.vue'

// Properties = rentals (a business with several rooms) + standalone houses. Rows open their page.
const rental = useRentalStore()
const router = useRouter()
const a = useRentAnalytics()
const collectedAt = (id) => a.byHouse.value.find((h) => h.id === id)?.value ?? 0

const query = useFilter('q', '')
// The filter drop-down (icon button beside the search). Rentals / houses show whole properties; the last three
// show every room and house on its own.
const FILTERS = [
  { key: 'all', label: 'All properties', sub: 'Rentals and houses', icon: LayoutGrid, ico: 'bg-slate-100 text-slate-600' },
  { key: 'rentals', label: 'Rentals', sub: 'Businesses with rooms', icon: Building2, ico: 'bg-teal-50 text-teal-700' },
  { key: 'houses', label: 'Houses', sub: 'Single houses', icon: House, ico: 'bg-sky-50 text-sky-700' },
  { key: 'vacant', label: 'Vacant', sub: 'Ready for a tenant', icon: DoorOpen, ico: 'bg-amber-50 text-amber-700' },
  { key: 'occupied', label: 'Occupied', sub: 'Rooms and houses with a tenant', icon: UserCheck, ico: 'bg-emerald-50 text-emerald-700' },
  { key: 'owing', label: 'Rent owed', sub: 'The tenant has not paid in full', icon: AlertCircle, ico: 'bg-red-50 text-red-700' },
]
const show = useFilter('show', 'all', FILTERS.map((f) => f.key))
const filterNow = computed(() => FILTERS.find((f) => f.key === show.value) ?? FILTERS[0])

const rentals = computed(() =>
  rental.rentals.map((r) => {
    const rooms = rental.roomsOf(r.id)
    const occupied = rooms.filter((p) => rental.tenantForProperty(p.id)).length
    const rents = rooms.map((p) => p.rent)
    const min = Math.min(...rents)
    const max = Math.max(...rents)
    return {
      ...r,
      rooms,
      occupied,
      rentText: !rooms.length ? 'No rooms' : min === max ? `${formatUGX(min)} each` : `${formatUGX(min)} – ${formatUGX(max)}`,
      collected: rooms.reduce((s, p) => s + collectedAt(p.id), 0),
    }
  }),
)
const houses = computed(() =>
  rental.properties
    .filter((p) => !p.rentalId || !rental.rentalById(p.rentalId))
    .map((p) => ({ ...p, tenant: rental.tenantForProperty(p.id) })),
)
// Every room and house on its own, with its tenant and what they owe (for Vacant / Occupied / Rent owed)
const allUnits = computed(() =>
  rental.properties
    .map((p) => {
      const tenant = rental.tenantForProperty(p.id) ?? null
      const pay = tenant ? rental.payStateFor(tenant.id) : null
      return { ...p, tenant, owed: pay && pay.key !== 'paid' ? pay.owed ?? 0 : 0 }
    })
    .sort((x, y) => naturalCompare(rental.placeName(x.id), rental.placeName(y.id))),
)
const UNIT_TESTS = {
  vacant: (p) => !p.tenant,
  occupied: (p) => Boolean(p.tenant),
  owing: (p) => Boolean(p.tenant) && p.owed > 0,
}

// A rental is also found by its rooms and the people in them
const match = computed(() => searcher(query.value))
const people = (p) => [p.name, rental.tenantForProperty(p.id)?.name, rental.tenantForProperty(p.id)?.phone]
const foundRentals = computed(() => rentals.value.filter((r) => match.value(r.name, r.location, r.type) || r.rooms.some((p) => match.value(r.name, r.location, people(p)))))
const foundHouses = computed(() => houses.value.filter((p) => match.value(p.location, p.type, people(p))))
const foundUnits = computed(() => allUnits.value.filter((p) => match.value(rental.placeName(p.id), p.location, p.type, people(p))))
const shownRentals = computed(() => (['all', 'rentals'].includes(show.value) ? foundRentals.value : []))
const shownHouses = computed(() => (['all', 'houses'].includes(show.value) ? foundHouses.value : []))
const shownUnits = computed(() => (UNIT_TESTS[show.value] ? foundUnits.value.filter(UNIT_TESTS[show.value]) : []))
const nothing = computed(() => !shownRentals.value.length && !shownHouses.value.length && !shownUnits.value.length)
// Beside each filter: how many it shows with the search as it is
const counts = computed(() => ({
  all: foundRentals.value.length + foundHouses.value.length,
  rentals: foundRentals.value.length,
  houses: foundHouses.value.length,
  ...Object.fromEntries(Object.entries(UNIT_TESTS).map(([k, test]) => [k, foundUnits.value.filter(test).length])),
}))
const UNIT_LOOK = {
  vacant: { title: 'Ready for a tenant', tile: 'tile-amber' },
  occupied: { title: 'Occupied', tile: 'tile-sky' },
  owing: { title: 'Rent owed', tile: 'tile-rose' },
}
const owedTotal = computed(() => shownUnits.value.reduce((s, p) => s + p.owed, 0))

const units = computed(() => rental.properties.length)
const occupiedUnits = computed(() => rental.properties.filter((p) => rental.tenantForProperty(p.id)).length)

// ── Add: choose a single house or a rental with rooms ──
const step = ref(null) // null | 'choose' | 'house' | 'rental'
const saving = ref(false)
const error = ref('')

// Nothing is pre-filled: the landlord enters every detail themselves
const blankHouse = () => ({ name: '', location: '', type: '', bedrooms: '', bathrooms: '', rent: null })
const house = reactive(blankHouse())

const blankRental = () => ({ name: '', location: '', type: 'Rooms', count: '', prefix: '', sameRent: true, rent: null, rooms: [] })
const biz = reactive(blankRental())

// Rebuild the room list when the count / prefix / shared rent changes; keeps names already typed
function syncRooms() {
  const n = Math.max(0, Math.min(200, Math.floor(Number(biz.count) || 0))) // no rooms until they say how many
  const next = Array.from({ length: n }, (_, i) => {
    const old = biz.rooms[i]
    const auto = `${biz.prefix.trim() || 'Room'} ${i + 1}`
    return {
      name: old && !old.auto ? old.name : auto,
      auto: old ? old.auto : true,
      rent: biz.sameRent ? biz.rent : (old?.rent ?? biz.rent),
    }
  })
  biz.rooms = next
}
watch(() => [biz.count, biz.prefix, biz.sameRent, biz.rent], syncRooms)

function startAdd() {
  error.value = ''
  Object.assign(house, blankHouse())
  Object.assign(biz, blankRental())
  syncRooms()
  step.value = 'choose'
}
const stepCount = (d) => (biz.count = Math.max(1, Math.min(200, (Number(biz.count) || 0) + d)))

async function saveHouse() {
  saving.value = true
  error.value = ''
  try {
    await rental.addProperty({ ...house, bedrooms: Number(house.bedrooms), bathrooms: Number(house.bathrooms), rent: Number(house.rent) })
    step.value = null
  } catch (e) {
    error.value = e.message
  } finally {
    saving.value = false
  }
}

async function saveRental() {
  if (!biz.rooms.length) return (error.value = 'Enter how many rooms it has.')
  if (biz.rooms.some((r) => !r.name.trim())) return (error.value = 'Give every room a name.')
  if (biz.rooms.some((r) => !(Number(r.rent) >= 0) || r.rent === null || r.rent === '')) return (error.value = 'Enter the rent for every room.')
  saving.value = true
  error.value = ''
  try {
    const r = await rental.addRental({ name: biz.name.trim(), location: biz.location.trim(), type: biz.type, rooms: biz.rooms })
    step.value = null
    router.push(`/landlord/rentals/${r.id}`)
  } catch (e) {
    error.value = e.message
  } finally {
    saving.value = false
  }
}
// Floating button: shows its words for 6 s when the page opens, then folds into the icon
const fabOpen = ref(true)
let fabTimer = setTimeout(() => (fabOpen.value = false), 6000)
onBeforeUnmount(() => clearTimeout(fabTimer))

const title = computed(() => ({ choose: 'Add property', house: 'Add a house', rental: 'Add a rental' })[step.value] ?? '')
</script>

<template>
  <div class="mx-auto max-w-5xl max-lg:pb-20">
    <AdminHeader compact eyebrow="Portfolio" title="My properties" :subtitle="`${rentals.length} rental${rentals.length === 1 ? '' : 's'} · ${houses.length} house${houses.length === 1 ? '' : 's'} · ${occupiedUnits} of ${units} occupied`">
      <button class="btn-primary h-10 max-lg:hidden" data-tour="add-property" @click="startAdd"><Plus class="size-[1.1rem]" stroke-width="2.5" /> Add property</button>
    </AdminHeader>

    <!-- Search · filter (icon with a drop-down) -->
    <div class="flex items-center gap-2">
      <div class="relative min-w-0 flex-1">
        <Search class="pointer-events-none absolute top-1/2 left-3.5 size-4 -translate-y-1/2 text-slate-400" />
        <input v-model="query" class="input h-11 rounded-xl bg-white pl-10" placeholder="Search name, location, room or tenant" />
      </div>
      <DropMenu label="Filter properties" title="Show" width="w-72" trigger-class="tool-btn" :class="show !== 'all' && 'is-on'" data-tour="property-filter">
        <template #trigger>
          <ListFilter class="size-[1.15rem]" />
          <span class="hidden sm:inline">{{ filterNow.label }}</span>
          <span v-if="show !== 'all'" class="tool-dot" />
        </template>
        <template #default="{ close }">
          <button
            v-for="f in FILTERS"
            :key="f.key"
            type="button"
            role="menuitemradio"
            :aria-checked="show === f.key"
            class="menu-item"
            :class="show === f.key && 'menu-item-on'"
            @click="show = f.key; close()"
          >
            <span class="menu-ico" :class="f.ico"><component :is="f.icon" class="size-4" /></span>
            <span class="flex-1 text-left">{{ f.label }}<span class="menu-sub">{{ f.sub }}</span></span>
            <span class="menu-count">{{ counts[f.key] }}</span>
            <span v-if="show === f.key" class="menu-check"><Check class="size-3" stroke-width="3" /></span>
          </button>
        </template>
      </DropMenu>
    </div>

    <!-- Active filter chip -->
    <div v-if="show !== 'all'" class="mt-3 flex">
      <button type="button" class="inline-flex items-center gap-1.5 rounded-full bg-brand-50 py-1.5 pr-2.5 pl-3 text-xs font-semibold text-brand-700" @click="show = 'all'">
        {{ filterNow.label }} · {{ counts[show] }} <X class="size-3.5" />
      </button>
    </div>

    <!-- Rentals -->
    <section v-if="shownRentals.length" class="rise mt-6" style="--d: 60ms">
      <h2 class="section-title">Rentals</h2>
      <div class="sheet">
        <ul class="divide-y divide-slate-100">
          <ListRow
            v-for="r in shownRentals"
            :key="r.id"
            :to="`/landlord/rentals/${r.id}`"
            :title="r.name"
            :subtitle="`${r.rooms.length} room${r.rooms.length === 1 ? '' : 's'} · ${r.occupied} occupied · ${r.rentText}`"
            :value="formatUGX(r.collected)"
            value-sub="collected"
          >
            <template #icon><span class="icon-tile tile-teal"><Building2 class="size-[1.35rem]" /></span></template>
          </ListRow>
        </ul>
      </div>
    </section>

    <!-- Houses -->
    <section v-if="shownHouses.length" class="rise mt-6" style="--d: 100ms">
      <h2 class="section-title">Houses</h2>
      <div class="sheet">
        <ul class="divide-y divide-slate-100">
          <ListRow
            v-for="p in shownHouses"
            :key="p.id"
            :to="`/landlord/properties/${p.id}`"
            :title="p.name"
            :subtitle="`${p.tenant ? p.tenant.name : 'Vacant'} · ${p.location}`"
            :value="`${formatUGX(p.rent)}`"
          >
            <template #value>
              <p class="text-sm font-semibold text-slate-900 tabular-nums">{{ formatUGX(p.rent) }}</p>
              <PayStatus v-if="p.tenant" class="mt-1" :tenant-id="p.tenant.id" />
              <p v-else class="mt-0.5 text-[11px] text-slate-500">a month</p>
            </template>
            <template #icon><span class="icon-tile" :class="p.tenant ? 'tile-sky' : 'tile-slate'"><House class="size-[1.35rem]" /></span></template>
          </ListRow>
        </ul>
      </div>
    </section>

    <!-- Rooms and houses on their own: vacant, occupied or with rent owed -->
    <section v-if="shownUnits.length" class="rise mt-6" style="--d: 60ms">
      <div class="flex items-baseline justify-between gap-3">
        <h2 class="section-title">{{ UNIT_LOOK[show].title }}</h2>
        <p v-if="show === 'owing'" class="mb-2.5 px-1 text-xs font-semibold text-red-600 tabular-nums">{{ formatUGX(owedTotal) }} owed</p>
      </div>
      <div class="sheet">
        <ul class="divide-y divide-slate-100">
          <ListRow
            v-for="p in shownUnits"
            :key="p.id"
            :to="`/landlord/properties/${p.id}`"
            :title="rental.placeName(p.id)"
            :subtitle="p.tenant ? `${p.tenant.name} · ${p.location}` : p.location"
            :value="formatUGX(p.rent)"
          >
            <template #value>
              <template v-if="show === 'owing'">
                <p class="text-sm font-semibold text-red-600 tabular-nums">{{ formatUGX(p.owed) }}</p>
                <p class="mt-0.5 text-[11px] text-slate-500">owed</p>
              </template>
              <template v-else>
                <p class="text-sm font-semibold text-slate-900 tabular-nums">{{ formatUGX(p.rent) }}</p>
                <PayStatus v-if="p.tenant" class="mt-1" :tenant-id="p.tenant.id" />
                <p v-else class="mt-0.5 text-[11px] text-slate-500">a month</p>
              </template>
            </template>
            <template #icon><span class="icon-tile" :class="UNIT_LOOK[show].tile"><component :is="p.rentalId ? DoorOpen : House" class="size-[1.35rem]" /></span></template>
          </ListRow>
        </ul>
      </div>
    </section>

    <div v-if="nothing" class="sheet mt-6 flex flex-col items-center px-6 py-14 text-center">
      <span class="icon-tile tile-teal size-14 rounded-2xl"><HousePlus class="size-7" /></span>
      <p class="mt-4 font-semibold text-slate-900">{{ rental.properties.length ? 'Nothing here' : 'No properties yet' }}</p>
      <p class="mt-1 text-sm text-slate-500">{{ rental.properties.length ? 'Try a different search or filter.' : 'Add a single house, or a rental with several rooms.' }}</p>
      <button v-if="!rental.properties.length" class="btn-primary mt-5 h-11" @click="startAdd"><Plus class="size-4" /> Add property</button>
    </div>

    <!-- Add -->
    <BaseModal :model-value="Boolean(step)" :title="title" width="max-w-lg" @update:model-value="!$event && (step = null)">
      <!-- Choose -->
      <div v-if="step === 'choose'" class="space-y-3">
        <button class="flex w-full items-center gap-4 rounded-2xl border border-slate-200 p-4 text-left transition hover:border-brand-300 hover:bg-brand-50/40" @click="step = 'rental'">
          <span class="icon-tile tile-teal size-12"><Building2 class="size-6" /></span>
          <span class="min-w-0 flex-1">
            <span class="block font-semibold text-slate-900">A rental with several rooms</span>
            <span class="block text-sm text-slate-500">One business, as many rooms as you have. Rename them and set each rent.</span>
          </span>
        </button>
        <button class="flex w-full items-center gap-4 rounded-2xl border border-slate-200 p-4 text-left transition hover:border-brand-300 hover:bg-brand-50/40" @click="step = 'house'">
          <span class="icon-tile tile-sky size-12"><House class="size-6" /></span>
          <span class="min-w-0 flex-1">
            <span class="block font-semibold text-slate-900">A single house</span>
            <span class="block text-sm text-slate-500">One house or apartment for one tenant.</span>
          </span>
        </button>
      </div>

      <!-- Single house -->
      <form v-else-if="step === 'house'" class="space-y-4" @submit.prevent="saveHouse">
        <button type="button" class="inline-flex items-center gap-1 text-sm font-medium text-slate-500" @click="step = 'choose'"><ArrowLeft class="size-4" /> Back</button>
        <div>
          <label class="label" for="pname">Name</label>
          <input id="pname" v-model="house.name" class="input" placeholder="e.g. Kira Apartments 3C" required />
        </div>
        <div>
          <label class="label" for="ploc">Location</label>
          <input id="ploc" v-model="house.location" class="input" placeholder="e.g. Kira, Wakiso" required />
        </div>
        <div class="grid grid-cols-2 gap-4">
          <div>
            <label class="label" for="ptype">Type</label>
            <BaseSelect id="ptype" v-model="house.type" required :options="['House', 'Apartment', 'Studio', 'Villa', 'Cottage', 'Commercial'].map((t) => ({ value: t, label: t }))" />
          </div>
          <div>
            <label class="label" for="prent">Monthly rent (UGX)</label>
            <input id="prent" v-model="house.rent" type="number" min="0" step="1000" class="input" required />
          </div>
          <div>
            <label class="label" for="pbed">Bedrooms</label>
            <input id="pbed" v-model="house.bedrooms" type="number" min="0" inputmode="numeric" class="input" required />
          </div>
          <div>
            <label class="label" for="pbath">Bathrooms</label>
            <input id="pbath" v-model="house.bathrooms" type="number" min="0" inputmode="numeric" class="input" required />
          </div>
        </div>
        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
        <div class="flex justify-end gap-2 pt-2">
          <button type="button" class="btn-secondary" @click="step = null">Cancel</button>
          <button :data-busy="Boolean(saving)" type="submit" class="btn-primary" :disabled="saving">{{ saving ? 'Saving…' : 'Save house' }}</button>
        </div>
      </form>

      <!-- Rental with rooms -->
      <form v-else-if="step === 'rental'" class="space-y-4" @submit.prevent="saveRental">
        <button type="button" class="inline-flex items-center gap-1 text-sm font-medium text-slate-500" @click="step = 'choose'"><ArrowLeft class="size-4" /> Back</button>
        <div>
          <label class="label" for="rname">Business name</label>
          <input id="rname" v-model="biz.name" class="input" placeholder="e.g. Nakato Rentals" required />
        </div>
        <div class="grid grid-cols-2 gap-4">
          <div class="col-span-2 sm:col-span-1">
            <label class="label" for="rloc">Location</label>
            <input id="rloc" v-model="biz.location" class="input" placeholder="e.g. Ntinda, Kampala" required />
          </div>
          <div class="col-span-2 sm:col-span-1">
            <label class="label" for="rtype">What you rent out</label>
            <BaseSelect id="rtype" v-model="biz.type" :options="['Rooms', 'Apartments', 'Houses', 'Hostel rooms', 'Shops', 'Offices'].map((t) => ({ value: t, label: t }))" />
          </div>
        </div>

        <div class="grid grid-cols-2 gap-4">
          <div>
            <label class="label" for="rcount">How many?</label>
            <div class="flex h-11 items-center rounded-xl border border-slate-300 bg-white">
              <button type="button" class="flex h-full w-11 items-center justify-center text-slate-500 hover:text-slate-900" aria-label="Fewer" @click="stepCount(-1)"><Minus class="size-4" /></button>
              <input id="rcount" v-model.number="biz.count" type="number" min="1" max="200" inputmode="numeric" placeholder="0" required class="h-full min-w-0 flex-1 bg-transparent text-center font-semibold text-slate-900 outline-none" />
              <button type="button" class="flex h-full w-11 items-center justify-center text-slate-500 hover:text-slate-900" aria-label="More" @click="stepCount(1)"><Plus class="size-4" /></button>
            </div>
          </div>
          <div>
            <label class="label" for="rprefix">Name them</label>
            <input id="rprefix" v-model="biz.prefix" class="input" placeholder="Room" />
          </div>
        </div>

        <div>
          <p class="label">Rent</p>
          <div class="grid grid-cols-2 rounded-xl bg-slate-100 p-1 text-sm">
            <button type="button" class="h-9 rounded-lg font-medium" :class="biz.sameRent ? 'bg-white text-slate-900 shadow-sm' : 'text-slate-500'" @click="biz.sameRent = true">Same for all</button>
            <button type="button" class="h-9 rounded-lg font-medium" :class="!biz.sameRent ? 'bg-white text-slate-900 shadow-sm' : 'text-slate-500'" @click="biz.sameRent = false">Different per room</button>
          </div>
          <input v-if="biz.sameRent" v-model="biz.rent" type="number" min="0" step="1000" class="input mt-3" placeholder="Monthly rent for each (UGX)" required />
        </div>

        <!-- Room list: rename any, set each rent -->
        <div>
          <p class="label">{{ biz.rooms.length }} {{ biz.type.toLowerCase() }} · tap a name to rename</p>
          <ul class="max-h-64 divide-y divide-slate-100 overflow-y-auto rounded-xl border border-slate-200">
            <li v-for="(r, i) in biz.rooms" :key="i" class="flex items-center gap-2 px-3 py-2">
              <span class="w-6 shrink-0 text-xs text-slate-400 tabular-nums">{{ i + 1 }}</span>
              <input v-model="r.name" data-cap="words" :aria-label="`Name of room ${i + 1}`" class="h-9 min-w-0 flex-1 rounded-lg border border-transparent bg-transparent px-2 text-sm font-medium text-slate-900 hover:border-slate-200 focus:border-brand-400 focus:outline-none" @input="r.auto = false" />
              <input
                v-if="!biz.sameRent"
                v-model="r.rent"
                type="number"
                min="0"
                step="1000"
                class="h-9 w-32 rounded-lg border border-slate-200 px-2 text-right text-sm tabular-nums focus:border-brand-400 focus:outline-none"
                placeholder="Rent"
              />
              <span v-else class="shrink-0 text-xs text-slate-500 tabular-nums">{{ biz.rent ? formatUGX(biz.rent) : '—' }}</span>
            </li>
          </ul>
        </div>

        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
        <div class="flex justify-end gap-2 pt-1">
          <button type="button" class="btn-secondary" @click="step = null">Cancel</button>
          <button :data-busy="Boolean(saving)" type="submit" class="btn-primary" :disabled="saving">{{ saving ? 'Creating…' : `Create ${biz.rooms.length} ${biz.type.toLowerCase()}` }}</button>
        </div>
      </form>
    </BaseModal>
    <!-- Phones: floating "Add property" button, just above the tab bar -->
    <Teleport to="body">
      <button
        v-if="!step"
        type="button"
        :class="fabOpen && 'fab-open'"
        class="fab fixed right-4 z-30 flex h-14 items-center rounded-2xl p-2 text-[15px] font-semibold text-white lg:hidden"
        aria-label="Add property"
        data-tour="add-property"
        @click="startAdd"
      >
        <span class="flex size-10 shrink-0 items-center justify-center rounded-xl bg-white/20 ring-1 ring-white/30 ring-inset"><Plus class="size-5" stroke-width="2.5" /></span>
        <span class="fab-label">Add property</span>
      </button>
    </Teleport>  </div>
</template>

<style scoped>
.fab {
  --color-white: #fff;
  bottom: calc(6.25rem + env(safe-area-inset-bottom));
  background: linear-gradient(135deg, #2dd4bf 0%, #0f766e 50%, #0a3b38 100%);
  box-shadow: 0 14px 30px -10px rgb(15 118 110 / 0.75), inset 0 1px 0 rgb(255 255 255 / 0.25);
  transition: transform 0.15s ease;
  animation: fab-in 0.45s cubic-bezier(0.22, 1, 0.36, 1) 0.2s backwards;
}
/* Icon only; the words slide out on hover / keyboard focus / while pressed */
.fab-label {
  max-width: 0;
  overflow: hidden;
  white-space: nowrap;
  opacity: 0;
  transition: max-width 0.3s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.2s ease, margin 0.3s ease;
}
.fab:hover .fab-label,
.fab:focus-visible .fab-label,
.fab:active .fab-label,
.fab-open .fab-label {
  max-width: 9rem;
  margin: 0 0.6rem 0 0.65rem;
  opacity: 1;
}
@keyframes fab-in {
  from { opacity: 0; transform: translateY(16px) scale(0.9); }
}
@media (prefers-reduced-motion: reduce) {
  .fab { animation: none; }
}
/* Rent owed: a red tile, like the other gradient tiles (main.css) */
.tile-rose { background: linear-gradient(140deg, #fb7185 0%, #be123c 100%); --tile-shadow: rgb(190 18 60 / 0.7); }

/* Toolbar button (filter) */
:deep(.tool-btn) {
  position: relative;
  display: inline-flex;
  height: 2.75rem;
  min-width: 2.75rem;
  align-items: center;
  justify-content: center;
  gap: 0.5rem;
  border-radius: 0.875rem;
  border: 1px solid var(--color-slate-200);
  background: var(--color-white);
  padding: 0 0.85rem;
  font-size: 0.875rem;
  font-weight: 500;
  color: var(--color-slate-700);
  transition: background-color 0.15s ease, border-color 0.15s ease;
}
:deep(.tool-btn:hover) { background: var(--color-slate-50); }
:deep(.tool-btn[aria-expanded='true']) { border-color: var(--color-brand-200); background: var(--color-brand-50); color: var(--color-brand-700); }
.is-on :deep(.tool-btn) { border-color: var(--color-brand-200); color: var(--color-brand-700); }
.tool-dot {
  position: absolute;
  top: 0.45rem;
  right: 0.45rem;
  width: 0.5rem;
  height: 0.5rem;
  border-radius: 9999px;
  background: var(--color-brand-600);
  box-shadow: 0 0 0 2px var(--color-white);
}
@media (min-width: 640px) { .tool-dot { position: static; box-shadow: none; } }
</style>
