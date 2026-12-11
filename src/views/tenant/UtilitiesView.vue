<script setup>
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ChevronRight, Check, Clock, CircleAlert, Pause, CalendarDays, Receipt, Sparkles } from '@lucide/vue'
import { useTenant } from '@/composables/useTenant'
import { useFilter } from '@/composables/useFilter'
import { useReceiptDownload } from '@/composables/useReceiptDownload'
import { now } from '@/lib/now'
import { utilityState, monthCount, monthLong, monthEndText, monthStartText, kampalaMonth } from '@/lib/utilities'
import { formatUGX } from '@/utils/format'
import EmptyState from '@/components/EmptyState.vue'
import TopTabs from '@/components/utilities/TopTabs.vue'
import UtilityIcon from '@/components/utilities/UtilityIcon.vue'
import UtilityPaymentRow from '@/components/utilities/UtilityPaymentRow.vue'

// Tenant: the utilities their landlord charges (water, electricity, garbage…), and every utility payment they made.
// Two pages at the top, words only: Utilities (tap one → its full page, with Pay) and Payments (with receipts).
const route = useRoute()
const router = useRouter()
const { rental, tenant } = useTenant()

const KEYS = ['list', 'payments']
const tab = useFilter('tab', 'list', KEYS)
const tabs = [
  { key: 'list', label: 'Utilities' },
  { key: 'payments', label: 'Payments' },
]
// The pages slide towards the tab that was chosen
const slide = ref('to-left')
watch(tab, (v, old) => {
  slide.value = KEYS.indexOf(v) > KEYS.indexOf(old) ? 'to-left' : 'to-right'
  if ((route.query.tab ?? 'list') !== v) router.replace({ query: { ...route.query, tab: v === 'list' ? undefined : v } })
})

const month = computed(() => kampalaMonth(now.value))
const landlordName = computed(() => rental.owner?.full_name || 'your landlord')
const myPayments = computed(() => (tenant.value ? rental.utilityPaymentsByTenant.get(tenant.value.id) ?? [] : []))

// Each utility, and where this tenant stands with it
const items = computed(() => {
  const t = tenant.value
  if (!t) return []
  const at = now.value
  return rental.utilitiesOf().map((u) => {
    const s = utilityState(u, t, myPayments.value.filter((p) => p.utilityId === u.id), at)
    return { u, s, owed: s.owed.length * u.amount }
  })
})
const owedTotal = computed(() => items.value.reduce((s, i) => s + i.owed, 0))
const owedCount = computed(() => items.value.filter((i) => i.owed).length)
const waitingCount = computed(() => myPayments.value.filter((p) => p.status === 'pending').length)
const TONE = { paid: 'st-paid', waiting: 'st-wait', due: 'st-due', later: 'st-later', off: 'st-off' }
const ICON = { paid: Check, waiting: Clock, due: CircleAlert, later: CalendarDays, off: Pause }
// Dates in full: "Paid up to 31 Dec 2026" (the last day of the last month paid), "From 1 Jan 2027"
function statusText(i) {
  const s = i.s
  if (s.thisMonth === 'paid') return `Paid up to ${monthEndText([...s.paid].sort().at(-1), true)}`
  if (s.thisMonth === 'waiting') return 'Waiting for your landlord'
  if (s.thisMonth === 'off') return 'Paused by your landlord'
  if (s.thisMonth === 'later') return `From ${monthStartText(s.first, true)}`
  return s.owed.length > 1 ? `${monthCount(s.owed.length)} not paid` : 'Not paid yet'
}

// ── Payments ──
const payments = computed(() => myPayments.value.slice().sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt))))
const paidTotal = computed(() => payments.value.filter((p) => p.status === 'confirmed').reduce((s, p) => s + p.amount, 0))
const fresh = computed(() => payments.value.filter((p) => p.status === 'confirmed' && p.tenantSavedAt === null).length)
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
  <div class="mx-auto max-w-2xl pb-6">
    <header class="rise mb-1">
      <h1 class="text-2xl font-bold tracking-tight text-slate-900">Utilities</h1>
      <p class="mt-0.5 text-sm text-slate-500">Paid to {{ landlordName }} every month, on top of rent.</p>
    </header>

    <!-- Top navigation: words only, a line slides to the page chosen -->
    <TopTabs v-model="tab" :tabs="tabs" variant="text" label="Utilities pages" class="rise mb-5" style="--d: 30ms" />

    <div class="slide-stage">
      <Transition :name="slide" mode="out-in">
        <!-- ════════ The utilities ════════ -->
        <div v-if="tab === 'list'" key="list" class="space-y-4">
          <template v-if="items.length">
            <!-- What is due now -->
            <div class="due-card rounded-3xl p-5" :class="owedTotal ? 'due-some' : 'due-none'">
              <p class="text-xs font-semibold tracking-[0.14em] uppercase opacity-80">{{ owedTotal ? 'Not paid yet' : monthLong(month) }}</p>
              <p class="mt-1 text-[1.9rem] leading-tight font-extrabold tracking-tight tabular-nums">{{ owedTotal ? formatUGX(owedTotal) : 'All paid' }}</p>
              <p class="mt-0.5 text-sm opacity-85">
                <template v-if="owedTotal">{{ owedCount }} utilit{{ owedCount === 1 ? 'y' : 'ies' }} to pay<template v-if="waitingCount"> · {{ waitingCount }} payment{{ waitingCount === 1 ? '' : 's' }} waiting</template></template>
                <template v-else-if="waitingCount">{{ waitingCount }} payment{{ waitingCount === 1 ? '' : 's' }} waiting for {{ landlordName }}</template>
                <template v-else>Nothing to pay for your utilities right now.</template>
              </p>
            </div>

            <ul class="space-y-2.5">
              <li v-for="(i, n) in items" :key="i.u.id" class="rise" :style="{ '--d': `${60 + n * 35}ms` }">
                <RouterLink :to="`/tenant/utilities/${i.u.id}`" class="ut-row" :class="!i.u.active && 'ut-row-off'" :data-utility="i.u.id">
                  <UtilityIcon :name="i.u.name" size="lg" />
                  <span class="min-w-0 flex-1">
                    <span class="block truncate text-[15px] font-bold text-slate-900">{{ i.u.name }}</span>
                    <span class="block text-sm text-slate-600 tabular-nums">{{ formatUGX(i.u.amount) }} <span class="text-slate-400">a month</span></span>
                    <span class="st mt-1.5" :class="TONE[i.s.thisMonth]"><component :is="ICON[i.s.thisMonth]" class="size-3" stroke-width="3" /> {{ statusText(i) }}</span>
                  </span>
                  <span class="flex shrink-0 flex-col items-end gap-1">
                    <span v-if="i.owed" class="text-sm font-bold text-red-600 tabular-nums">{{ formatUGX(i.owed) }}</span>
                    <ChevronRight class="size-5 text-slate-300" />
                  </span>
                </RouterLink>
              </li>
            </ul>
          </template>
          <div v-else class="sheet">
            <EmptyState :icon="Sparkles" title="No utilities to pay" :text="`${landlordName.charAt(0).toUpperCase()}${landlordName.slice(1)} has not added any utilities for your house. When they do, they show here and you pay them like rent.`" />
          </div>
        </div>

        <!-- ════════ Payments ════════ -->
        <div v-else key="payments" class="space-y-3">
          <template v-if="payments.length">
            <div class="flex items-baseline justify-between gap-3 px-1">
              <p class="text-sm text-slate-500"><strong class="text-slate-900 tabular-nums">{{ formatUGX(paidTotal) }}</strong> paid for utilities</p>
              <p v-if="fresh" class="text-xs font-semibold text-emerald-700">{{ fresh }} new receipt{{ fresh === 1 ? '' : 's' }}</p>
            </div>
            <p v-if="receiptError" class="form-error" role="alert">{{ receiptError }}</p>
            <div class="sheet">
              <ul class="divide-y divide-slate-100">
                <UtilityPaymentRow v-for="p in payments" :key="p.id" :p="p" mode="mine" :saving="saving" @download="downloadOnce" />
              </ul>
            </div>
            <p class="px-2 text-center text-xs text-slate-400">Tap a payment for its details and receipt.</p>
          </template>
          <div v-else class="sheet">
            <EmptyState :icon="Receipt" title="No utility payments yet" text="When you pay a utility, it shows here. Once your landlord confirms it, its receipt is here too." />
          </div>
        </div>
      </Transition>
    </div>
  </div>
</template>

<style scoped>
/* Pages slide sideways towards the tab chosen */
.slide-stage { overflow-x: clip; }
.to-left-enter-active, .to-left-leave-active, .to-right-enter-active, .to-right-leave-active { transition: opacity 0.2s ease, transform 0.26s cubic-bezier(0.22, 1, 0.36, 1); }
.to-left-enter-from { opacity: 0; transform: translateX(24px); }
.to-left-leave-to { opacity: 0; transform: translateX(-24px); }
.to-right-enter-from { opacity: 0; transform: translateX(-24px); }
.to-right-leave-to { opacity: 0; transform: translateX(24px); }

.due-card { --color-white: #fff; color: #fff; box-shadow: 0 18px 36px -24px rgb(0 0 0 / 0.55); }
.due-some { background: linear-gradient(135deg, #f97316, #dc2626 60%, #7f1d1d); }
.due-none { background: linear-gradient(135deg, #14b8a6, #0f766e 55%, #0a3b38); }
html.dark .due-card { background: #000000; box-shadow: inset 0 0 0 1px #2a2a2a; }
html.dark .due-some { border-top: 3px solid #ef4444; }
html.dark .due-none { border-top: 3px solid #14b8a6; }

.ut-row { display: flex; align-items: center; gap: 0.9rem; border-radius: 1.35rem; padding: 0.9rem 0.9rem 0.9rem 0.95rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200), 0 1px 2px rgb(15 23 42 / 0.04); transition: transform 0.15s ease, box-shadow 0.15s ease; }
.ut-row:hover { box-shadow: inset 0 0 0 1px var(--color-slate-300), 0 14px 28px -20px rgb(15 23 42 / 0.4); }
.ut-row:active { transform: scale(0.985); }
.ut-row-off { opacity: 0.7; }
.ut-row-off :deep(.icon-tile) { filter: grayscale(0.85); }
.st { display: inline-flex; max-width: 100%; align-items: center; gap: 0.3rem; border-radius: 9999px; padding: 0.15rem 0.55rem; font-size: 0.6875rem; font-weight: 600; white-space: nowrap; }
.st-paid { color: var(--color-emerald-700); background: var(--color-emerald-50); }
.st-wait { color: var(--color-amber-700); background: var(--color-amber-50); }
.st-due { color: var(--color-red-700); background: var(--color-red-50); }
.st-later, .st-off { color: var(--color-slate-600); background: var(--color-slate-100); }
@media (prefers-reduced-motion: reduce) {
  .to-left-enter-active, .to-left-leave-active, .to-right-enter-active, .to-right-leave-active { transition: none; }
}
</style>
