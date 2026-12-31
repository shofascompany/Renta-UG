<script setup>
import { computed, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ArrowLeft, Check, Clock, CircleAlert, Pause, CalendarDays, Smartphone, Landmark, Banknote, StickyNote, Wallet, CalendarCheck, Info } from '@lucide/vue'
import { useTenant } from '@/composables/useTenant'
import { useReceiptDownload } from '@/composables/useReceiptDownload'
import { now } from '@/lib/now'
import { utilityState, mostToPay, rangesText, fullDate, dayAfter, durationText, frequencyOf, perText } from '@/lib/utilities'
import { formatUGX } from '@/utils/format'
import EmptyState from '@/components/EmptyState.vue'
import UtilityIcon from '@/components/utilities/UtilityIcon.vue'
import UtilityPaymentRow from '@/components/utilities/UtilityPaymentRow.vue'

// Tenant: one utility on its own full page. What it is (the amount, and how often), where they stand (today, the days
// not paid, paid up to), how it can be paid, the landlord's note, and Pay utility. Their payments of it are listed
// with their receipts (tap one → its own page). Dates are in full: "Paid up to 1 February 2027" (like rent: the day
// after the last day paid).
const props = defineProps({ id: { type: String, required: true } })
const router = useRouter()
const { rental, tenant } = useTenant()

const u = computed(() => rental.utilityById(props.id) ?? null)
const mine = computed(() => (u.value && tenant.value ? rental.utilityPaymentsFor(u.value.id, tenant.value.id) : []))
const s = computed(() => (u.value && tenant.value ? utilityState(u.value, tenant.value, mine.value, now.value) : null))
const owed = computed(() => s.value?.owedAmount ?? 0)
const landlordName = computed(() => rental.owner?.full_name || 'Your landlord')
const METHODS = { mobile_money: ['Mobile money', 'MTN or Airtel', Smartphone], bank: ['Bank', 'Transfer or deposit', Landmark], cash: ['Cash', 'Hand it to your landlord', Banknote] }

// Can it be paid now? (paused, already a year ahead, or 3 payments waiting: not now)
const waiting = computed(() => (tenant.value ? (rental.utilityPaymentsByTenant.get(tenant.value.id) ?? []).filter((p) => p.status === 'pending').length : 0))
const most = computed(() => (u.value && tenant.value ? mostToPay(u.value, tenant.value, mine.value, now.value) : null))
const blocked = computed(() => {
  if (!u.value) return ''
  if (!u.value.active) return `${landlordName.value} has paused ${u.value.name}. There is nothing to pay.`
  if (waiting.value >= 3) return 'You have 3 utility payments waiting for your landlord. Pay again once they are checked.'
  if (most.value && !most.value.days) return 'You have paid it a year ahead. That is the most for now.'
  return ''
})
const HERO = { paid: 'h-paid', waiting: 'h-wait', due: 'h-due', later: 'h-later', off: 'h-off' }
const ICON = { paid: Check, waiting: Clock, due: CircleAlert, later: CalendarDays, off: Pause }
const NOW_TEXT = { paid: 'Paid', waiting: 'Waiting for your landlord', due: 'Not paid', off: 'Paused', later: 'Not yet' }
const headline = computed(() => {
  const x = s.value
  if (!x) return ''
  if (x.now === 'paid') return `Paid up to ${fullDate(dayAfter(x.upTo))}`
  if (x.now === 'waiting') return 'Waiting for your landlord'
  if (x.now === 'off') return 'Paused'
  if (x.now === 'later') return `You pay it from ${fullDate(x.first)}`
  return 'Not paid yet'
})

function back() {
  if (window.history.state?.back) router.back()
  else router.push('/tenant/utilities')
}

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
  <div class="mx-auto max-w-lg pb-16">
    <div class="mb-4 flex items-center gap-2">
      <button type="button" class="flex h-11 items-center gap-1.5 rounded-2xl bg-white pr-4 pl-3 text-sm font-semibold text-slate-700 shadow-sm ring-1 ring-slate-200 active:scale-95" @click="back">
        <ArrowLeft class="size-[1.1rem]" /> Utilities
      </button>
    </div>

    <template v-if="u && s">
      <!-- The utility, and where they stand -->
      <section class="t-hero card-in relative overflow-hidden rounded-3xl p-6" :class="HERO[s.now]">
        <div class="flex items-start gap-4">
          <UtilityIcon :name="u.name" size="xl" class="t-ico" />
          <div class="min-w-0 flex-1">
            <h1 class="text-2xl font-bold tracking-tight">{{ u.name }}</h1>
            <p class="mt-0.5 text-lg font-bold tabular-nums">{{ formatUGX(u.amount) }} <span class="text-sm font-medium opacity-80">{{ perText(u) }}</span></p>
          </div>
        </div>
        <p class="t-status mt-5"><component :is="ICON[s.now]" class="size-4" stroke-width="2.6" /> {{ headline }}</p>
        <p v-if="owed" class="mt-2 text-sm opacity-90">To pay now: <strong class="tabular-nums">{{ formatUGX(owed) }}</strong> · {{ rangesText(s.owed) }}</p>
      </section>

      <!-- Pay -->
      <RouterLink v-if="!blocked" :to="`/tenant/utilities/${u.id}/pay`" class="pay-cta card-in mt-4" data-pay-utility>
        <Wallet class="size-5" /> Pay {{ u.name }}<template v-if="owed && (!most || owed <= most.amount)"> · {{ formatUGX(owed) }}</template>
      </RouterLink>
      <p v-else class="mt-4 flex items-start gap-2 rounded-2xl bg-slate-100 p-3.5 text-sm text-slate-600"><Info class="mt-0.5 size-4 shrink-0" /> {{ blocked }}</p>

      <!-- Where they stand -->
      <section class="mt-6">
        <h2 class="section-title">Where you stand</h2>
        <dl class="sheet divide-y divide-slate-100 text-sm">
          <div class="t-row"><dt>Today</dt><dd>{{ NOW_TEXT[s.now] }}<span class="t-sub">{{ fullDate(s.today) }}</span></dd></div>
          <div v-if="s.owedDays" class="t-row"><dt>Not paid</dt><dd class="t-red">{{ rangesText(s.owed) }}<span class="block text-xs font-normal tabular-nums">{{ formatUGX(owed) }} · {{ durationText(s.owedDays, u) }}</span></dd></div>
          <div v-if="s.waiting.length" class="t-row"><dt>Waiting</dt><dd class="t-amber">{{ rangesText(s.waiting) }}</dd></div>
          <div class="t-row"><dt>Paid up to</dt><dd>{{ s.upTo ? fullDate(dayAfter(s.upTo)) : 'Nothing paid yet' }}<span v-if="s.ahead" class="block text-xs font-normal text-emerald-700">{{ durationText(s.ahead, u) }} ahead</span></dd></div>
          <div class="t-row"><dt>How often</dt><dd>{{ frequencyOf(u).label }}<span class="t-sub">Pay any amount: it pays for the days it covers</span></dd></div>
          <div class="t-row"><dt>You pay it from</dt><dd>{{ fullDate(s.first) }}</dd></div>
        </dl>
      </section>

      <!-- How it can be paid -->
      <section class="mt-6">
        <h2 class="section-title">Ways to pay</h2>
        <div class="grid gap-2" :class="u.methods.length > 1 && 'grid-cols-2'">
          <div v-for="m in u.methods" :key="m" class="way">
            <span class="way-ico"><component :is="METHODS[m][2]" class="size-4" /></span>
            <span class="min-w-0">
              <span class="block text-sm font-semibold text-slate-900">{{ METHODS[m][0] }}</span>
              <span class="block truncate text-xs text-slate-500">{{ METHODS[m][1] }}</span>
            </span>
          </div>
        </div>
        <p v-if="u.note" class="mt-3 flex items-start gap-2 rounded-2xl bg-amber-50 px-3.5 py-3 text-sm text-amber-900"><StickyNote class="mt-0.5 size-4 shrink-0" /> <span><strong>From {{ landlordName }}:</strong> {{ u.note }}</span></p>
      </section>

      <!-- Their payments of it -->
      <section class="mt-6">
        <h2 class="section-title">Your payments</h2>
        <p v-if="receiptError" class="form-error mb-2" role="alert">{{ receiptError }}</p>
        <div class="sheet">
          <ul v-if="mine.length" class="divide-y divide-slate-100">
            <UtilityPaymentRow v-for="p in mine" :key="p.id" :p="p" mode="mine" :saving="saving" @download="downloadOnce" />
          </ul>
          <EmptyState v-else compact :icon="CalendarCheck" title="No payments yet" text="Your payments of this utility show here, each with its receipt." />
        </div>
      </section>
    </template>

    <div v-else class="sheet">
      <EmptyState kind="missing" :title="rental.loaded ? 'This utility is not here' : 'Loading…'" :text="rental.loaded ? 'Your landlord may have removed it.' : ''" to="/tenant/utilities" :action="rental.loaded ? 'Back to utilities' : ''" />
    </div>
  </div>
</template>

<style scoped>
.t-hero { --color-white: #fff; color: #fff; box-shadow: 0 20px 40px -26px rgb(0 0 0 / 0.6); }
.t-hero::after { content: ''; position: absolute; inset: auto -25% -55% auto; width: 65%; aspect-ratio: 1; border-radius: 9999px; background: rgb(255 255 255 / 0.12); pointer-events: none; }
.h-paid { background: linear-gradient(135deg, #14b8a6, #0f766e 55%, #0a3b38); }
.h-wait { background: linear-gradient(135deg, #f5b544, #d97706 55%, #92400e); }
.h-due { background: linear-gradient(135deg, #f97316, #dc2626 60%, #7f1d1d); }
.h-later, .h-off { background: linear-gradient(135deg, #64748b, #334155 60%, #1e293b); }
html.dark .t-hero { background: #000000; box-shadow: inset 0 0 0 1px #2a2a2a; }
html.dark .h-paid { border-top: 3px solid #14b8a6; }
html.dark .h-wait { border-top: 3px solid #f59e0b; }
html.dark .h-due { border-top: 3px solid #ef4444; }
.t-ico { box-shadow: 0 0 0 3px rgb(255 255 255 / 0.35), 0 10px 20px -10px rgb(0 0 0 / 0.6); }
.t-status { display: inline-flex; align-items: center; gap: 0.45rem; border-radius: 9999px; padding: 0.4rem 0.85rem; font-size: 0.875rem; font-weight: 700; background: rgb(255 255 255 / 0.2); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.3); }
.pay-cta { display: flex; height: 3.5rem; align-items: center; justify-content: center; gap: 0.55rem; border-radius: 1.1rem; font-size: 1rem; font-weight: 700; color: #fff; background: linear-gradient(135deg, #14b8a6, #0f766e 60%, #0a3b38); box-shadow: 0 16px 30px -16px rgb(15 118 110 / 0.9); transition: transform 0.12s ease, filter 0.15s ease; }
.pay-cta:hover { filter: brightness(1.06); }
.pay-cta:active { transform: scale(0.98); }
.t-row { display: flex; align-items: flex-start; justify-content: space-between; gap: 1rem; padding: 0.8rem 1rem; }
.t-row dt { flex-shrink: 0; color: var(--color-slate-500); }
.t-row dd { min-width: 0; text-align: right; font-weight: 600; color: var(--color-slate-900); }
.t-row dd.t-red { color: var(--color-red-600); }
.t-row dd.t-amber { color: var(--color-amber-700); }
.t-sub { display: block; font-size: 0.75rem; font-weight: 400; color: var(--color-slate-500); }
.way { display: flex; align-items: center; gap: 0.7rem; border-radius: 1rem; padding: 0.75rem 0.85rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
.way-ico { display: flex; width: 2.2rem; height: 2.2rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 0.75rem; color: var(--color-brand-700); background: var(--color-brand-50); }
.card-in { animation: card-in 0.4s cubic-bezier(0.16, 1, 0.3, 1) backwards; }
@keyframes card-in { from { opacity: 0; transform: translateY(8px); } }
@media (prefers-reduced-motion: reduce) { .card-in { animation: none; } }
</style>
