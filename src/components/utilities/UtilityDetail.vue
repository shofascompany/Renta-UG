<script setup>
import { computed, ref } from 'vue'
import { Smartphone, Landmark, Banknote, Users, CalendarDays, Clock, Check, CircleAlert, Pause, StickyNote, Wallet, HandCoins, CalendarCheck } from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { useReceiptDownload } from '@/composables/useReceiptDownload'
import { now } from '@/lib/now'
import { utilityState, kampalaMonth, payersText, fullDate, dayAfter, rangesText, durationText, frequencyOf, perText } from '@/lib/utilities'
import { formatUGX } from '@/utils/format'
import EmptyState from '@/components/EmptyState.vue'
import UtilityIcon from './UtilityIcon.vue'
import UtilityPaymentRow from './UtilityPaymentRow.vue'

// Everything about one utility: where each tenant stands today (paid up, waiting, not paid), every payment with its
// receipt (tap one → its own page), and its settings. The landlord's page adds its menu above it and its Record a
// payment button under the first card (slot "actions"); the main admin only reads. Dates are in full, with the year:
// "Paid up to 1 Feb 2027" (like rent: the day after the last day paid), "Owed from 1 October 2026".
const props = defineProps({ utility: { type: Object, required: true } })
const rental = useRentalStore()

const u = computed(() => props.utility)
const month = computed(() => kampalaMonth(now.value))
const METHODS = { mobile_money: ['Mobile money', Smartphone], bank: ['Bank', Landmark], cash: ['Cash', Banknote] }
const whoPays = computed(() => payersText(u.value, { rentalName: (id) => rental.rentalById(id)?.name, placeName: (id) => rental.placeName(id) }))
const payments = computed(() => rental.utilityPaymentsFor(u.value.id))

// Each tenant who pays it, and where they stand today
const RANK = { due: 0, waiting: 1, later: 2, paid: 3, off: 4 }
const rows = computed(() => {
  const at = now.value
  return rental
    .payersOf(u.value)
    .map((t) => {
      const mine = payments.value.filter((p) => p.tenantId === t.id)
      const s = utilityState(u.value, t, mine, at)
      const last = mine.find((p) => p.status === 'confirmed')
      return { t, s, last, owed: s.owedAmount }
    })
    .sort((a, b) => RANK[a.s.now] - RANK[b.s.now] || b.owed - a.owed || a.t.name.localeCompare(b.t.name))
})
const stats = computed(() => {
  const confirmed = payments.value.filter((p) => p.status === 'confirmed')
  return {
    payers: rows.value.length,
    paid: rows.value.filter((r) => r.s.now === 'paid').length,
    waiting: rows.value.filter((r) => r.s.now === 'waiting').length,
    owed: rows.value.reduce((s, r) => s + r.owed, 0),
    monthIn: confirmed.filter((p) => String(p.paidOn).slice(0, 7) === month.value).reduce((s, p) => s + p.amount, 0),
    allIn: confirmed.reduce((s, p) => s + p.amount, 0),
    count: confirmed.length,
  }
})
const initials = (name) => String(name ?? '?').split(' ').map((p) => p[0]).slice(0, 2).join('').toUpperCase()
const startDay = computed(() => String(u.value.startsOn ?? '').slice(0, 10))

const { saving, saveUtility } = useReceiptDownload()
const receiptError = ref('')
async function downloadOnce(p) {
  receiptError.value = ''
  try {
    await saveUtility(p)
  } catch (e) {
    receiptError.value = `Could not save the receipt: ${e.message}`
  }
}
</script>

<template>
  <div class="space-y-6">
    <!-- The utility -->
    <section class="ud-hero rise rounded-3xl p-5 sm:p-7" :class="!u.active && 'ud-off'">
      <div class="flex items-start gap-4">
        <UtilityIcon :name="u.name" size="xl" />
        <div class="min-w-0 flex-1">
          <p class="flex flex-wrap items-center gap-2">
            <span class="ud-state" :class="u.active ? 'ud-state-on' : 'ud-state-off'">
              <component :is="u.active ? Check : Pause" class="size-3" stroke-width="3" /> {{ u.active ? 'On' : 'Paused' }}
            </span>
            <span v-if="startDay" class="text-xs text-slate-500">since {{ fullDate(startDay) }}</span>
          </p>
          <h1 class="mt-1.5 text-2xl font-bold tracking-tight text-slate-900 sm:text-[1.75rem]">{{ u.name }}</h1>
          <p class="mt-0.5 text-lg font-bold text-slate-900 tabular-nums">{{ formatUGX(u.amount) }} <span class="text-sm font-medium text-slate-500">{{ perText(u) }}</span></p>
        </div>
      </div>
      <div class="mt-4 flex flex-wrap gap-1.5">
        <span class="ud-chip"><Users class="size-3.5" /> {{ whoPays }}</span>
        <span v-for="m in u.methods" :key="m" class="ud-chip"><component :is="METHODS[m][1]" class="size-3.5" /> {{ METHODS[m][0] }}</span>
      </div>
      <p v-if="u.note" class="mt-3 flex items-start gap-2 rounded-2xl bg-white/70 px-3 py-2 text-sm text-slate-700"><StickyNote class="mt-0.5 size-4 shrink-0 text-slate-400" /> {{ u.note }}</p>
    </section>

    <!-- Right under the first card: the landlord's page puts its Record a payment button here (the main admin's has none) -->
    <slot name="actions" />

    <!-- The numbers -->
    <div class="rise grid grid-cols-2 gap-2.5 sm:grid-cols-4" style="--d: 40ms">
      <div class="ud-stat">
        <span class="ud-stat-ico bg-emerald-50 text-emerald-700"><CalendarCheck class="size-4" /></span>
        <span class="ud-stat-label">Paid up to date</span>
        <span class="ud-stat-value">{{ stats.paid }}<span class="text-sm font-semibold text-slate-400"> / {{ stats.payers }}</span></span>
      </div>
      <div class="ud-stat">
        <span class="ud-stat-ico bg-sky-50 text-sky-700"><Wallet class="size-4" /></span>
        <span class="ud-stat-label">In this month</span>
        <span class="ud-stat-value truncate">{{ formatUGX(stats.monthIn) }}</span>
      </div>
      <div class="ud-stat">
        <span class="ud-stat-ico bg-amber-50 text-amber-700"><CircleAlert class="size-4" /></span>
        <span class="ud-stat-label">Not paid</span>
        <span class="ud-stat-value truncate" :class="stats.owed && 'ud-warn'">{{ formatUGX(stats.owed) }}</span>
      </div>
      <div class="ud-stat">
        <span class="ud-stat-ico bg-violet-50 text-violet-700"><HandCoins class="size-4" /></span>
        <span class="ud-stat-label">All time</span>
        <span class="ud-stat-value truncate">{{ formatUGX(stats.allIn) }}</span>
      </div>
    </div>

    <!-- Today, tenant by tenant -->
    <section class="rise" style="--d: 80ms">
      <h2 class="section-title">Tenants · today</h2>
      <div class="sheet">
        <ul v-if="rows.length" class="divide-y divide-slate-100">
          <li v-for="r in rows" :key="r.t.id" class="flex items-center gap-3.5 px-4 py-3.5 sm:px-5" :data-payer="r.t.id">
            <span class="relative shrink-0">
              <span class="icon-disc rounded-full text-xs font-bold" :class="r.s.now === 'paid' ? 'disc-emerald' : r.s.now === 'waiting' ? 'disc-amber' : r.s.now === 'due' ? 'disc-red' : 'disc-slate'">{{ initials(r.t.name) }}</span>
              <span class="ud-dot" :class="`ud-dot-${r.s.now}`">
                <Check v-if="r.s.now === 'paid'" class="size-3" stroke-width="3" />
                <Clock v-else-if="r.s.now === 'waiting'" class="size-3" stroke-width="3" />
                <CircleAlert v-else-if="r.s.now === 'due'" class="size-3" stroke-width="3" />
                <CalendarDays v-else class="size-3" stroke-width="3" />
              </span>
            </span>
            <div class="min-w-0 flex-1">
              <p class="truncate font-medium text-slate-900">{{ r.t.name }}</p>
              <p class="truncate text-xs text-slate-500">
                {{ rental.placeName(r.t.propertyId) }}
                <template v-if="r.last"> · last paid {{ fullDate(r.last.paidOn, true) }}</template>
              </p>
            </div>
            <div class="shrink-0 text-right">
              <p v-if="r.s.now === 'paid'" class="ud-pill ud-pill-paid">Paid up to {{ fullDate(dayAfter(r.s.upTo), true) }}</p>
              <p v-else-if="r.s.now === 'waiting'" class="ud-pill ud-pill-wait">Waiting</p>
              <p v-else-if="r.s.now === 'due'" class="ud-pill ud-pill-due">Not paid</p>
              <p v-else-if="r.s.now === 'off'" class="ud-pill">Paused</p>
              <p v-else class="ud-pill">From {{ fullDate(r.s.first, true) }}</p>
              <p v-if="r.s.owedDays" class="mt-0.5 text-xs font-semibold text-amber-700 tabular-nums">{{ formatUGX(r.owed) }} · {{ durationText(r.s.owedDays, u) }}</p>
            </div>
          </li>
        </ul>
        <EmptyState v-else compact kind="people" title="No tenant pays it" :text="u.rentalIds.length || u.propertyIds.length ? 'Nobody rents the places it is set for right now.' : 'It starts when you have tenants.'" />
      </div>
    </section>

    <!-- Every payment -->
    <section class="rise" style="--d: 120ms">
      <h2 class="section-title">Payments · {{ stats.count }} confirmed</h2>
      <p v-if="receiptError" class="form-error mb-2" role="alert">{{ receiptError }}</p>
      <div class="sheet">
        <ul v-if="payments.length" class="divide-y divide-slate-100">
          <UtilityPaymentRow v-for="p in payments" :key="p.id" :p="p" mode="one-utility" :saving="saving" @download="downloadOnce" />
        </ul>
        <EmptyState v-else compact kind="money" title="No payments yet" text="Payments for this utility show here, each with its receipt." />
      </div>
    </section>

    <!-- Details -->
    <section class="rise" style="--d: 160ms">
      <h2 class="section-title">Details</h2>
      <dl class="sheet divide-y divide-slate-100 text-sm">
        <div class="ud-row"><dt>Amount</dt><dd class="tabular-nums">{{ formatUGX(u.amount) }} {{ perText(u) }}, per tenant</dd></div>
        <div class="ud-row"><dt>How often</dt><dd>{{ frequencyOf(u).label }}<span class="block text-xs font-normal text-slate-500">Any amount can be paid: it pays for the days it covers</span></dd></div>
        <div class="ud-row"><dt>Ways to pay</dt><dd>{{ u.methods.map((m) => METHODS[m][0]).join(', ') }}</dd></div>
        <div class="ud-row"><dt>Who pays</dt><dd>{{ whoPays }} · {{ stats.payers }} tenant{{ stats.payers === 1 ? '' : 's' }}</dd></div>
        <div class="ud-row"><dt>Owed from</dt><dd>{{ fullDate(startDay) }}<span class="block text-xs font-normal text-slate-500">or the day a tenant moved in, if later</span></dd></div>
        <div class="ud-row"><dt>Added</dt><dd>{{ fullDate(u.createdAt) }}</dd></div>
        <div v-if="u.updatedAt && u.updatedAt !== u.createdAt" class="ud-row"><dt>Last changed</dt><dd>{{ fullDate(u.updatedAt) }}</dd></div>
        <div v-if="stats.owed" class="ud-row">
          <dt>Not paid</dt>
          <dd class="ud-amber space-y-1">
            <span v-for="r in rows.filter((x) => x.s.owedDays)" :key="r.t.id" class="block">{{ r.t.name.split(' ')[0] }}: {{ rangesText(r.s.owed, true) }}</span>
          </dd>
        </div>
      </dl>
    </section>
  </div>
</template>

<style scoped>
.ud-hero { background: linear-gradient(150deg, var(--color-brand-50), var(--color-white) 65%); box-shadow: inset 0 0 0 1px var(--color-slate-200), 0 18px 40px -32px rgb(15 23 42 / 0.5); }
html.dark .ud-hero { background: #000000; border-top: 3px solid #14b8a6; }
.ud-off { background: var(--color-slate-50); }
.ud-off :deep(.icon-tile) { filter: grayscale(0.85); }
.ud-state { display: inline-flex; align-items: center; gap: 0.25rem; border-radius: 9999px; padding: 0.15rem 0.55rem; font-size: 0.6875rem; font-weight: 700; letter-spacing: 0.02em; }
.ud-state-on { color: var(--color-emerald-700); background: var(--color-emerald-50); box-shadow: inset 0 0 0 1px var(--color-emerald-200); }
.ud-state-off { color: var(--color-slate-600); background: var(--color-slate-100); }
.ud-chip { display: inline-flex; align-items: center; gap: 0.35rem; border-radius: 9999px; padding: 0.3rem 0.7rem; font-size: 0.75rem; font-weight: 600; color: var(--color-slate-700); background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
.ud-stat { display: flex; min-width: 0; flex-direction: column; border-radius: 1.15rem; padding: 0.85rem 0.95rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
.ud-stat-ico { display: flex; width: 2rem; height: 2rem; align-items: center; justify-content: center; border-radius: 0.65rem; margin-bottom: 0.55rem; }
.ud-stat-label { font-size: 0.6875rem; font-weight: 600; letter-spacing: 0.08em; text-transform: uppercase; color: var(--color-slate-500); }
.ud-stat-value { margin-top: 0.15rem; font-size: 1.15rem; font-weight: 800; letter-spacing: -0.01em; color: var(--color-slate-900); font-variant-numeric: tabular-nums; }
.ud-stat-value.ud-warn { color: var(--color-amber-700); }
.ud-dot { position: absolute; right: -0.2rem; bottom: -0.2rem; display: flex; width: 1.1rem; height: 1.1rem; align-items: center; justify-content: center; border-radius: 9999px; color: #fff; background: #94a3b8; box-shadow: 0 0 0 2px var(--color-white); }
.ud-dot-paid { background: #10b981; }
.ud-dot-waiting { background: #f59e0b; }
.ud-dot-due { background: #ef4444; }
.ud-pill { display: inline-block; white-space: nowrap; border-radius: 0.45rem; padding: 0.15rem 0.5rem; font-size: 0.6875rem; font-weight: 600; color: var(--color-slate-600); background: var(--color-slate-100); }
.ud-pill-paid { color: var(--color-emerald-700); background: var(--color-emerald-50); }
.ud-pill-wait { color: var(--color-amber-700); background: var(--color-amber-50); }
.ud-pill-due { color: var(--color-red-700); background: var(--color-red-50); }
.ud-row { display: flex; align-items: flex-start; justify-content: space-between; gap: 1rem; padding: 0.8rem 1rem; }
.ud-row dt { flex-shrink: 0; color: var(--color-slate-500); }
.ud-row dd { min-width: 0; text-align: right; font-weight: 600; color: var(--color-slate-900); }
.ud-row dd.ud-amber { color: var(--color-amber-700); }
@media (min-width: 640px) { .ud-row { padding: 0.8rem 1.25rem; } }
</style>
