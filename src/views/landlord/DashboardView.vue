<script setup>
import { computed } from 'vue'
import { useRouter } from 'vue-router'
import {
  Wallet, Building2, Banknote, CalendarCheck, DoorOpen, ChevronRight, CalendarClock, ArrowDownLeft, BarChart3, Plus, History, Trophy,
  Smartphone, House, UserCog, Send, AlertCircle, Landmark, Zap, HandCoins, Pause,
} from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { useAuthStore } from '@/stores/auth'
import { useRentAnalytics, compactUGX, longMonth } from '@/composables/useRentAnalytics'
import { formatUGX, formatDate, millionsUGX } from '@/utils/format'
import { now } from '@/lib/now'
import { UTILITY_SUGGESTIONS, utilityState, kampalaMonth, monthLong } from '@/lib/utilities'
import Panel from '@/components/admin/Panel.vue'
import ListRow from '@/components/admin/ListRow.vue'
import PayStatus from '@/components/PayStatus.vue'
import ColumnChart from '@/components/charts/ColumnChart.vue'
import RankBars from '@/components/charts/RankBars.vue'
import EmptyState from '@/components/EmptyState.vue'
import RotatingText from '@/components/RotatingText.vue'
import UtilityIcon from '@/components/utilities/UtilityIcon.vue'

// Landlord overview: total revenue, the best house, cash vs mobile money, properties,
// how long each tenant has left, and what needs action. Every row opens its details.
const rental = useRentalStore()
const router = useRouter()
const auth = useAuthStore()
const a = useRentAnalytics()

const fullName = computed(() => auth.profile?.full_name?.trim() ?? '')

// Subtitle under the greeting: a new sentence every few seconds, built from the landlord's own numbers
const lines = computed(() => {
  const out = ['Here is how things are doing today.']
  const tenants = rental.currentTenants.length
  const vacant = a.occupancy.value.vacant
  const owing = a.topDebtors.value.length
  const month = a.thisMonth.value
  if (month.collected) out.push(`You have collected ${formatUGX(month.collected)} this month.`)
  if (month.billed) out.push(`${month.rate}% of this month's rent is already in.`)
  if (tenants) out.push(`${tenants} tenant${tenants === 1 ? ' is' : 's are'} renting from you right now.`)
  if (owing) out.push(`${owing} tenant${owing === 1 ? ' still has' : 's still have'} rent to pay.`)
  else if (tenants) out.push('Every tenant is up to date with their rent.')
  if (vacant) out.push(`${vacant} room${vacant === 1 ? ' is' : 's are'} ready for a new tenant.`)
  else if (rental.properties.length) out.push('Every room you own is occupied.')
  if (cashToConfirm.value.length) out.push(`${cashToConfirm.value.length} cash payment${cashToConfirm.value.length === 1 ? ' is' : 's are'} waiting for you to confirm.`)
  const utilityWaiting = rental.pendingUtilityPayments.length
  if (utilityWaiting) out.push(`${utilityWaiting} utility payment${utilityWaiting === 1 ? ' is' : 's are'} waiting for you to confirm.`)
  out.push('Tap any row below to see its full details.')
  return out
})
const today = new Date().toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long' })

const chart = computed(() =>
  a.months6.value.map((m) => ({ label: m.label, full: longMonth(m.period), value: m.collected, ghost: m.billed })),
)
const cashToConfirm = computed(() => rental.pendingCash.filter((c) => c.submittedRole === 'tenant'))


// My properties: rentals (with their rooms) and standalone houses
const collectedAt = (id) => a.byHouse.value.find((h) => h.id === id)?.value ?? 0
const places = computed(() => {
  const rentals = rental.rentals.map((r) => {
    const rooms = rental.roomsOf(r.id)
    const occupied = rooms.filter((p) => rental.tenantForProperty(p.id)).length
    return {
      key: r.id, kind: 'rental', to: `/landlord/rentals/${r.id}`, name: r.name,
      sub: `${rooms.length} room${rooms.length === 1 ? '' : 's'} · ${occupied} occupied`,
      collected: rooms.reduce((s, p) => s + collectedAt(p.id), 0),
    }
  })
  const houses = rental.properties
    .filter((p) => !p.rentalId || !rental.rentalById(p.rentalId))
    .map((p) => {
      const t = rental.tenantForProperty(p.id)
      return { key: p.id, kind: 'house', to: `/landlord/properties/${p.id}`, name: p.name, sub: t ? t.name : 'Vacant', collected: collectedAt(p.id), vacant: !t }
    })
  return [...rentals, ...houses]
})

// More than one rental / house → compare them; just one → its months
const manyPlaces = computed(() => places.value.length > 1)
// Rental (or house) that earned the most — shown when there are 2+ properties to compare
const best = computed(() => {
  if (places.value.length < 2) return null
  const top = [...places.value].sort((x, y) => y.collected - x.collected)[0]
  return top.collected > 0 ? top : null
})


// This month's rent (shown when there's only one rental)
const monthName = new Date().toLocaleDateString('en-GB', { month: 'long', year: 'numeric' })
const monthCounts = computed(() => {
  const period = new Date().toLocaleDateString('en-CA').slice(0, 7)
  const charges = rental.payments.filter((p) => p.period === period)
  return { paid: charges.filter((p) => p.status === 'paid').length, unpaid: charges.filter((p) => p.status !== 'paid').length }
})

const placeBars = computed(() =>
  [...places.value].sort((x, y) => y.collected - x.collected).map((p) => ({ label: p.name, value: p.collected })),
)

// Mobile money vs bank vs cash
const paymentsCount = computed(() => a.channels.value.reduce((s, c) => s + c.count, 0))
const channelIcon = { 'Mobile money': Smartphone, Bank: Landmark, Cash: Banknote }

const stays = computed(() => a.tenancies.value.slice(0, 5))
const recent = computed(() => a.revenue.value.slice(0, 5))
const debtors = computed(() => a.topDebtors.value.slice(0, 5))
const managedCount = computed(() => rental.currentTenants.filter((t) => t.managedByLandlord).length)

const tenantName = (id) => rental.tenantById(id)?.name ?? 'Former tenant'
// A tenant without a smartphone has their own account page; everyone else opens the normal tenant page
const tenantLink = (t) => (t.managedByLandlord ? `/landlord/managed/${t.id}` : `/landlord/tenants/${t.id}`)
const leftTone = (d) => (d === null ? 'disc-slate' : d <= 7 ? 'disc-red' : d <= 30 ? 'disc-amber' : 'disc-sky')

// Utilities (water, electricity, garbage…) tenants pay on top of rent: this month at a glance, and a quick way to add one
const utilityMonth = computed(() => kampalaMonth(now.value))
const utilityCards = computed(() => {
  const at = now.value
  return rental.utilitiesOf().map((u) => {
    const pays = rental.utilityPaymentsByUtility.get(u.id) ?? []
    const payers = u.active ? rental.payersOf(u) : []
    let paid = 0
    let due = 0
    for (const t of payers) {
      const s = utilityState(u, t, pays.filter((p) => p.tenantId === t.id), at)
      if (s.thisMonth === 'paid') paid++
      else if (s.thisMonth === 'due') due++
    }
    return { u, payers: payers.length, paid, due }
  })
})
const utilityTotals = computed(() => ({
  on: utilityCards.value.filter((c) => c.u.active).length,
  due: utilityCards.value.reduce((s, c) => s + c.due, 0),
  monthIn: rental.utility_payments
    .filter((p) => p.status === 'confirmed' && String(p.paidOn).slice(0, 7) === utilityMonth.value)
    .reduce((s, p) => s + p.amount, 0),
}))
const utilityStarters = UTILITY_SUGGESTIONS.slice(0, 4)
// Adding one opens its own page (views/landlord/UtilityFormView.vue), with a starter's name filled in
const addUtility = (name = '') => router.push({ path: '/landlord/utilities/new', query: name ? { name } : {} })
</script>

<template>
  <div class="mx-auto max-w-6xl space-y-6">
    <!-- Total revenue -->
    <section class="page-hero rise px-4 py-5 sm:px-8 sm:py-8" data-tour="ll-hero">
      <p class="text-[11px] font-semibold tracking-[0.14em] text-white/70 uppercase sm:text-xs">{{ today }}</p>

      <!-- Greeting -->
      <h1 class="mt-2 text-2xl leading-tight font-bold tracking-tight sm:text-3xl">Hello, {{ fullName || 'there' }}</h1>
      <div class="relative mt-1.5 h-6 overflow-hidden sm:h-7" aria-live="polite">
        <RotatingText v-slot="{ item }" :items="lines" :every="4000" still-when-reduced-motion>
          <Transition name="line">
            <p :key="item" class="absolute inset-x-0 truncate text-sm text-white/80 sm:text-base">{{ item }}</p>
          </Transition>
        </RotatingText>
      </div>

      <div class="mt-4 grid grid-cols-2 gap-2 sm:mt-6 sm:max-w-md sm:gap-3">
        <RouterLink to="/landlord/revenue" class="hero-stat hero-stat-link rev-tile" :title="formatUGX(a.totalRevenue.value)" :aria-label="`Total revenue ${formatUGX(a.totalRevenue.value)}`">
          <p class="hero-stat-label rev-label"><span class="rev-dot" /> Total revenue</p>
          <p class="hero-stat-value rev-value text-lg sm:text-2xl">
            <span class="truncate"><span class="rev-cur">UGX</span> {{ millionsUGX(a.totalRevenue.value) }}</span>
            <ChevronRight class="rev-chev size-4 shrink-0" />
          </p>
          <p class="rev-sub text-[10px] font-medium sm:text-xs">All money collected</p>
        </RouterLink>
        <RouterLink :to="{ path: '/landlord/properties', query: { show: 'vacant' } }" class="hero-stat hero-stat-link" data-tour="ll-vacant">
          <p class="hero-stat-label">Unoccupied</p>
          <p class="hero-stat-value flex items-center justify-between gap-1 text-base sm:text-xl">
            {{ a.occupancy.value.vacant }} {{ a.occupancy.value.vacant === 1 ? 'room' : 'rooms' }}
            <ChevronRight class="size-4 shrink-0 text-white/60" />
          </p>
        </RouterLink>
      </div>

      <div class="mt-4 grid grid-cols-2 gap-2 sm:mt-6 sm:flex sm:flex-wrap sm:gap-2.5">
        <RouterLink to="/landlord/revenue" class="hero-btn hero-btn-solid" data-tour="ll-transactions"><History class="size-4" /> Transactions</RouterLink>
        <RouterLink to="/landlord/payments" class="hero-btn hero-btn-glass"><Wallet class="size-4" /> Payments</RouterLink>
      </div>
    </section>

    <!-- Needs action -->
    <RouterLink
      v-if="cashToConfirm.length"
      to="/landlord/payments"
      class="rise flex items-center gap-4 rounded-2xl border border-amber-200 bg-amber-50 p-4 transition hover:bg-amber-100/60"
    >
      <span class="icon-disc disc-amber bg-white"><Banknote class="size-5" /></span>
      <div class="min-w-0 flex-1">
        <p class="font-semibold text-slate-900">{{ cashToConfirm.length }} cash payment{{ cashToConfirm.length === 1 ? '' : 's' }} to confirm</p>
        <p class="truncate text-sm text-slate-600">Tenants say they paid you in cash.</p>
      </div>
      <ChevronRight class="size-5 shrink-0 text-amber-700" />
    </RouterLink>

    <!-- Tenants asking to leave -->
    <RouterLink
      v-if="rental.pendingMoveOuts.length"
      to="/landlord/move-outs"
      class="rise flex items-center gap-4 rounded-2xl border border-sky-200 bg-sky-50 p-4 transition hover:bg-sky-100/60"
    >
      <span class="icon-tile tile-sky"><DoorOpen class="size-5" /></span>
      <div class="min-w-0 flex-1">
        <p class="font-semibold text-slate-900">{{ rental.pendingMoveOuts.length }} request{{ rental.pendingMoveOuts.length === 1 ? '' : 's' }} to leave</p>
        <p class="truncate text-sm text-slate-600">A tenant wants to move out. Review and approve or decline.</p>
      </div>
      <ChevronRight class="size-5 shrink-0 text-sky-700" />
    </RouterLink>

    <!-- Utility payments tenants sent -->
    <RouterLink
      v-if="rental.pendingUtilityPayments.length"
      :to="{ path: '/landlord/utilities', query: { tab: 'record' } }"
      class="rise flex items-center gap-4 rounded-2xl border border-amber-200 bg-amber-50 p-4 transition hover:bg-amber-100/60"
    >
      <span class="icon-tile tile-amber"><HandCoins class="size-5" /></span>
      <div class="min-w-0 flex-1">
        <p class="font-semibold text-slate-900">{{ rental.pendingUtilityPayments.length }} utility payment{{ rental.pendingUtilityPayments.length === 1 ? '' : 's' }} to confirm</p>
        <p class="truncate text-sm text-slate-600">Tenants say they paid water, electricity or another utility.</p>
      </div>
      <ChevronRight class="size-5 shrink-0 text-amber-700" />
    </RouterLink>
    <!-- Getting started -->
    <Panel v-if="!rental.properties.length" title="Get started">
      <ol class="grid gap-3 text-sm text-slate-600 sm:grid-cols-3">
        <li class="flex items-center gap-3"><span class="icon-disc disc-solid size-8 rounded-full text-xs font-bold">1</span> Add a house or a rental with rooms</li>
        <li class="flex items-center gap-3"><span class="icon-disc disc-brand size-8 rounded-full text-xs font-bold">2</span> Put a tenant in each one</li>
        <li class="flex items-center gap-3"><span class="icon-disc disc-brand size-8 rounded-full text-xs font-bold">3</span> Record rent as tenants pay</li>
      </ol>
      <RouterLink to="/landlord/properties" class="btn-primary mt-5 h-11"><Plus class="size-4" /> Add property</RouterLink>
    </Panel>

    <div class="grid gap-6 lg:grid-cols-5">
      <!-- Top earning rentals (only when there's more than one to compare) -->
      <section v-if="manyPlaces" class="rise lg:col-span-2" style="--d: 60ms">
        <h2 class="section-title">Top earner</h2>
        <div class="sheet">
          <RouterLink v-if="best" to="/landlord/earnings" class="tile-glow block px-5 py-5">
            <div class="flex items-center gap-3.5">
              <span class="icon-tile tile-amber size-12"><Trophy class="size-6" /></span>
              <div class="min-w-0 flex-1">
                <p class="text-xs font-semibold tracking-wider text-amber-700 uppercase">{{ best.kind === 'rental' ? 'Rental that earned the most' : 'Earned the most' }}</p>
                <p class="truncate text-lg font-semibold text-slate-900">{{ best.name }}</p>
              </div>
              <ChevronRight class="size-5 shrink-0 text-slate-400" />
            </div>
            <p class="mt-5 text-xs font-medium text-slate-500">Money collected</p>
            <p class="mt-0.5 text-3xl font-bold tracking-tight text-slate-900 tabular-nums">{{ formatUGX(best.collected) }}</p>
          </RouterLink>
          <div v-else class="flex items-center gap-3.5 px-5 py-6">
            <span class="icon-tile tile-slate size-12"><Trophy class="size-6" /></span>
            <p class="text-sm text-slate-500">Your top earning rental shows here once rent comes in.</p>
          </div>
        </div>
      </section>

      <!-- One rental: this month's rent instead -->
      <section v-else class="rise lg:col-span-2" style="--d: 60ms">
        <h2 class="section-title">This month's rent</h2>
        <RouterLink to="/landlord/payments" class="sheet block p-5 transition hover:bg-slate-50">
          <div class="flex items-center gap-3.5">
            <span class="icon-tile tile-teal size-12"><CalendarCheck class="size-6" /></span>
            <div class="min-w-0 flex-1">
              <p class="text-xs font-semibold tracking-wider text-brand-700 uppercase">{{ monthName }}</p>
              <p class="text-lg font-semibold text-slate-900">{{ formatUGX(a.thisMonth.value.collected) }} <span class="text-sm font-normal text-slate-500">of {{ formatUGX(a.thisMonth.value.billed) }}</span></p>
            </div>
            <ChevronRight class="size-5 shrink-0 text-slate-400" />
          </div>
          <div class="mt-4 h-2.5 overflow-hidden rounded-full bg-slate-100">
            <div class="h-full rounded-full bg-gradient-to-r from-teal-400 to-teal-700" :style="{ width: `${a.thisMonth.value.rate}%` }" />
          </div>
          <div class="mt-4 grid grid-cols-2 gap-3 text-sm">
            <div class="rounded-2xl bg-slate-50 p-3.5">
              <p class="text-xs text-slate-500">Paid</p>
              <p class="mt-0.5 text-lg font-bold text-slate-900">{{ monthCounts.paid }} <span class="text-xs font-normal text-slate-500">tenant{{ monthCounts.paid === 1 ? '' : 's' }}</span></p>
            </div>
            <div class="rounded-2xl p-3.5" :class="monthCounts.unpaid ? 'bg-amber-50' : 'bg-slate-50'">
              <p class="text-xs" :class="monthCounts.unpaid ? 'text-amber-700' : 'text-slate-500'">Still to pay</p>
              <p class="mt-0.5 text-lg font-bold" :class="monthCounts.unpaid ? 'text-amber-800' : 'text-slate-900'">{{ monthCounts.unpaid }} <span class="text-xs font-normal opacity-70">tenant{{ monthCounts.unpaid === 1 ? '' : 's' }}</span></p>
            </div>
          </div>
          <p v-if="!a.thisMonth.value.billed" class="mt-3 text-xs text-slate-500">No rent for this month yet.</p>
        </RouterLink>
      </section>
      <!-- Cash vs mobile money -->
      <section class="rise lg:col-span-3" style="--d: 100ms">
        <h2 class="section-title">Payment methods</h2>
        <div class="sheet p-5">
          <div v-if="paymentsCount" class="flex items-start gap-3.5">
            <span class="icon-disc disc-solid size-12 rounded-2xl">
              <component :is="channelIcon[a.topChannel.value.label]" class="size-6" />
            </span>
            <div class="min-w-0">
              <p class="text-xs font-semibold tracking-wider text-brand-700 uppercase">Used most</p>
              <p class="text-lg font-semibold text-slate-900">{{ a.topChannel.value.label }}</p>
              <p class="text-sm text-slate-500">{{ a.topChannel.value.count }} of {{ paymentsCount }} payments</p>
            </div>
          </div>
          <p v-else class="text-sm text-slate-500">Once tenants pay, you'll see here whether they use mobile money, the bank or cash.</p>

          <!-- one whole split in three, labelled below so colour is never the only cue -->
          <div class="viz mt-5">
            <div v-if="paymentsCount" class="flex h-3 gap-0.5 overflow-hidden" role="img" :aria-label="a.channels.value.map((c) => `${c.label} ${c.share}%`).join(', ')">
              <template v-for="c in a.channels.value" :key="c.label">
                <div v-if="c.value" class="h-full rounded-full" :style="{ width: `${c.share}%`, background: c.color }" />
              </template>
            </div>
            <div v-else class="h-3 rounded-full bg-slate-100" />

            <div class="mt-4 grid grid-cols-3 gap-2 sm:gap-3">
              <div v-for="c in a.channels.value" :key="c.label" class="min-w-0 rounded-2xl bg-slate-50 p-3 sm:p-4">
                <p class="flex items-center gap-1.5 truncate text-xs font-medium text-slate-700 sm:gap-2 sm:text-sm">
                  <span class="size-2.5 shrink-0 rounded-sm" :style="{ background: c.color }" />
                  {{ c.label }}
                </p>
                <p class="mt-2 truncate text-sm font-bold text-slate-900 tabular-nums sm:text-lg">{{ formatUGX(c.value) }}</p>
                <p class="truncate text-[11px] text-slate-500 sm:text-xs">{{ c.count }} payment{{ c.count === 1 ? '' : 's' }} · {{ c.share }}%</p>
              </div>
            </div>
          </div>
        </div>
      </section>

      <!-- Utilities: water, electricity, garbage… tenants pay with rent -->
      <section class="rise lg:col-span-5" style="--d: 120ms" data-dash-utilities>
        <div class="flex items-center justify-between">
          <h2 class="section-title">Utilities</h2>
          <RouterLink v-if="utilityCards.length" to="/landlord/utilities" class="mb-2.5 text-xs font-semibold text-brand-700">See all</RouterLink>
        </div>
        <div class="sheet overflow-hidden">
          <template v-if="utilityCards.length">
            <!-- This month, and the add button -->
            <div class="flex flex-wrap items-center gap-3.5 px-4 pt-4 sm:px-5 sm:pt-5">
              <span class="icon-tile tile-amber size-12"><Zap class="size-6" /></span>
              <div class="min-w-0 flex-1">
                <p class="text-xs font-semibold tracking-wider text-brand-700 uppercase">{{ monthLong(utilityMonth) }}</p>
                <p class="truncate text-lg font-semibold text-slate-900 tabular-nums">{{ formatUGX(utilityTotals.monthIn) }} <span class="text-sm font-normal text-slate-500">collected</span></p>
              </div>
              <button type="button" class="btn-primary h-11 w-full rounded-2xl px-5 text-sm sm:w-auto" data-dash-add-utility @click="addUtility()">
                <Plus class="size-4" stroke-width="2.6" /> Add utility
              </button>
            </div>

            <div class="mt-4 grid grid-cols-3 gap-2 px-4 sm:gap-3 sm:px-5">
              <div class="rounded-2xl bg-slate-50 p-3">
                <p class="text-xs text-slate-500">On</p>
                <p class="mt-0.5 text-lg font-bold text-slate-900 tabular-nums">{{ utilityTotals.on }}</p>
              </div>
              <RouterLink :to="{ path: '/landlord/utilities' }" class="rounded-2xl p-3 transition" :class="utilityTotals.due ? 'bg-amber-50 hover:bg-amber-100/70' : 'bg-slate-50 hover:bg-slate-100'">
                <p class="truncate text-xs" :class="utilityTotals.due ? 'text-amber-700' : 'text-slate-500'">Yet to pay</p>
                <p class="mt-0.5 text-lg font-bold tabular-nums" :class="utilityTotals.due ? 'text-amber-800' : 'text-slate-900'">{{ utilityTotals.due }}</p>
              </RouterLink>
              <RouterLink :to="{ path: '/landlord/utilities', query: { tab: 'record' } }" class="rounded-2xl bg-slate-50 p-3 transition hover:bg-slate-100">
                <p class="truncate text-xs text-slate-500">To confirm</p>
                <p class="mt-0.5 text-lg font-bold text-slate-900 tabular-nums">{{ rental.pendingUtilityPayments.length }}</p>
              </RouterLink>
            </div>

            <!-- Each utility: how many paid this month -->
            <div class="dash-ut-row flex gap-2.5 overflow-x-auto px-4 pt-4 pb-4 sm:px-5 sm:pb-5">
              <RouterLink v-for="c in utilityCards" :key="c.u.id" :to="`/landlord/utilities/${c.u.id}`" class="dash-ut" :class="!c.u.active && 'dash-ut-off'">
                <div class="flex items-center gap-2.5">
                  <UtilityIcon :name="c.u.name" size="sm" />
                  <div class="min-w-0 flex-1">
                    <p class="truncate text-sm font-semibold text-slate-900">{{ c.u.name }}</p>
                    <p class="truncate text-xs text-slate-500 tabular-nums">{{ formatUGX(c.u.amount) }} a month</p>
                  </div>
                </div>
                <template v-if="c.u.active && c.payers">
                  <div class="dash-ut-bar mt-3"><span :style="{ width: `${Math.round((c.paid / c.payers) * 100)}%` }" /></div>
                  <p class="mt-1.5 text-[11px] text-slate-500"><strong class="text-slate-800">{{ c.paid }} of {{ c.payers }}</strong> paid</p>
                </template>
                <p v-else-if="c.u.active" class="mt-3 text-[11px] text-slate-400">No tenant pays it yet</p>
                <p v-else class="mt-3 flex items-center gap-1 text-[11px] text-slate-400"><Pause class="size-3" /> Paused</p>
              </RouterLink>
              <button type="button" class="dash-ut dash-ut-add" @click="addUtility()">
                <span class="dash-ut-plus"><Plus class="size-4" stroke-width="2.6" /></span>
                <span class="text-sm font-semibold">Add another</span>
              </button>
            </div>
          </template>

          <!-- None yet -->
          <div v-else class="px-4 py-5 sm:px-6 sm:py-6">
            <div class="flex items-start gap-3.5">
              <span class="icon-tile tile-amber size-12"><Zap class="size-6" /></span>
              <div class="min-w-0 flex-1">
                <p class="font-semibold text-slate-900">Charge utilities with rent</p>
                <p class="mt-0.5 text-sm text-slate-500">Set the bills your tenants pay you every month. They pay them in the app like rent and get a receipt.</p>
              </div>
            </div>
            <div class="mt-4 grid grid-cols-2 gap-2 sm:grid-cols-4">
              <button v-for="s in utilityStarters" :key="s.name" type="button" class="dash-starter" @click="addUtility(s.name)">
                <UtilityIcon :name="s.name" size="sm" />
                <span class="min-w-0 flex-1 truncate text-left text-sm font-semibold text-slate-800">{{ s.name }}</span>
                <Plus class="size-4 shrink-0 text-slate-400" />
              </button>
            </div>
            <button type="button" class="btn-primary mt-4 h-12 w-full rounded-2xl text-[15px]" data-dash-add-utility @click="addUtility()">
              <Plus class="size-5" stroke-width="2.6" /> Add utility
            </button>
          </div>
        </div>
      </section>

      <!-- My properties -->
      <section class="rise lg:col-span-3" style="--d: 140ms">
        <div class="flex items-center justify-between">
          <h2 class="section-title">My properties</h2>
          <RouterLink to="/landlord/properties" class="mb-2.5 text-xs font-semibold text-brand-700">See all</RouterLink>
        </div>
        <div class="sheet">
          <ul v-if="places.length" class="divide-y divide-slate-100">
            <ListRow
              v-for="p in places.slice(0, 6)"
              :key="p.key"
              :to="p.to"
              :title="p.name"
              :subtitle="p.sub"
              :value="formatUGX(p.collected)"
              value-sub="collected"
            >
              <template #icon>
                <span class="icon-tile" :class="p.kind === 'rental' ? 'tile-teal' : p.vacant ? 'tile-slate' : 'tile-sky'">
                  <Building2 v-if="p.kind === 'rental'" class="size-[1.35rem]" />
                  <House v-else class="size-[1.35rem]" />
                </span>
              </template>
            </ListRow>
          </ul>
          <EmptyState v-else compact kind="places" title="No properties yet" text="Add your first house or rental to start." to="/landlord/properties" action="Add a property" />
        </div>
      </section>

      <!-- Time left in their rooms -->
      <section class="rise lg:col-span-2" style="--d: 180ms">
        <div class="flex items-center justify-between">
          <h2 class="section-title">Rental time</h2>
          <RouterLink to="/landlord/tenants" class="mb-2.5 text-xs font-semibold text-brand-700">All tenants</RouterLink>
        </div>
        <div class="sheet">
          <ul v-if="stays.length" class="divide-y divide-slate-100">
            <ListRow v-for="t in stays" :key="t.id" :to="tenantLink(t)" :title="t.name" :subtitle="rental.placeName(t.propertyId)">
              <template #icon><span class="icon-disc rounded-full" :class="leftTone(t.daysLeft)"><CalendarClock class="size-5" /></span></template>
              <template #below>
                <div v-if="t.used !== null" class="mt-2 h-1.5 overflow-hidden rounded-full bg-slate-100">
                  <div class="h-full rounded-full bg-brand-500" :style="{ width: `${t.used}%` }" />
                </div>
              </template>
              <template #value>
                <PayStatus :tenant-id="t.id" />
                <p class="mt-1 text-[11px] text-slate-500">{{ t.leaseEnd ? `${t.left.replace(' left', '')} · to ${formatDate(t.leaseEnd)}` : 'not started' }}</p>
              </template>
            </ListRow>
          </ul>
          <EmptyState v-else compact kind="time" title="No tenants yet" text="Their rental time shows here once they move in." />
        </div>
      </section>

      <!-- Rent collected: per rental when there are several, per month when there's one -->
      <Panel
        class="rise lg:col-span-3"
        style="--d: 220ms"
        title="Rent collected"
        :subtitle="manyPlaces ? `Total collected in each of your ${places.length} properties` : 'Last 6 months · against what was billed'"
      >
        <template v-if="manyPlaces">
          <RankBars :rows="placeBars" :format="formatUGX" :limit="6" />
          <RouterLink to="/landlord/earnings" class="btn-secondary mt-5 h-11 w-full">
            See details of each rental <ChevronRight class="size-4" />
          </RouterLink>
        </template>
        <ColumnChart v-else :data="chart" value-label="Collected" ghost-label="Billed" :format="formatUGX" :tick="compactUGX" />
      </Panel>

      <!-- Who owes -->
      <section class="rise lg:col-span-2" style="--d: 260ms">
        <div class="flex items-center justify-between">
          <h2 class="section-title">Unpaid rent</h2>
          <RouterLink v-if="a.topDebtors.value.length > debtors.length" to="/landlord/tenants" class="mb-2.5 text-xs font-semibold text-brand-700">See all {{ a.topDebtors.value.length }}</RouterLink>
        </div>
        <div class="sheet">
          <p v-if="debtors.length" class="flex items-baseline justify-between border-b border-slate-100 px-5 py-3 text-sm">
            <span class="text-slate-500">{{ a.topDebtors.value.length }} tenant{{ a.topDebtors.value.length === 1 ? '' : 's' }} owe</span>
            <span class="font-bold text-red-600 tabular-nums">{{ formatUGX(a.totalOwed.value) }}</span>
          </p>
          <ul v-if="debtors.length" class="divide-y divide-slate-100">
            <ListRow v-for="t in debtors" :key="t.id" :to="tenantLink(t)" :title="t.name" :subtitle="`${rental.placeName(t.propertyId)} · ${t.pay.detail}`" :value="formatUGX(t.owed)" :value-sub="t.pay.how" value-class="text-red-600">
              <template #icon><span class="icon-disc rounded-full" :class="t.pay.key === 'part' ? 'disc-amber' : 'disc-red'"><AlertCircle class="size-5" /></span></template>
            </ListRow>
          </ul>
          <EmptyState v-else compact kind="done" title="Nobody owes rent" text="Every tenant is up to date." />
        </div>
      </section>

      <!-- Recent money in -->
      <section class="rise lg:col-span-3" style="--d: 300ms">
        <div class="flex items-center justify-between">
          <h2 class="section-title">Latest money in</h2>
          <RouterLink to="/landlord/revenue" class="mb-2.5 text-xs font-semibold text-brand-700">All transactions</RouterLink>
        </div>
        <div class="sheet">
          <ul v-if="recent.length" class="divide-y divide-slate-100">
            <ListRow
              v-for="r in recent"
              :key="r.id"
              :to="r.paymentId ? { path: `/landlord/payments/${r.paymentId}`, query: String(r.id).startsWith('charge-') ? {} : { receipt: r.id } } : '/landlord/revenue'"
              :title="tenantName(r.tenantId)"
              :subtitle="`${r.channel === 'Cash' ? 'Cash' : r.method || 'Mobile money'} · ${formatDate(r.at)}`"
              :value="formatUGX(r.amount)"
              value-class="text-emerald-700"
            >
              <template #icon>
                <span class="icon-disc" :class="r.channel === 'Cash' ? 'disc-amber' : r.channel === 'Bank' ? 'disc-sky' : 'disc-emerald'">
                  <Banknote v-if="r.channel === 'Cash'" class="size-5" />
                  <Landmark v-else-if="r.channel === 'Bank'" class="size-5" />
                  <ArrowDownLeft v-else class="size-5" />
                </span>
              </template>
            </ListRow>
          </ul>
          <EmptyState v-else compact kind="money" title="No payments yet" text="Money you receive appears here." />
        </div>
      </section>

      <!-- Shortcuts -->
      <section class="rise lg:col-span-2" style="--d: 340ms">
        <h2 class="section-title">Shortcuts</h2>
        <div class="sheet">
          <ul class="divide-y divide-slate-100">
            <ListRow to="/landlord/managed" title="Accounts without smartphones" :subtitle="`${managedCount} tenant${managedCount === 1 ? '' : 's'} you look after`">
              <template #icon><span class="icon-disc disc-slate"><UserCog class="size-5" /></span></template>
            </ListRow>
            <ListRow to="/landlord/notifications" title="Send a notice" subtitle="Message one tenant or everyone">
              <template #icon><span class="icon-disc disc-sky"><Send class="size-5" /></span></template>
            </ListRow>
            <ListRow to="/landlord/properties" title="Add a house or rental" subtitle="Several rooms in one business">
              <template #icon><span class="icon-disc disc-brand"><Building2 class="size-5" /></span></template>
            </ListRow>
          </ul>
        </div>
      </section>
    </div>

    <!-- Bottom button -->
    <RouterLink
      to="/landlord/reports"
      class="rise flex h-14 w-full items-center justify-center gap-2 rounded-2xl text-[15px] font-semibold text-white shadow-lg shadow-brand-900/20 transition hover:brightness-110 active:scale-[0.99]"
      style="--d: 380ms; background: linear-gradient(120deg, #14918a, #0f766e 50%, #0a3b38)"
    >
      <BarChart3 class="size-5" /> Open full reports
    </RouterLink>
  </div>
</template>

<style scoped>
/* Greeting subtitle: old line slides up and out, new one rises in */
.line-enter-active, .line-leave-active { transition: opacity 0.45s ease, transform 0.45s cubic-bezier(0.22, 1, 0.36, 1); }
.line-enter-from { opacity: 0; transform: translateY(100%); }
.line-leave-to { opacity: 0; transform: translateY(-100%); }

/* Total revenue tile: its own solid colours (green card, amber label, mint figures) in light AND dark mode,
   so it never turns plain white or black like the other tiles */
.rev-tile.hero-stat {
  background: linear-gradient(135deg, #10b981 0%, #0d9488 55%, #0f766e 100%);
  box-shadow: inset 0 0 0 1px rgb(167 243 208 / 0.55), 0 12px 26px -14px rgb(16 185 129 / 0.9);
}
.rev-tile.hero-stat:hover { background: linear-gradient(135deg, #34d399 0%, #14b8a6 55%, #0f766e 100%); }
.rev-tile .rev-label { display: flex; align-items: center; gap: 0.4rem; color: #fef3c7; }
.rev-tile .rev-dot { width: 0.5rem; height: 0.5rem; border-radius: 9999px; background: #fde68a; box-shadow: 0 0 0 3px rgb(253 230 138 / 0.3); }
.rev-tile .rev-value { display: flex; align-items: center; justify-content: space-between; gap: 0.25rem; font-weight: 800; color: #ffffff; }
.rev-tile .rev-cur { margin-right: 0.15rem; font-size: 0.65em; font-weight: 700; letter-spacing: 0.04em; color: #fde68a; }
.rev-tile .rev-chev { color: #d1fae5; }
.rev-tile .rev-sub { margin-top: 0.125rem; color: #d1fae5; }
html.dark .rev-tile.hero-stat {
  background: linear-gradient(135deg, #065f46 0%, #064e3b 55%, #022c22 100%);
  box-shadow: inset 0 0 0 1px rgb(52 211 153 / 0.55), 0 12px 26px -14px rgb(16 185 129 / 0.6);
}
html.dark .rev-tile.hero-stat:hover { background: linear-gradient(135deg, #047857 0%, #065f46 55%, #022c22 100%); }
html.dark .rev-tile .rev-label { color: #fcd34d; }
html.dark .rev-tile .rev-value { color: #6ee7b7; }
html.dark .rev-tile .rev-cur { color: #fcd34d; }
html.dark .rev-tile .rev-sub, html.dark .rev-tile .rev-chev { color: #a7f3d0; }

/* Utilities on the home page: a row of small cards that scrolls sideways on a phone */
.dash-ut-row { scrollbar-width: none; }
.dash-ut-row::-webkit-scrollbar { display: none; }
.dash-ut { display: block; width: 12.5rem; flex-shrink: 0; border-radius: 1.1rem; padding: 0.8rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); transition: box-shadow 0.15s ease, transform 0.12s ease; }
.dash-ut:hover { box-shadow: inset 0 0 0 1px var(--color-slate-300), 0 10px 22px -18px rgb(15 23 42 / 0.45); }
.dash-ut:active { transform: scale(0.98); }
.dash-ut-off { opacity: 0.7; }
.dash-ut-bar { height: 0.375rem; overflow: hidden; border-radius: 9999px; background: var(--color-slate-100); }
.dash-ut-bar > span { display: block; height: 100%; border-radius: 9999px; background: linear-gradient(90deg, #34d399, #059669); transition: width 0.5s cubic-bezier(0.22, 1, 0.36, 1); }
.dash-ut-add { display: flex; width: 9rem; flex-direction: column; align-items: center; justify-content: center; gap: 0.4rem; color: var(--color-brand-700); background: var(--color-brand-50); box-shadow: none; border: 2px dashed var(--color-brand-200); }
.dash-ut-add:hover { box-shadow: none; border-color: var(--color-brand-400); }
.dash-ut-plus { display: flex; width: 2rem; height: 2rem; align-items: center; justify-content: center; border-radius: 9999px; color: #fff; background: linear-gradient(140deg, #2dd4bf, #0f766e); }
.dash-starter { display: flex; align-items: center; gap: 0.6rem; border-radius: 1rem; padding: 0.55rem 0.7rem 0.55rem 0.55rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); transition: box-shadow 0.15s ease, transform 0.12s ease; }
.dash-starter:hover { box-shadow: inset 0 0 0 1.5px var(--color-brand-300); }
.dash-starter:active { transform: scale(0.97); }
@media (prefers-reduced-motion: reduce) { .dash-ut-bar > span { transition: none; } }</style>