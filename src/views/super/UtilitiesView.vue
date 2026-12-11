<script setup>
import { computed } from 'vue'
import { Search, Zap, Briefcase, Wallet, Clock } from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { useFilter } from '@/composables/useFilter'
import { searcher } from '@/lib/search'
import { now } from '@/lib/now'
import { kampalaMonth } from '@/lib/utilities'
import { formatUGX } from '@/utils/format'
import SuperHero from '@/components/super/SuperHero.vue'
import StatTile from '@/components/super/StatTile.vue'
import ListRow from '@/components/admin/ListRow.vue'
import EmptyState from '@/components/EmptyState.vue'
import UtilityIcon from '@/components/utilities/UtilityIcon.vue'

// Main admin: utilities (database/79). Every landlord, with the utilities they set and what came in this month.
// Tap one → their utilities → one utility in full.
const rental = useRentalStore()
const query = useFilter('q', '')
const show = useFilter('show', 'with', ['with', 'all'])
const month = computed(() => kampalaMonth(now.value))

const rows = computed(() =>
  rental.landlords
    .map((l) => {
      const list = rental.utilitiesByLandlord.get(l.id) ?? []
      const pays = rental.utility_payments.filter((p) => p.landlordId === l.id)
      const confirmed = pays.filter((p) => p.status === 'confirmed')
      return {
        ...l,
        utilities: list,
        on: list.filter((u) => u.active).length,
        monthIn: confirmed.filter((p) => String(p.paidOn).slice(0, 7) === month.value).reduce((s, p) => s + p.amount, 0),
        waiting: pays.filter((p) => p.status === 'pending').length,
      }
    })
    .sort((a, b) => b.utilities.length - a.utilities.length || String(a.name ?? '').localeCompare(String(b.name ?? ''))),
)
const list = computed(() => {
  const hit = searcher(query.value)
  return rows.value.filter((l) => (show.value === 'all' || l.utilities.length) && hit(l.name, l.email, l.phone, l.utilities.map((u) => u.name)))
})
const totals = computed(() => ({
  landlords: rows.value.filter((l) => l.utilities.length).length,
  utilities: rental.utilities.length,
  on: rental.utilities.filter((u) => u.active).length,
  monthIn: rows.value.reduce((s, l) => s + l.monthIn, 0),
  waiting: rows.value.reduce((s, l) => s + l.waiting, 0),
}))
const initials = (n) => String(n ?? '?').split(' ').map((x) => x[0]).slice(0, 2).join('').toUpperCase()
</script>

<template>
  <div>
    <SuperHero eyebrow="Money" title="Utilities" subtitle="Water, electricity, garbage and more that landlords charge their tenants on top of rent.">
      <template #stats>
        <div class="grid grid-cols-2 gap-3 lg:grid-cols-4">
          <StatTile glass label="Landlords" :value="totals.landlords" :hint="`of ${rental.landlords.length} use utilities`" :icon="Briefcase" />
          <StatTile glass label="Utilities" :value="totals.utilities" :hint="`${totals.on} on`" :icon="Zap" tile="tile-sky" />
          <StatTile glass label="This month" :value="formatUGX(totals.monthIn)" hint="Confirmed payments" :icon="Wallet" tile="tile-amber" />
          <StatTile glass label="Waiting" :value="totals.waiting" hint="For landlords to confirm" :icon="Clock" tile="tile-violet" />
        </div>
      </template>
    </SuperHero>

    <p v-if="rental.unavailable.includes('utilities')" class="form-error mb-4">Utilities need a database update: run database/update_existing.sql in Supabase.</p>

    <div class="mb-4 flex flex-col gap-3 sm:flex-row sm:items-center">
      <div class="relative flex-1 sm:max-w-sm">
        <Search class="pointer-events-none absolute top-1/2 left-3.5 size-4 -translate-y-1/2 text-slate-400" />
        <input v-model="query" class="input pl-10" placeholder="Search landlord or utility" />
      </div>
      <div class="grid grid-cols-2 rounded-2xl bg-slate-100 p-1 text-sm sm:w-72">
        <button v-for="f in [['with', 'With utilities'], ['all', 'All landlords']]" :key="f[0]" type="button" class="h-9 rounded-xl font-medium transition" :class="show === f[0] ? 'bg-white text-slate-900 shadow-sm' : 'text-slate-500'" @click="show = f[0]">{{ f[1] }}</button>
      </div>
    </div>

    <div class="sheet">
      <ul v-if="list.length" class="divide-y divide-slate-100">
        <ListRow
          v-for="l in list"
          :key="l.id"
          :to="`/admin2026/utilities/${l.id}`"
          :title="l.name || l.email"
          :value="formatUGX(l.monthIn)"
          :value-sub="l.waiting ? `this month · ${l.waiting} waiting` : 'this month'"
        >
          <template #icon>
            <span class="lav flex size-11 shrink-0 items-center justify-center rounded-2xl text-sm font-bold">{{ initials(l.name) }}</span>
          </template>
          <template #subtitle>
            <template v-if="l.utilities.length">{{ l.utilities.length }} utilit{{ l.utilities.length === 1 ? 'y' : 'ies' }} · {{ l.on }} on · {{ l.utilities.map((u) => u.name).join(', ') }}</template>
            <template v-else>No utilities · {{ l.email }}</template>
          </template>
          <template v-if="l.utilities.length" #below>
            <span class="mt-1.5 flex -space-x-1.5">
              <UtilityIcon v-for="u in l.utilities.slice(0, 6)" :key="u.id" :name="u.name" size="sm" class="lav-ico" />
            </span>
          </template>
        </ListRow>
      </ul>
      <EmptyState
        v-else
        :kind="rental.landlords.length ? 'search' : 'people'"
        :title="rows.some((l) => l.utilities.length) || query ? 'No landlords match' : 'No landlord has utilities yet'"
        :text="rows.some((l) => l.utilities.length) || query ? 'Try another search, or show all landlords.' : 'When landlords add water, electricity or other utilities, they show here.'"
      />
    </div>
  </div>
</template>

<style scoped>
.lav { --color-white: #fff; color: #fff; background: linear-gradient(140deg, #14b8a6, #0f766e 60%, #0a3b38); }
.lav-ico.icon-tile { width: 1.75rem; height: 1.75rem; border-radius: 0.55rem; box-shadow: 0 0 0 2px var(--color-white); }
.lav-ico :deep(svg) { width: 0.85rem; height: 0.85rem; }
</style>
