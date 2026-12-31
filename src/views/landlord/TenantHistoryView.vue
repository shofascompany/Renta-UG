<script setup>
import { computed } from 'vue'
import { useRouter } from 'vue-router'
import { ArrowLeft, ChevronRight, Banknote, Landmark, Smartphone } from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { useTenantHistory } from '@/composables/useTenantHistory'
import { formatUGX, formatPeriod } from '@/utils/format'
import EmptyState from '@/components/EmptyState.vue'

// One tenant's Recent months (kind "months") or Payments (kind "payments"), every one, newest first: two separate pages,
// each opened by its own button on their page and showing only its own list. Each row opens its page (PaymentDetailView): the dates,
// the receipt to download or send on WhatsApp, Edit (a tenant without a smartphone) and Reverse are there.
// Bottom tabs are hidden here (route meta focus); a back button returns to the tenant's page.
const props = defineProps({
  id: { type: String, required: true },
  kind: { type: String, default: 'months' },
})
const rental = useRentalStore()
const router = useRouter()
const back = () => (window.history.state?.back ? router.back() : router.push(`/landlord/tenants/${props.id}`))

const t = computed(() => rental.tenantById(props.id) ?? null)
const isMonths = computed(() => props.kind !== 'payments')
const { rentMonths, payments } = useTenantHistory(() => props.id)

const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`
const summary = computed(() => {
  if (isMonths.value) {
    const unpaid = rentMonths.value.filter((m) => m.p.status !== 'paid').length
    return rentMonths.value.length ? `${plural(rentMonths.value.length, 'month')} · ${unpaid ? `${unpaid} not fully paid` : 'all paid'}` : ''
  }
  return payments.value.length ? `${plural(payments.value.length, 'payment')} · ${formatUGX(payments.value.reduce((s, g) => s + g.total, 0))} in all` : ''
})

const when = (d) => (d ? new Date(d).toLocaleString('en-GB', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit', timeZone: 'Africa/Kampala' }) : '—')
const monthTone = (p) => (p.status === 'paid' ? 'disc-emerald' : p.status === 'overdue' ? 'disc-red' : 'disc-amber')
const pillTone = (p) => (p.status === 'paid' ? 'bg-emerald-50 text-emerald-700' : p.status === 'overdue' ? 'bg-red-50 text-red-700' : 'bg-amber-50 text-amber-700')
</script>

<template>
  <div class="mx-auto max-w-lg">
    <!-- Back -->
    <div class="sticky top-0 z-20 -mx-4 mb-4 flex items-center gap-2 bg-[var(--color-slate-50)]/95 px-4 py-2 sm:static sm:mx-0 sm:bg-transparent sm:px-0">
      <button type="button" class="flex h-11 items-center gap-1.5 rounded-2xl bg-white pr-4 pl-3 text-sm font-semibold text-slate-700 shadow-sm ring-1 ring-slate-200 active:scale-95" @click="back">
        <ArrowLeft class="size-[1.1rem]" /> Back
      </button>
    </div>

    <div v-if="!t" class="sheet"><EmptyState kind="missing" title="Tenant not found" text="It may have been removed, or the link is old." to="/landlord/tenants" action="All tenants" /></div>

    <div v-else class="space-y-4 pb-6">
      <header class="px-1">
        <h1 class="text-2xl font-bold tracking-tight text-slate-900">{{ isMonths ? 'Recent months' : 'Payments' }}</h1>
        <p class="mt-0.5 truncate text-sm text-slate-500">{{ t.name || 'Tenant' }} · {{ rental.placeName(t.propertyId ?? t.lastPropertyId) }}</p>
      </header>

      <p v-if="summary" class="px-1 text-xs font-medium text-slate-500" data-history-summary>{{ summary }}</p>

      <!-- Recent months: the month, the rental time it gave, what is paid. Tap → that month's page. -->
      <template v-if="isMonths">
        <ul v-if="rentMonths.length" class="sheet divide-y divide-slate-100" data-months-page>
          <li v-for="m in rentMonths" :key="m.p.id">
            <RouterLink :to="m.link" class="th-row group" :aria-label="`${formatPeriod(m.p.period)}: open the month`" data-month-row>
              <span class="th-month" :class="monthTone(m.p)">
                <span class="text-[0.7rem] leading-none font-bold uppercase">{{ m.mon }}</span>
                <span class="mt-1 text-[0.62rem] leading-none font-medium opacity-75">{{ m.year }}</span>
              </span>
              <span class="min-w-0 flex-1">
                <span class="block truncate font-semibold text-slate-900">{{ formatPeriod(m.p.period) }}</span>
                <span class="block truncate text-xs text-slate-500 tabular-nums">
                  <template v-if="m.time">{{ m.time.range }} · {{ m.time.length }}</template>
                  <template v-else-if="m.p.amountPaid">{{ formatUGX(m.p.amountPaid) }} paid of {{ formatUGX(m.p.amount) }}</template>
                  <template v-else>Not paid yet</template>
                </span>
              </span>
              <span class="shrink-0 text-right">
                <span class="block text-sm font-semibold text-slate-900 tabular-nums">{{ formatUGX(m.p.status === 'paid' ? m.p.amount : m.p.balance) }}</span>
                <span class="mt-1 inline-block rounded-md px-1.5 py-0.5 text-[11px] font-semibold" :class="pillTone(m.p)">
                  {{ m.p.status === 'paid' ? 'Paid' : m.p.amountPaid > 0 ? 'Part paid' : 'Not paid' }}
                </span>
              </span>
              <ChevronRight class="size-4 shrink-0 text-slate-300 transition-colors group-hover:text-slate-500" />
            </RouterLink>
          </li>
        </ul>
        <div v-else class="sheet"><EmptyState kind="time" title="No rent months yet" text="They appear with the first payment." /></div>
      </template>

      <!-- Payments: one row each, whole (money that paid two months is one payment). Tap → its page. -->
      <template v-else>
        <ul v-if="payments.length" class="sheet divide-y divide-slate-100" data-payments-page>
          <li v-for="g in payments" :key="g.key">
            <RouterLink :to="g.link" class="th-row group" :aria-label="`Payment of ${formatUGX(g.total)}: open it`" data-payment-row>
              <span class="icon-disc" :class="g.kind === 'cash' ? 'disc-amber' : g.kind === 'bank' ? 'disc-sky' : 'disc-emerald'">
                <Banknote v-if="g.kind === 'cash'" class="size-5" />
                <Landmark v-else-if="g.kind === 'bank'" class="size-5" />
                <Smartphone v-else class="size-5" />
              </span>
              <span class="min-w-0 flex-1">
                <span class="block truncate font-semibold text-slate-900 tabular-nums">{{ formatUGX(g.total) }}</span>
                <span class="block truncate text-xs text-slate-500">{{ when(g.at) }}<template v-if="g.method"> · {{ g.method }}</template></span>
              </span>
              <span v-if="g.time" class="shrink-0 rounded-md bg-brand-50 px-1.5 py-0.5 text-[11px] font-semibold text-brand-700">{{ g.time.length }}</span>
              <ChevronRight class="size-4 shrink-0 text-slate-300 transition-colors group-hover:text-slate-500" />
            </RouterLink>
          </li>
        </ul>
        <div v-else class="sheet"><EmptyState kind="money" title="No payments yet" text="Payments they make, or you record for them, appear here." /></div>
      </template>
    </div>
  </div>
</template>

<style scoped>
/* A rent month or a payment: one row that opens its own page */
.th-row { display: flex; align-items: center; gap: 0.875rem; padding: 0.875rem 1rem; transition: background-color 0.15s; }
.th-row:hover { background: var(--color-slate-50); }
.th-row:active { background: var(--color-slate-100); }
/* The month as a small calendar leaf: its colour says paid / part paid / not paid (disc-* colours, dark mode too) */
.th-month { display: flex; width: 2.75rem; height: 2.75rem; flex-shrink: 0; flex-direction: column; align-items: center; justify-content: center; border-radius: 0.875rem; }
</style>
