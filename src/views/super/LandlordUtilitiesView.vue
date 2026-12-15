<script setup>
import { computed, ref } from 'vue'
import { ArrowLeft, Zap, Wallet, Clock, HandCoins, ChevronRight, Pause, Users, Smartphone, Landmark, Banknote } from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { now } from '@/lib/now'
import { kampalaMonth, payersText, perText } from '@/lib/utilities'
import { formatUGX } from '@/utils/format'
import SuperHero from '@/components/super/SuperHero.vue'
import StatTile from '@/components/super/StatTile.vue'
import EmptyState from '@/components/EmptyState.vue'
import UtilityIcon from '@/components/utilities/UtilityIcon.vue'
import UtilityPaymentRow from '@/components/utilities/UtilityPaymentRow.vue'

// Main admin: one landlord's utilities (read only). Tap one → everything about it; tap a payment → its own page.
const props = defineProps({ landlordId: { type: String, required: true } })
const rental = useRentalStore()
const landlord = computed(() => rental.landlords.find((l) => l.id === props.landlordId) ?? null)
const utilities = computed(() => rental.utilitiesOf(props.landlordId))
const payments = computed(() =>
  rental.utility_payments.filter((p) => p.landlordId === props.landlordId).sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt))),
)
const month = computed(() => kampalaMonth(now.value))
const confirmed = computed(() => payments.value.filter((p) => p.status === 'confirmed'))
const stats = computed(() => ({
  on: utilities.value.filter((u) => u.active).length,
  monthIn: confirmed.value.filter((p) => String(p.paidOn).slice(0, 7) === month.value).reduce((s, p) => s + p.amount, 0),
  allIn: confirmed.value.reduce((s, p) => s + p.amount, 0),
  waiting: payments.value.filter((p) => p.status === 'pending').length,
}))
const METHOD_ICON = { mobile_money: Smartphone, bank: Landmark, cash: Banknote }
const whoPays = (u) => payersText(u, { rentalName: (id) => rental.rentalById(id)?.name, placeName: (id) => rental.placeName(id) })
const payersCount = (u) => rental.payersOf(u).length
const shown = ref(20)
</script>

<template>
  <div>
    <SuperHero eyebrow="Utilities" :title="landlord?.name || landlord?.email || 'Landlord'" :subtitle="landlord ? [landlord.email, landlord.phone].filter(Boolean).join(' · ') : ''">
      <template #back>
        <RouterLink to="/admin2026/utilities" class="mb-3 inline-flex items-center gap-1.5 text-sm font-medium text-white/75 hover:text-white"><ArrowLeft class="size-4" /> All landlords</RouterLink>
      </template>
      <RouterLink v-if="landlord" :to="`/admin2026/landlords/${landlord.id}`" class="btn-secondary">Open landlord</RouterLink>
      <template #stats>
        <div class="grid grid-cols-2 gap-3 lg:grid-cols-4">
          <StatTile glass label="Utilities" :value="utilities.length" :hint="`${stats.on} on`" :icon="Zap" />
          <StatTile glass label="This month" :value="formatUGX(stats.monthIn)" hint="Confirmed" :icon="Wallet" tile="tile-amber" />
          <StatTile glass label="All time" :value="formatUGX(stats.allIn)" :hint="`${confirmed.length} payments`" :icon="HandCoins" tile="tile-sky" />
          <StatTile glass label="Waiting" :value="stats.waiting" hint="For the landlord to confirm" :icon="Clock" tile="tile-violet" />
        </div>
      </template>
    </SuperHero>

    <section class="mb-6">
      <h2 class="section-title">Their utilities</h2>
      <div v-if="utilities.length" class="grid gap-3 sm:grid-cols-2">
        <RouterLink v-for="u in utilities" :key="u.id" :to="`/admin2026/utilities/${landlordId}/${u.id}`" class="au-card group" :class="!u.active && 'au-off'">
          <UtilityIcon :name="u.name" size="lg" />
          <span class="min-w-0 flex-1">
            <span class="flex items-center gap-2">
              <span class="truncate font-bold text-slate-900">{{ u.name }}</span>
              <span v-if="!u.active" class="au-paused"><Pause class="size-3" /> Paused</span>
            </span>
            <span class="block text-sm font-semibold text-slate-700 tabular-nums">{{ formatUGX(u.amount) }} <span class="font-medium text-slate-400">{{ perText(u) }}</span></span>
            <span class="mt-0.5 flex items-center gap-1.5 truncate text-xs text-slate-500">
              <Users class="size-3.5 shrink-0" /> <span class="truncate">{{ whoPays(u) }} · {{ payersCount(u) }} pay</span>
              <component :is="METHOD_ICON[m]" v-for="m in u.methods" :key="m" class="size-3.5 shrink-0 text-slate-400" />
            </span>
          </span>
          <ChevronRight class="size-4 shrink-0 text-slate-300 transition group-hover:translate-x-0.5 group-hover:text-slate-500" />
        </RouterLink>
      </div>
      <div v-else class="sheet">
        <EmptyState kind="money" title="No utilities" :text="landlord ? 'This landlord has not added any utilities.' : 'This landlord was not found.'" />
      </div>
    </section>

    <section v-if="payments.length">
      <h2 class="section-title">Latest payments</h2>
      <div class="sheet">
        <ul class="divide-y divide-slate-100">
          <UtilityPaymentRow v-for="p in payments.slice(0, shown)" :key="p.id" :p="p" mode="records" />
        </ul>
        <button v-if="payments.length > shown" type="button" class="w-full border-t border-slate-100 py-3 text-sm font-semibold text-brand-700" @click="shown += 40">Show more ({{ payments.length - shown }})</button>
      </div>
    </section>
  </div>
</template>

<style scoped>
.au-card { display: flex; align-items: center; gap: 0.9rem; border-radius: 1.25rem; padding: 0.95rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); transition: box-shadow 0.15s ease, transform 0.15s ease; }
.au-card:hover { box-shadow: inset 0 0 0 1px var(--color-slate-300), 0 14px 28px -20px rgb(15 23 42 / 0.4); }
.au-card:active { transform: scale(0.99); }
.au-off { opacity: 0.75; }
.au-off :deep(.icon-tile) { filter: grayscale(0.85); }
.au-paused { display: inline-flex; flex-shrink: 0; align-items: center; gap: 0.2rem; border-radius: 9999px; padding: 0.1rem 0.5rem; font-size: 0.6875rem; font-weight: 600; color: var(--color-slate-600); background: var(--color-slate-100); }
</style>
