<script setup>
import { computed } from 'vue'
import { ImageDown, Loader2, ChevronRight, Clock, Check, X, Ban } from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { useAuthStore } from '@/stores/auth'
import { formatUGX } from '@/utils/format'
import { periodDates, utilityPaidWith, utilityPaymentLink, PAYMENT_STATUS } from '@/utils/utilityMonths'
import UtilityIcon from './UtilityIcon.vue'

// One utility payment in a list. Tap → its own full page (views/UtilityPaymentView.vue).
// A confirmed payment whose receipt this person has not downloaded yet gets the one-time green download button,
// as rent payments do (database/77, 79).
//   mode 'records'      the landlord's / main admin's lists: the utility, then who paid
//        'one-utility'  a utility's own page: who paid
//        'mine'         a tenant's own payments: the utility
// Under it: who paid and how (how only for mobile money and bank), then the days it pays for, in full.
const props = defineProps({
  p: { type: Object, required: true },
  mode: { type: String, default: 'records' },
  landlordName: { type: String, default: '' }, // main admin: whose it is
  saving: { type: [String, Boolean, null], default: null },
})
const emit = defineEmits(['download'])
const rental = useRentalStore()
const auth = useAuthStore()

const tenantName = computed(() => rental.tenantById(props.p.tenantId)?.name ?? 'Former tenant')
const status = computed(() => PAYMENT_STATUS[props.p.status] ?? PAYMENT_STATUS.pending)
// New: confirmed, and this side has not downloaded the receipt (undefined = database not updated: nothing shows)
const fresh = computed(() => props.p.status === 'confirmed' && (auth.isLandlord ? props.p.landlordSavedAt === null : auth.isTenant ? props.p.tenantSavedAt === null : false))
const title = computed(() => (props.mode === 'one-utility' ? tenantName.value : props.p.utilityName))
const line = computed(() => [props.mode === 'records' ? tenantName.value : '', utilityPaidWith(props.p)].filter(Boolean).join(' · '))
const to = computed(() => utilityPaymentLink(props.p.id, auth.isTenant ? 'tenant' : auth.isSuperadmin ? 'superadmin' : 'landlord'))
const ICON = { pending: Clock, confirmed: Check, rejected: X, cancelled: Ban }
</script>

<template>
  <li class="flex items-center" :data-utility-payment="p.id">
    <RouterLink :to="to" class="group flex min-w-0 flex-1 items-center gap-3.5 px-4 py-3.5 text-left transition-colors hover:bg-slate-50 active:bg-slate-100 sm:px-5" :class="fresh && '!pr-2'">
      <span class="relative shrink-0">
        <UtilityIcon :name="p.utilityName" />
        <span class="up-dot" :class="`up-dot-${p.status}`"><component :is="ICON[p.status] ?? Clock" class="size-3" stroke-width="3" /></span>
      </span>
      <span class="min-w-0 flex-1">
        <span class="block truncate font-semibold tabular-nums" :class="p.status === 'rejected' || p.status === 'cancelled' ? 'text-slate-400 line-through decoration-slate-300' : 'text-slate-900'">
          {{ formatUGX(p.amount) }} <span class="font-medium text-slate-500">· {{ title }}</span>
        </span>
        <span v-if="line" class="block truncate text-xs text-slate-500">{{ line }}</span>
        <span class="block truncate text-xs text-slate-500 tabular-nums" data-dates>{{ periodDates(p.periods, true) }}</span>
        <span v-if="landlordName" class="block truncate text-[11px] text-slate-400">{{ landlordName }}</span>
      </span>
      <span class="up-pill shrink-0" :class="`up-${status.tone}`">{{ status.label }}</span>
      <ChevronRight v-if="!fresh" class="hidden size-4 shrink-0 text-slate-300 group-hover:text-slate-500 sm:block" />
    </RouterLink>
    <!-- New payment, confirmed: download its receipt here once (then this button goes) -->
    <button
      v-if="fresh"
      type="button"
      class="rc-once mr-3 sm:mr-4"
      :disabled="Boolean(saving)"
      :data-busy="saving === p.id"
      :aria-label="`Download the receipt for ${formatUGX(p.amount)} · ${p.utilityName}`"
      title="Download receipt"
      data-receipt-once
      @click="emit('download', p)"
    >
      <Loader2 v-if="saving === p.id" class="size-[1.1rem] animate-spin" />
      <ImageDown v-else class="size-[1.1rem]" />
    </button>
  </li>
</template>

<style scoped>
.up-dot { position: absolute; right: -0.2rem; bottom: -0.2rem; display: flex; width: 1.15rem; height: 1.15rem; align-items: center; justify-content: center; border-radius: 9999px; color: #fff; box-shadow: 0 0 0 2px var(--color-white); }
.up-dot-confirmed { background: #10b981; }
.up-dot-pending { background: #f59e0b; }
.up-dot-rejected { background: #ef4444; }
.up-dot-cancelled { background: #94a3b8; }
.up-pill { border-radius: 0.45rem; padding: 0.15rem 0.45rem; font-size: 0.6875rem; font-weight: 600; }
.up-emerald { color: var(--color-emerald-700); background: var(--color-emerald-50); }
.up-amber { color: var(--color-amber-700); background: var(--color-amber-50); }
.up-red { color: var(--color-red-700); background: var(--color-red-50); }
.up-slate { color: var(--color-slate-600); background: var(--color-slate-100); }
/* One-time "download receipt" on a new payment: green, with a soft pulse so it is noticed (as on rent payments) */
.rc-once {
  --color-white: #fff;
  position: relative;
  display: flex;
  width: 2.5rem;
  height: 2.5rem;
  flex-shrink: 0;
  align-items: center;
  justify-content: center;
  border-radius: 0.9rem;
  color: #fff;
  background: linear-gradient(140deg, #34d399, #059669);
  box-shadow: 0 8px 18px -10px rgb(5 150 105 / 0.8);
  animation: rc-pulse 2.2s ease-out infinite;
  transition: transform 0.12s ease;
}
.rc-once:active { transform: scale(0.94); }
.rc-once:disabled { opacity: 0.7; }
@keyframes rc-pulse {
  0% { box-shadow: 0 0 0 0 rgb(16 185 129 / 0.45), 0 8px 18px -10px rgb(5 150 105 / 0.8); }
  70%, 100% { box-shadow: 0 0 0 9px rgb(16 185 129 / 0), 0 8px 18px -10px rgb(5 150 105 / 0.8); }
}
@media (prefers-reduced-motion: reduce) { .rc-once { animation: none; } }
</style>
