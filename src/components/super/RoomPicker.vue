<script setup>
import { computed, nextTick, onMounted, ref } from 'vue'
import { Search, Building2, House, Check } from '@lucide/vue'
import { useRentalStore, naturalCompare } from '@/stores/rental'
import { usePlatformStats } from '@/composables/usePlatformStats'
import { searcher } from '@/lib/search'

// Main admin: type a room's name and pick it (giving a sticker its room, or moving a sticker to another room).
// Rooms that already have a QR sticker are shown but can't be picked. v-model: { id, title, landlord, … } or null.
const chosen = defineModel({ type: Object, default: null })
const props = defineProps({
  except: { type: String, default: null }, // a room left out (the one the sticker is on now)
  autofocus: Boolean,
  inputId: { type: String, default: 'room-name' },
})
const rental = useRentalStore()
const p = usePlatformStats()

const query = ref('')
const input = ref(null)
onMounted(() => props.autofocus && nextTick(() => input.value?.focus()))

const places = computed(() =>
  rental.properties
    .filter((x) => x.id !== props.except)
    .map((x) => ({ id: x.id, title: rental.placeName(x.id), landlord: p.landlordName(x.landlordId), location: x.location, rentalId: x.rentalId, hasCode: Boolean(x.roomCode) }))
    .sort((a, b) => Number(a.hasCode) - Number(b.hasCode) || a.landlord.localeCompare(b.landlord) || naturalCompare(a.title, b.title)),
)
const matches = computed(() => {
  const q = query.value.trim()
  if (!q) return places.value.filter((x) => !x.hasCode).slice(0, 6)
  const hit = searcher(q)
  return places.value.filter((x) => hit(x.title, x.landlord, x.location)).slice(0, 8)
})

function choose(x) {
  if (!x.hasCode) chosen.value = x
}
</script>

<template>
  <div class="text-left">
    <label :for="inputId" class="block text-sm font-medium text-slate-700">Room name</label>
    <div class="relative mt-1.5">
      <Search class="pointer-events-none absolute top-1/2 left-4 size-4.5 -translate-y-1/2 text-slate-400" />
      <input :id="inputId" ref="input" v-model="query" class="input h-13 pl-11 text-base" placeholder="e.g. Room 3, or the house or landlord's name" autocomplete="off" @input="chosen = null" />
    </div>

    <p class="mt-4 mb-2 text-xs font-semibold text-slate-500">{{ query.trim() ? 'Matching rooms' : 'Rooms without a sticker' }}</p>
    <ul v-if="matches.length" class="space-y-2" role="listbox" aria-label="Rooms">
      <li v-for="x in matches" :key="x.id">
        <button
          type="button"
          role="option"
          :aria-selected="chosen?.id === x.id"
          :disabled="x.hasCode"
          class="pick flex w-full items-center gap-3 rounded-2xl px-3.5 py-3 text-left"
          :class="{ on: chosen?.id === x.id }"
          @click="choose(x)"
        >
          <span class="icon-tile size-10 shrink-0 rounded-xl" :class="x.hasCode ? 'tile-slate' : x.rentalId ? 'tile-teal' : 'tile-sky'">
            <Building2 v-if="x.rentalId" class="size-5" /><House v-else class="size-5" />
          </span>
          <span class="min-w-0 flex-1">
            <span class="block truncate font-semibold text-slate-900">{{ x.title }}</span>
            <span class="block truncate text-xs text-slate-500">{{ x.landlord }}<template v-if="x.location"> · {{ x.location }}</template></span>
          </span>
          <span v-if="x.hasCode" class="shrink-0 rounded-full bg-slate-100 px-2.5 py-1 text-[11px] font-semibold text-slate-500">Has a sticker</span>
          <span v-else-if="chosen?.id === x.id" class="tick grid size-6 shrink-0 place-items-center rounded-full"><Check class="size-4" /></span>
        </button>
      </li>
    </ul>
    <p v-else class="rounded-2xl bg-slate-50 px-4 py-6 text-center text-sm text-slate-500">
      {{ query.trim() ? `No room called “${query.trim()}”.` : 'Every room already has a sticker.' }} Rooms appear here once their landlord has added them.
    </p>
  </div>
</template>

<style scoped>
.pick { border: 1.5px solid var(--color-slate-200); transition: border-color 0.15s ease, background-color 0.15s ease; }
.pick:hover:not(:disabled) { border-color: #5eead4; }
.pick.on { border-color: #14b8a6; background: var(--color-brand-50); box-shadow: 0 0 0 3px rgb(20 184 166 / 0.15); }
.pick:disabled { opacity: 0.55; cursor: not-allowed; }
.tick { color: #fff; background: linear-gradient(135deg, #14b8a6, #0f766e); }
.h-13 { height: 3.25rem; }
</style>
