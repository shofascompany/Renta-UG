<script setup>
import { computed, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ArrowLeft, ArrowDownLeft, Banknote, Search, ListFilter, Check, X, Layers, Smartphone, Landmark } from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { useFilter } from '@/composables/useFilter'
import { searcher } from '@/lib/search'
import { useRentAnalytics, longMonth, periodOf, CHANNELS } from '@/composables/useRentAnalytics'
import { formatUGX, formatDate, formatPeriod } from '@/utils/format'
import DropMenu from '@/components/admin/DropMenu.vue'
import ListRow from '@/components/admin/ListRow.vue'
import EmptyState from '@/components/EmptyState.vue'

// Every amount received, grouped by month. Tap a row → the payment's own page (the whole payment, its receipt,
// WhatsApp and Reverse payment: PaymentDetailView). The receipt is downloaded or shared from there only.
// The three coloured figures split the money by how it came in (mobile money, bank, cash); tapping one shows only
// those payments. The filter button does the same from a drop-down.
const rental = useRentalStore()
const a = useRentAnalytics()
const route = useRoute()
const router = useRouter()

const channel = useFilter('by', 'all', ['all', ...CHANNELS])
const query = useFilter('q', '')

const tenantName = (id) => rental.tenantById(id)?.name ?? 'Former tenant'
const place = (id) => (id && rental.propertyById(id) ? rental.placeName(id) : 'Removed house')

const found = computed(() => {
  const hit = searcher(query.value)
  return a.revenue.value.filter((r) =>
    hit(tenantName(r.tenantId), rental.tenantById(r.tenantId)?.phone, place(r.propertyId), r.reference, r.method, r.note, r.period && formatPeriod(r.period), formatDate(r.at), String(r.amount), formatUGX(r.amount)),
  )
})
const list = computed(() => found.value.filter((r) => channel.value === 'all' || r.channel === channel.value))
const total = computed(() => list.value.reduce((s, r) => s + r.amount, 0))

const groups = computed(() => {
  const map = new Map()
  for (const r of list.value) {
    const key = r.at ? periodOf(new Date(r.at)) : 'unknown'
    if (!map.has(key)) map.set(key, { key, label: key === 'unknown' ? 'Date unknown' : longMonth(key), rows: [], total: 0 })
    const g = map.get(key)
    g.rows.push(r)
    g.total += r.amount
  }
  return [...map.values()]
})

// Beside each filter: how many it shows with the search as it is
const counts = computed(() => Object.fromEntries([['all', found.value.length], ...CHANNELS.map((c) => [c, found.value.filter((r) => r.channel === c).length])]))

// The filter drop-down and the coloured figures share these
const FILTERS = [
  { key: 'all', label: 'All payments', icon: Layers, ico: 'bg-slate-100 text-slate-600' },
  { key: 'Mobile money', label: 'Mobile money', icon: Smartphone, ico: 'bg-blue-50 text-blue-700' },
  { key: 'Bank', label: 'Bank', icon: Landmark, ico: 'bg-teal-50 text-teal-700' },
  { key: 'Cash', label: 'Cash', icon: Banknote, ico: 'bg-amber-50 text-amber-700' },
]
const filterLabel = computed(() => FILTERS.find((f) => f.key === channel.value)?.label ?? 'Filter')
const TILES = [
  { key: 'Mobile money', icon: Smartphone, tone: 'tx-mobile' },
  { key: 'Bank', icon: Landmark, tone: 'tx-bank' },
  { key: 'Cash', icon: Banknote, tone: 'tx-cash' },
]
const NUMBER = new Intl.NumberFormat('en-UG', { maximumFractionDigits: 0 })
const pick = (key) => (channel.value = channel.value === key ? 'all' : key)

// A row's look: how the money came in
const LOOK = {
  Cash: { disc: 'disc-amber', icon: Banknote },
  Bank: { disc: 'disc-sky', icon: Landmark },
  'Mobile money': { disc: 'disc-emerald', icon: ArrowDownLeft },
}
const look = (r) => LOOK[r.channel] ?? LOOK['Mobile money']
const methodText = (r) => (r.channel === 'Cash' ? 'Cash' : r.method || r.channel)

// A payment's page: its rent month, with this payment shown first. (Money with no receipt behind it: just the month.)
const pageOf = (r) => ({ path: `/landlord/payments/${r.paymentId}`, query: String(r.id).startsWith('charge-') ? {} : { receipt: r.id } })
const openPayment = (r) => r.paymentId && router.push(pageOf(r))
// Older links (?open=<id>) go straight to that payment's page
onMounted(() => {
  const r = route.query.open && a.revenue.value.find((x) => x.id === route.query.open)
  if (r?.paymentId) router.replace(pageOf(r))
})
</script>

<template>
  <div class="mx-auto max-w-4xl">
    <RouterLink to="/landlord" class="mb-4 inline-flex items-center gap-1.5 py-1 text-sm font-medium text-slate-500 hover:text-slate-900">
      <ArrowLeft class="size-4" /> Overview
    </RouterLink>

    <section class="page-hero rise px-5 py-6 sm:px-8 sm:py-7">
      <p class="text-xs font-semibold tracking-[0.14em] text-white/70 uppercase">Transactions</p>
      <p class="mt-3 text-sm text-white/80">Total collected · all money received</p>
      <p class="mt-1 text-4xl font-bold tracking-tight tabular-nums">{{ formatUGX(a.totalRevenue.value) }}</p>
      <p class="mt-1 text-sm text-white/70">
        {{ a.revenue.value.length }} payment{{ a.revenue.value.length === 1 ? '' : 's' }}
        <template v-if="list.length !== a.revenue.value.length || channel !== 'all'"> · showing {{ list.length }} worth {{ formatUGX(total) }}</template>
      </p>

      <!-- How the money came in: each its own colour. Tap one to show only those payments. -->
      <div class="mt-5 grid grid-cols-3 gap-2 sm:gap-2.5" data-tx-stats>
        <button
          v-for="t in TILES"
          :key="t.key"
          type="button"
          class="tx-stat"
          :class="[t.tone, channel === t.key && 'tx-on']"
          :aria-pressed="channel === t.key"
          :aria-label="`${t.key}: ${formatUGX(a.channel(t.key).value)}, ${a.channel(t.key).count} payments. Show only ${t.key.toLowerCase()} payments`"
          @click="pick(t.key)"
        >
          <span class="tx-ico"><component :is="t.icon" class="size-[1.05rem]" /></span>
          <span class="tx-label">{{ t.key }}</span>
          <span class="tx-value"><span class="tx-cur">UGX</span>{{ NUMBER.format(a.channel(t.key).value) }}</span>
          <span class="tx-sub">{{ a.channel(t.key).count }} payment{{ a.channel(t.key).count === 1 ? '' : 's' }} · {{ a.channel(t.key).share }}%</span>
          <span class="tx-bar" aria-hidden="true"><span :style="{ width: `${a.channel(t.key).share}%` }" /></span>
        </button>
      </div>
    </section>

    <!-- Search · filter (drop-down) -->
    <div class="mt-5 flex items-center gap-2" data-tx-tools>
      <div class="relative min-w-0 flex-1">
        <Search class="pointer-events-none absolute top-1/2 left-3.5 size-4 -translate-y-1/2 text-slate-400" />
        <input v-model="query" class="input h-11 rounded-xl bg-white pl-10" placeholder="Search tenant, house or reference" />
      </div>
      <DropMenu label="Filter payments" title="Show" width="w-64" trigger-class="tool-btn" :class="channel !== 'all' && 'is-on'">
        <template #trigger>
          <ListFilter class="size-[1.15rem]" />
          <span class="hidden sm:inline">{{ filterLabel }}</span>
          <span v-if="channel !== 'all'" class="tool-dot" />
        </template>
        <template #default="{ close }">
          <button
            v-for="f in FILTERS"
            :key="f.key"
            type="button"
            role="menuitemradio"
            :aria-checked="channel === f.key"
            class="menu-item"
            :class="channel === f.key && 'menu-item-on'"
            @click="channel = f.key; close()"
          >
            <span class="menu-ico" :class="f.ico"><component :is="f.icon" class="size-4" /></span>
            <span class="flex-1 text-left">{{ f.label }}</span>
            <span class="menu-count">{{ counts[f.key] }}</span>
            <span v-if="channel === f.key" class="menu-check"><Check class="size-3" stroke-width="3" /></span>
          </button>
        </template>
      </DropMenu>
    </div>

    <!-- Active filter chip -->
    <div v-if="channel !== 'all'" class="mt-3 flex">
      <button type="button" class="inline-flex items-center gap-1.5 rounded-full bg-brand-50 py-1.5 pr-2.5 pl-3 text-xs font-semibold text-brand-700" @click="channel = 'all'">
        {{ filterLabel }} · {{ list.length }} <X class="size-3.5" />
      </button>
    </div>

    <!-- Months -->
    <section v-for="(g, gi) in groups" :key="g.key" class="rise mt-6" :style="{ '--d': `${80 + gi * 40}ms` }">
      <div class="mb-2.5 flex items-baseline justify-between px-1">
        <h2 class="text-xs font-semibold tracking-[0.12em] text-slate-500 uppercase">{{ g.label }}</h2>
        <p class="text-sm font-semibold text-slate-900 tabular-nums">{{ formatUGX(g.total) }}</p>
      </div>
      <div class="sheet">
        <ul class="divide-y divide-slate-100">
          <ListRow
            v-for="r in g.rows"
            :key="r.id"
            :title="tenantName(r.tenantId)"
            :subtitle="`${place(r.propertyId)} · ${formatDate(r.at)}`"
            :value="formatUGX(r.amount)"
            :value-sub="methodText(r)"
            value-class="text-emerald-700"
            @click="openPayment(r)"
          >
            <template #icon>
              <span class="icon-disc" :class="look(r).disc"><component :is="look(r).icon" class="size-5" /></span>
            </template>
          </ListRow>
        </ul>
      </div>
    </section>

    <div v-if="!groups.length" class="sheet mt-6"><EmptyState kind="money" :title="a.revenue.value.length ? 'No payments match' : 'No revenue yet'" :text="a.revenue.value.length ? 'Try another search or filter.' : 'Payments from tenants appear here as they come in.'" /></div>
  </div>
</template>

<style scoped>
/* The three figures on the hero: mobile money blue, bank aqua, cash amber (fixed colours, light and dark mode) */
.tx-stat {
  --color-white: #fff;
  position: relative;
  display: flex;
  min-width: 0;
  flex-direction: column;
  align-items: flex-start;
  overflow: hidden;
  border-radius: 1.05rem;
  padding: 0.8rem 0.8rem 0.85rem;
  color: #fff;
  text-align: left;
  container-type: inline-size;
  transition: transform 0.15s ease, box-shadow 0.15s ease;
}
.tx-stat:active { transform: scale(0.97); }
.tx-ico { display: flex; width: 2rem; height: 2rem; align-items: center; justify-content: center; border-radius: 0.65rem; margin-bottom: 0.55rem; }
.tx-label { max-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-size: 0.625rem; font-weight: 700; letter-spacing: 0.09em; text-transform: uppercase; color: rgb(255 255 255 / 0.85); }
.tx-value { max-width: 100%; margin-top: 0.2rem; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-size: 1rem; font-size: clamp(0.72rem, 12cqi, 1.3rem); line-height: 1.15; font-weight: 800; font-variant-numeric: tabular-nums; }
.tx-cur { margin-right: 0.22em; font-size: 0.62em; font-weight: 700; opacity: 0.8; }
.tx-sub { max-width: 100%; margin-top: 0.2rem; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-size: 0.66rem; color: rgb(255 255 255 / 0.78); }
.tx-bar { display: block; width: 100%; height: 0.28rem; margin-top: 0.55rem; overflow: hidden; border-radius: 9999px; background: rgb(255 255 255 / 0.2); }
.tx-bar > span { display: block; height: 100%; border-radius: 9999px; background: #fff; transition: width 0.6s cubic-bezier(0.22, 1, 0.36, 1); }

.tx-mobile { background: linear-gradient(140deg, rgb(96 165 250 / 0.42), rgb(37 99 235 / 0.3)); box-shadow: inset 0 0 0 1px rgb(191 219 254 / 0.45); }
.tx-mobile .tx-ico { color: #1e3a8a; background: linear-gradient(140deg, #bfdbfe, #60a5fa); }
.tx-bank { background: linear-gradient(140deg, rgb(45 212 191 / 0.4), rgb(14 165 233 / 0.28)); box-shadow: inset 0 0 0 1px rgb(153 246 228 / 0.45); }
.tx-bank .tx-ico { color: #134e4a; background: linear-gradient(140deg, #99f6e4, #2dd4bf); }
.tx-cash { background: linear-gradient(140deg, rgb(251 191 36 / 0.42), rgb(249 115 22 / 0.28)); box-shadow: inset 0 0 0 1px rgb(253 230 138 / 0.5); }
.tx-cash .tx-ico { color: #78350f; background: linear-gradient(140deg, #fde68a, #f59e0b); }
.tx-on { box-shadow: inset 0 0 0 2px #fff, 0 10px 22px -12px rgb(0 0 0 / 0.55); }

@media (min-width: 640px) {
  .tx-stat { padding: 0.95rem 1rem 1rem; border-radius: 1.15rem; }
  .tx-ico { width: 2.2rem; height: 2.2rem; border-radius: 0.75rem; }
  .tx-label { font-size: 0.6875rem; }
  .tx-sub { font-size: 0.72rem; }
}

/* Toolbar button (filter) */
:deep(.tool-btn) {
  position: relative;
  display: inline-flex;
  height: 2.75rem;
  min-width: 2.75rem;
  align-items: center;
  justify-content: center;
  gap: 0.5rem;
  border-radius: 0.875rem;
  border: 1px solid var(--color-slate-200);
  background: var(--color-white);
  padding: 0 0.85rem;
  font-size: 0.875rem;
  font-weight: 500;
  color: var(--color-slate-700);
  transition: background-color 0.15s ease, border-color 0.15s ease;
}
:deep(.tool-btn:hover) { background: var(--color-slate-50); }
:deep(.tool-btn[aria-expanded='true']) { border-color: var(--color-brand-200); background: var(--color-brand-50); color: var(--color-brand-700); }
.is-on :deep(.tool-btn) { border-color: var(--color-brand-200); color: var(--color-brand-700); }
.tool-dot {
  position: absolute;
  top: 0.45rem;
  right: 0.45rem;
  width: 0.5rem;
  height: 0.5rem;
  border-radius: 9999px;
  background: var(--color-brand-600);
  box-shadow: 0 0 0 2px var(--color-white);
}
@media (min-width: 640px) { .tool-dot { position: static; box-shadow: none; } }
</style>

<style>
/* Dark mode: the hero is black, so the figures keep their colour on the edge and in the icon */
html.dark .tx-stat { background: #000000; }
html.dark .tx-mobile { box-shadow: inset 0 0 0 1px rgb(96 165 250 / 0.5); }
html.dark .tx-bank { box-shadow: inset 0 0 0 1px rgb(45 212 191 / 0.5); }
html.dark .tx-cash { box-shadow: inset 0 0 0 1px rgb(251 191 36 / 0.5); }
html.dark .tx-on { box-shadow: inset 0 0 0 2px #fff; }
html.dark .tx-bar > span { background: #e5e5e5; }
</style>
