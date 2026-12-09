<script setup>
import { computed, onMounted, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { Search, ScanLine, Stamp, Layers, Sticker, Lock, DoorOpen, CheckCircle2, UserCheck, ChevronRight, MoreVertical, Download, CircleAlert, QrCode as QrIcon } from '@lucide/vue'
import BaseSelect from '@/components/BaseSelect.vue'
import BaseModal from '@/components/BaseModal.vue'
import SuperHero from '@/components/super/SuperHero.vue'
import StatTile from '@/components/super/StatTile.vue'
import DropMenu from '@/components/admin/DropMenu.vue'
import EmptyState from '@/components/EmptyState.vue'
import RoomScanner from '@/components/RoomScanner.vue'
import MakeStickersModal from '@/components/super/MakeStickersModal.vue'
import { useRentalStore, naturalCompare } from '@/stores/rental'
import { usePlatformStats } from '@/composables/usePlatformStats'
import { useFilter } from '@/composables/useFilter'
import { searcher } from '@/lib/search'
import { formatRoomCode } from '@/lib/roomCode'
import { formatDate } from '@/utils/format'

// Main admin only: QR stickers (database/71). A room only has a code once its sticker was scanned here:
//   ⋮ → Make 200 stickers: the 10-digit code emailed to the owner, then the PDF of 200 blank stickers downloads.
//   Register sticker: scan one (or type the 8 digits printed on it), pick its room, save. It is then locked to it.
// Each registered sticker is one row; tapping it opens its details (and its own download).
const rental = useRentalStore()
const p = usePlatformStats()
const router = useRouter()
const query = useFilter('q', '')
const landlordFilter = useFilter('landlord', '')

const stickers = ref(null) // { batches, stickers } from rental.loadStickers()
const loadError = ref('')
async function loadStickers() {
  loadError.value = ''
  try {
    stickers.value = await rental.loadStickers()
  } catch (e) {
    loadError.value = e.message
  }
}
onMounted(loadStickers)

const PAGE = 30
const limit = ref(PAGE)
watch([query, landlordFilter], () => (limit.value = PAGE))

const STATE = {
  free: { label: 'Free', icon: CheckCircle2, cls: 'st-free' },
  reserved: { label: 'Reserved', icon: UserCheck, cls: 'st-reserved' },
  locked: { label: 'Occupied', icon: Lock, cls: 'st-locked' },
}
const registered = computed(() =>
  rental.properties
    .filter((x) => x.roomCode)
    .map((x) => {
      const sticker = stickers.value?.stickers.get(x.roomCode) ?? null
      const tenant = rental.tenantForProperty(x.id)
      return {
        id: x.id,
        code: x.roomCode,
        title: rental.placeName(x.id),
        location: x.location,
        landlordId: x.landlordId,
        landlord: p.landlordName(x.landlordId),
        sticker,
        at: sticker?.assignedAt ?? x.roomCodeAt,
        tenant,
        state: !tenant ? 'free' : tenant.userId ? 'locked' : 'reserved',
      }
    }),
)
const blank = computed(() => [...(stickers.value?.stickers.values() ?? [])].filter((s) => !s.propertyId && !s.retiredAt).length)
const without = computed(() => rental.properties.length - registered.value.length)
const free = computed(() => registered.value.filter((x) => x.state === 'free').length)

const list = computed(() => {
  const hit = searcher(query.value)
  return registered.value
    .filter((x) => !landlordFilter.value || x.landlordId === landlordFilter.value)
    .filter((x) => hit(x.title, x.location, x.landlord, x.code, formatRoomCode(x.code), x.tenant?.name))
    .sort((a, b) => String(b.at ?? '').localeCompare(String(a.at ?? '')) || naturalCompare(a.title, b.title))
})
const shown = computed(() => list.value.slice(0, limit.value))

const scanOpen = ref(false)
const makeOpen = ref(false)
const batchesOpen = ref(false)
const busy = ref('')
const error = ref('')
const scanned = (code) => router.push(`/admin2026/room-codes/sticker/${code}`)

async function downloadBatch(b) {
  busy.value = `batch:${b.id}`
  error.value = ''
  try {
    const [{ downloadBatch: save }, codes] = await Promise.all([import('@/lib/stickers'), rental.batchCodes(b.id)])
    await save(b.id, codes)
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = ''
  }
}
</script>

<template>
  <div>
    <SuperHero eyebrow="Places" title="QR stickers" subtitle="A room gets its QR code only when its sticker is registered here. New tenants scan it to sign up and join that room." tone="teal">
      <template #corner>
        <DropMenu trigger-class="hero-more" label="More sticker actions" title="Stickers" width="w-72">
          <template #trigger><MoreVertical class="size-5" /></template>
          <template #default="{ close }">
            <button type="button" class="menu-item" @click="close(); makeOpen = true">
              <span class="menu-ico"><Stamp class="size-4" /></span>
              <span class="min-w-0"><span class="block">Make 200 stickers</span><span class="menu-sub">Needs the 10-digit code from the email</span></span>
            </button>
            <button type="button" class="menu-item" @click="close(); batchesOpen = true">
              <span class="menu-ico"><Layers class="size-4" /></span>
              <span class="min-w-0"><span class="block">Sticker batches</span><span class="menu-sub">Print a batch again</span></span>
            </button>
          </template>
        </DropMenu>
      </template>

      <button type="button" class="btn-primary register" @click="scanOpen = true">
        <span class="register-ico"><ScanLine class="size-5" /></span> Register sticker
      </button>

      <template #stats>
        <div class="grid grid-cols-2 gap-3 lg:grid-cols-4">
          <StatTile glass label="Registered" :value="registered.length" hint="Stickers on a room" :icon="QrIcon" />
          <StatTile glass label="Blank, ready" :value="stickers ? blank : '…'" hint="Printed, not registered" :icon="Sticker" tile="tile-sky" />
          <StatTile glass label="Free to scan" :value="free" hint="Registered, no tenant yet" :icon="CheckCircle2" tile="tile-violet" />
          <StatTile glass label="No sticker yet" :value="without" :hint="`of ${rental.properties.length} houses and rooms`" :icon="DoorOpen" tile="tile-amber" />
        </div>
      </template>
    </SuperHero>

    <p v-if="loadError" class="mb-4 flex items-start gap-2 rounded-2xl bg-amber-50 p-3.5 text-sm text-amber-800"><CircleAlert class="mt-0.5 size-4 shrink-0" /> {{ loadError }}</p>

    <div class="mb-3 flex flex-col gap-3 sm:flex-row sm:items-center">
      <div class="relative flex-1 sm:max-w-sm">
        <Search class="pointer-events-none absolute top-1/2 left-3.5 size-4 -translate-y-1/2 text-slate-400" />
        <input v-model="query" class="input pl-10" placeholder="Search room, code, landlord or tenant" />
      </div>
      <BaseSelect v-model="landlordFilter" class="sm:w-56" :options="[{ value: '', label: 'All landlords' }, ...rental.landlords.map((l) => ({ value: l.id, label: l.name || l.email }))]" />
    </div>

    <div class="sheet overflow-hidden">
      <div v-if="shown.length" class="list-head hidden items-center gap-3.5 border-b border-slate-100 px-5 py-2.5 text-[11px] font-semibold tracking-wide text-slate-400 uppercase sm:flex">
        <span class="w-10 shrink-0" /><span class="flex-1">Room</span><span class="w-32 text-right">Code</span><span class="w-28 text-right">Status</span><span class="w-4" />
      </div>
      <ul v-if="shown.length" class="divide-y divide-slate-100">
        <li v-for="x in shown" :key="x.id">
          <RouterLink :to="`/admin2026/room-codes/sticker/${x.code}`" class="row flex items-center gap-3.5 px-4 py-3.5 sm:px-5">
            <span class="mini shrink-0" aria-hidden="true"><QrIcon class="size-5" /></span>
            <span class="min-w-0 flex-1">
              <span class="block truncate font-semibold text-slate-900">{{ x.title }}</span>
              <span class="block truncate text-xs text-slate-500">{{ x.landlord }}<template v-if="x.location"> · {{ x.location }}</template></span>
              <span class="mt-0.5 block font-mono text-[11px] tracking-wider text-slate-400 tabular-nums sm:hidden">{{ formatRoomCode(x.code) }}<template v-if="x.at"> · {{ formatDate(x.at) }}</template></span>
            </span>
            <span class="hidden w-32 shrink-0 text-right sm:block">
              <span class="block font-mono text-sm font-semibold tracking-wider text-slate-800 tabular-nums">{{ formatRoomCode(x.code) }}</span>
              <span v-if="x.at" class="block text-[11px] text-slate-400">{{ formatDate(x.at) }}</span>
            </span>
            <span class="flex w-auto shrink-0 justify-end sm:w-28">
              <span class="state" :class="STATE[x.state].cls"><component :is="STATE[x.state].icon" class="size-3.5" /> <span class="hidden sm:inline">{{ STATE[x.state].label }}</span></span>
            </span>
            <ChevronRight class="size-4 shrink-0 text-slate-300" />
          </RouterLink>
        </li>
      </ul>
      <EmptyState
        v-else-if="registered.length"
        kind="search"
        title="No stickers match"
        text="Try another name, code or landlord."
      />
      <div v-else class="flex flex-col items-center px-6 py-12 text-center">
        <span class="icon-disc disc-solid size-14 rounded-2xl"><ScanLine class="size-7" /></span>
        <p class="mt-4 font-semibold text-slate-900">No stickers registered yet</p>
        <p class="mt-1 max-w-sm text-sm text-slate-500">Make a batch from the ⋮ menu, print it, stick one on a door, then register it by scanning it.</p>
        <button type="button" class="btn-primary mt-5" @click="scanOpen = true"><ScanLine class="size-4.5" /> Register sticker</button>
      </div>
    </div>

    <div v-if="list.length > shown.length" class="mt-5 text-center">
      <button type="button" class="btn-secondary h-11 px-6" @click="limit += PAGE">Show {{ Math.min(PAGE, list.length - shown.length) }} more · {{ list.length - shown.length }} left</button>
    </div>

    <!-- Batches made so far: print one again -->
    <BaseModal v-model="batchesOpen" title="Sticker batches" width="max-w-lg">
      <p v-if="error" class="form-error mb-4" role="alert">{{ error }}</p>
      <ul v-if="stickers?.batches.length" class="space-y-2.5">
        <li v-for="b in stickers.batches" :key="b.id" class="batch flex items-center gap-3 rounded-2xl p-3.5">
          <span class="icon-tile tile-teal size-11 shrink-0 rounded-xl"><Layers class="size-5" /></span>
          <div class="min-w-0 flex-1">
            <p class="font-semibold text-slate-900">Batch {{ b.id }} <span class="font-normal text-slate-500">· {{ formatDate(b.createdAt) }}</span></p>
            <p class="mt-0.5 text-xs text-slate-500">{{ b.used }} of {{ b.size }} registered · {{ b.size - b.used }} blank</p>
            <div class="bar mt-2" aria-hidden="true"><span :style="{ width: `${(b.used / b.size) * 100}%` }" /></div>
          </div>
          <button type="button" class="dl shrink-0" :disabled="Boolean(busy)" :data-busy="busy === `batch:${b.id}`" :aria-label="`Download batch ${b.id}`" @click="downloadBatch(b)"><Download class="size-4.5" /></button>
        </li>
      </ul>
      <div v-else class="py-6 text-center">
        <p class="font-semibold text-slate-900">{{ stickers ? 'No batches yet' : loadError ? 'Batches could not be loaded' : 'Loading…' }}</p>
        <p class="mt-1 text-sm text-slate-500">Make 200 blank stickers to print.</p>
        <button type="button" class="btn-primary mt-4" @click="batchesOpen = false; makeOpen = true"><Stamp class="size-4.5" /> Make 200 stickers</button>
      </div>
    </BaseModal>

    <RoomScanner v-model="scanOpen" title="Register sticker" submit-label="Open this sticker" @code="scanned" />
    <MakeStickersModal v-model="makeOpen" @made="loadStickers" />
  </div>
</template>

<style scoped>
/* The ⋮ button in the hero's corner */
:deep(.hero-more) {
  display: flex;
  width: 2.75rem;
  height: 2.75rem;
  align-items: center;
  justify-content: center;
  border-radius: 0.95rem;
  color: #fff;
  background: rgb(var(--glass) / 0.14);
  box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.2);
  transition: background-color 0.15s ease;
}
:deep(.hero-more:hover),
:deep(.hero-more[aria-expanded='true']) { background: rgb(var(--glass) / 0.26); }

/* Register sticker: the page's main action */
.register { height: 3.25rem !important; padding: 0 1.4rem 0 0.6rem; gap: 0.65rem; font-size: 1rem; }
.register-ico { display: grid; place-items: center; width: 2.2rem; height: 2.2rem; border-radius: 0.75rem; color: #fff; background: linear-gradient(135deg, #14b8a6, #0f766e); }
@media (max-width: 1023px) { .register { width: 100%; justify-content: center; } }

.row { transition: background-color 0.15s ease; }
.row:hover { background: var(--color-slate-50); }
.row:active { background: var(--color-slate-100); }
.mini { display: grid; place-items: center; width: 2.5rem; height: 2.5rem; border-radius: 0.8rem; color: #0f766e; background: var(--color-brand-50); box-shadow: inset 0 0 0 1px rgb(20 184 166 / 0.25); }
.state { display: inline-flex; align-items: center; gap: 0.3rem; border-radius: 999px; padding: 0.25rem 0.6rem; font-size: 0.72rem; font-weight: 600; }
.st-free { background: var(--color-emerald-50); color: var(--color-emerald-700); }
.st-reserved { background: var(--color-sky-50); color: var(--color-sky-800); }
.st-locked { background: var(--color-amber-50); color: var(--color-amber-800); }
.batch { box-shadow: inset 0 0 0 1px var(--color-slate-200); }
.bar { height: 6px; border-radius: 999px; background: var(--color-slate-100); overflow: hidden; }
.bar span { display: block; height: 100%; border-radius: inherit; background: linear-gradient(90deg, #14b8a6, #0f766e); }
.dl { display: grid; place-items: center; width: 2.75rem; height: 2.75rem; border-radius: 0.9rem; color: var(--color-slate-700); background: var(--color-slate-100); transition: background-color 0.15s ease; }
.dl:hover:not(:disabled) { background: var(--color-slate-200); }
.dl:disabled { opacity: 0.6; }
</style>
