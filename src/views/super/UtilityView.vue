<script setup>
import { computed } from 'vue'
import { ArrowLeft } from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import EmptyState from '@/components/EmptyState.vue'
import UtilityDetail from '@/components/utilities/UtilityDetail.vue'

// Main admin: one utility in full (read only): where each tenant stands today, every payment with its receipt, settings
const props = defineProps({ landlordId: { type: String, required: true }, id: { type: String, required: true } })
const rental = useRentalStore()
const utility = computed(() => {
  const u = rental.utilityById(props.id)
  return u && u.landlordId === props.landlordId ? u : null
})
const landlord = computed(() => rental.landlords.find((l) => l.id === props.landlordId) ?? null)
</script>

<template>
  <div class="mx-auto max-w-3xl">
    <RouterLink :to="`/admin2026/utilities/${landlordId}`" class="mb-4 inline-flex items-center gap-1.5 py-1 text-sm font-medium text-slate-500 hover:text-slate-900">
      <ArrowLeft class="size-4" /> {{ landlord?.name ? `${landlord.name}'s utilities` : 'Utilities' }}
    </RouterLink>
    <p v-if="utility && landlord" class="mb-3 text-xs font-semibold tracking-[0.12em] text-slate-400 uppercase">Set by {{ landlord.name || landlord.email }}</p>
    <UtilityDetail v-if="utility" :utility="utility" />
    <div v-else class="sheet">
      <EmptyState kind="missing" :title="rental.loaded ? 'This utility is no longer here' : 'Loading…'" :text="rental.loaded ? 'The landlord may have deleted it.' : ''" :to="`/admin2026/utilities/${landlordId}`" :action="rental.loaded ? 'Back' : ''" />
    </div>
  </div>
</template>
