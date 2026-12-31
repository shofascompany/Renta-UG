<script setup>
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import {
  Plus, ChevronRight, CheckCircle2, X, Search, HandCoins, Users, Banknote, Smartphone, Landmark, Pause,
  ImageDown, Loader2, Check, ChevronDown, Receipt, Clock, Wallet, SlidersHorizontal, Zap, CalendarRange,
} from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { useFilter } from '@/composables/useFilter'
import { useReceiptDownload } from '@/composables/useReceiptDownload'
import { searcher } from '@/lib/search'
import { flashOn } from '@/lib/flash'
import { now } from '@/lib/now'
import { prettyPhone } from '@/lib/networks'
import {
  UTILITY_SUGGESTIONS, utilityState, takeDays, mostToPay, daysFor, amountForDays, durationText, rangesText, coverText,
  frequencyOf, perText, fullDate, dayAfter, monthLong, kampalaMonth, payersText, utilityPaidWith, utilityPaymentLink,
} from '@/lib/utilities'
import { formatUGX, millionsUGX, dayOf } from '@/utils/format'
import BaseSelect from '@/components/BaseSelect.vue'
import DropMenu from '@/components/admin/DropMenu.vue'
import EmptyState from '@/components/EmptyState.vue'
import TopTabs from '@/components/utilities/TopTabs.vue'
import UtilityIcon from '@/components/utilities/UtilityIcon.vue'
import UtilityPaymentRow from '@/components/utilities/UtilityPaymentRow.vue'

// Utilities: water, electricity, garbage collection… that tenants pay on top of rent, every day, week, month… as the
// landlord set (database/79). Three pages at the top:
//   Utilities       what the landlord charges, and how each is going (tap one → its own page)
//   Record payment  tenants' payments waiting to be confirmed, and money received to record (counts at once): the
//                   utility, who paid and the amount (the days it pays for are worked out from it), then what it
//                   covers and Confirm. How it was paid and a note are not asked.
//   Records         every utility payment, by day, each with its receipt (new ones: the one-time green button)
// A payment opens on its own full page (views/UtilityPaymentView.vue). Dates are in full, with the year.
const rental = useRentalStore()
const route = useRoute()
const router = useRouter()

const TAB_KEYS = ['main', 'record', 'records']
const tab = useFilter('tab', 'main', TAB_KEYS)
watch(tab, (v) => {
  if ((route.query.tab ?? 'main') !== v) router.replace({ query: { ...route.query, tab: v === 'main' ? undefined : v } })
})
const pending = computed(() => rental.pendingUtilityPayments)
const tabs = computed(() => [
  { key: 'main', label: 'Utilities' },
  { key: 'record', label: 'Record payment', badge: pending.value.length },
  { key: 'records', label: 'Records' },
])

const month = computed(() => kampalaMonth(now.value))
const utilities = computed(() => rental.utilitiesOf())
const METHOD_ICON = { mobile_money: Smartphone, bank: Landmark, cash: Banknote }
const METHOD_WORD = { mobile_money: 'Mobile money', bank: 'Bank', cash: 'Cash' }
const tenantName = (id) => rental.tenantById(id)?.name ?? 'Former tenant'
const firstName = (id) => tenantName(id).split(' ')[0]
const whoPays = (u) => payersText(u, { rentalName: (id) => rental.rentalById(id)?.name, placeName: (id) => rental.placeName(id) })

// ── How each utility is doing this month ──
const summaries = computed(() => {
  const at = now.value
  const out = new Map()
  for (const u of utilities.value) {
    const payers = rental.payersOf(u)
    const pays = rental.utilityPaymentsByUtility.get(u.id) ?? []
    const byTenant = new Map()
    for (const p of pays) {
      if (!byTenant.has(p.tenantId)) byTenant.set(p.tenantId, [])
      byTenant.get(p.tenantId).push(p)
    }
    let paid = 0
    let waiting = 0
    let due = 0
    let owed = 0
    for (const t of payers) {
      const s = utilityState(u, t, byTenant.get(t.id) ?? [], at)
      if (s.now === 'paid') paid++
      else if (s.now === 'waiting') waiting++
      else if (s.now === 'due') due++
      owed += s.owedAmount
    }
    const confirmed = pays.filter((p) => p.status === 'confirmed')
    out.set(u.id, {
      payers: payers.length,
      paid,
      waiting,
      due,
      owed,
      monthIn: confirmed.filter((p) => String(p.paidOn).slice(0, 7) === month.value).reduce((s, p) => s + p.amount, 0),
    })
  }
  return out
})
const totals = computed(() => {
  let monthIn = 0
  let owed = 0
  for (const s of summaries.value.values()) {
    monthIn += s.monthIn
    owed += s.owed
  }
  return { monthIn, owed, on: utilities.value.filter((u) => u.active).length }
})
const pct = (n, of) => (of ? Math.round((n / of) * 100) : 0)

// ── Add: its own page (views/landlord/UtilityFormView.vue), with a starter's name filled in ──
const flash = ref('')
let flashTimer = null
function say(text) {
  flash.value = text
  clearTimeout(flashTimer)
  flashTimer = setTimeout(() => (flash.value = ''), 6000)
}
const addUtility = (name = '') => router.push({ path: '/landlord/utilities/new', query: name ? { name } : {} })
const starters = computed(() => {
  const used = new Set(utilities.value.map((u) => u.name.toLowerCase()))
  return UTILITY_SUGGESTIONS.filter((s) => !used.has(s.name.toLowerCase())).slice(0, 6)
})

// ── Record payment: money a tenant handed over or sent ──
// Only the amount is entered: it pays for whole days of the utility (its amount is for one day, week, month…), the
// oldest days not paid first, as the database works it out (public.utility_take_days).
const activeUtilities = computed(() => utilities.value.filter((u) => u.active))
const recUtility = ref(typeof route.query.utility === 'string' ? route.query.utility : '')
const recTenant = ref('')
const recAmountText = ref('')
const amountEdited = ref(false)
watch(activeUtilities, (list) => !list.some((u) => u.id === recUtility.value) && (recUtility.value = list[0]?.id ?? ''), { immediate: true })
const recU = computed(() => rental.utilityById(recUtility.value) ?? null)
const recPayers = computed(() => (recU.value ? rental.payersOf(recU.value) : []))
watch(recPayers, (list) => !list.some((t) => t.id === recTenant.value) && (recTenant.value = list.length === 1 ? list[0].id : ''), { immediate: true })
const recT = computed(() => rental.tenantById(recTenant.value) ?? null)
const recPays = computed(() => (recU.value && recT.value ? rental.utilityPaymentsFor(recU.value.id, recT.value.id) : []))
const recState = computed(() => (recU.value && recT.value ? utilityState(recU.value, recT.value, recPays.value, now.value) : null))
const recMost = computed(() => (recU.value && recT.value ? mostToPay(recU.value, recT.value, recPays.value, now.value) : null))
const money = (n) => (n ? Number(n).toLocaleString('en-UG') : '')
const recAmount = computed(() => Math.floor(Number(String(recAmountText.value).replace(/[^\d]/g, '')) || 0))
// One period of the utility ("1 month · UGX 30,000"), and what the tenant owes now
const onePeriod = computed(() => (recU.value ? { amount: recU.value.amount, text: durationText(frequencyOf(recU.value).days, recU.value) } : null))
const owedNow = computed(() => recState.value?.owedAmount ?? 0)
// Filled in until the landlord types: what they owe, else one period (never past a year ahead)
const suggestedAmount = computed(() => {
  if (!recU.value) return 0
  const v = owedNow.value || recU.value.amount
  return recMost.value && recMost.value.amount < v ? recMost.value.amount : v
})
watch(suggestedAmount, (v) => !amountEdited.value && (recAmountText.value = money(v)), { immediate: true })
function onRecAmount(e) {
  amountEdited.value = true
  const digits = String(e.target.value).replace(/[^\d]/g, '').replace(/^0+(?=\d)/, '').slice(0, 9)
  recAmountText.value = digits ? Number(digits).toLocaleString('en-UG') : ''
}
function setAmount(v) {
  amountEdited.value = true
  recAmountText.value = money(v)
}
function useSuggested() {
  amountEdited.value = false
  recAmountText.value = money(suggestedAmount.value)
}
// What the amount pays for: whole days, then which days
const recDays = computed(() => (recU.value ? daysFor(recU.value, recAmount.value) : 0))
const recTake = computed(() => (recU.value && recT.value && recDays.value ? takeDays(recU.value, recT.value, recPays.value, recDays.value, now.value) : null))
// Part of the amount that is less than a day: not counted
const recLeftover = computed(() => (recU.value && recDays.value ? recAmount.value - amountForDays(recU.value, recDays.value) : 0))
const recCheck = computed(() => {
  const u = recU.value
  if (!u || !recAmount.value) return ''
  if (recAmount.value > 100_000_000) return 'That amount is too large.'
  if (!recDays.value) return `${formatUGX(recAmount.value)} does not pay for one day of ${u.name}. Enter at least ${formatUGX(amountForDays(u, 1))}.`
  if (recTake.value?.tooFar) {
    const who = recT.value ? firstName(recT.value.id) : 'They'
    return recMost.value?.days
      ? `That pays up to ${fullDate(dayAfter(recTake.value.last))}, more than a year ahead. The most ${who} can pay now is ${formatUGX(recMost.value.amount)}.`
      : `${who} has paid ${u.name} a year ahead already.`
  }
  return ''
})
// The "It pays for" box: how long, or why it cannot be recorded
const recPaysText = computed(() => {
  if (!recAmount.value) return '—'
  if (!recDays.value) return 'Not enough'
  if (recCheck.value) return 'Too much'
  return durationText(recDays.value, recU.value)
})
const utilityOptions = computed(() => activeUtilities.value.map((u) => ({ value: u.id, label: u.name, sub: `${formatUGX(u.amount)} ${perText(u)}`, hint: frequencyOf(u).label })))
const tenantOptions = computed(() =>
  recU.value
    ? recPayers.value.map((t) => {
        const s = utilityState(recU.value, t, rental.utilityPaymentsFor(recU.value.id, t.id), now.value)
        const hint = s.owedAmount ? `Owes ${formatUGX(s.owedAmount)}` : s.now === 'paid' ? 'Paid' : s.now === 'waiting' ? 'Waiting' : ''
        return { value: t.id, label: t.name, sub: rental.placeName(t.propertyId), hint }
      })
    : [],
)
const recBusy = ref(false)
const recError = ref('')
const recDoneId = ref(null)
const recDone = computed(() => (recDoneId.value ? (rental.utilityPaymentIndex.get(recDoneId.value) ?? null) : null))
// Opened from a utility's own page (its Record a payment button: ?from=utility): once the payment is recorded, the
// landlord goes back to that page, which says so and lists it with its receipt. Going back in the history when that
// page is the one before, so Back from it does not open this form again.
const fromUtility = route.query.from === 'utility'
function backToUtility(u, text) {
  const path = `/landlord/utilities/${u.id}`
  flashOn(path, text)
  if (String(window.history.state?.back ?? '').split('?')[0] === path) router.back()
  else router.replace(path)
}
async function record() {
  recError.value = ''
  if (!recU.value) return (recError.value = 'Choose the utility.')
  if (!recT.value) return (recError.value = 'Choose the tenant who paid.')
  if (!recAmount.value) return (recError.value = 'Enter the amount paid.')
  if (recCheck.value) return (recError.value = recCheck.value)
  recBusy.value = true
  const u = recU.value
  const done = `${formatUGX(recAmount.value)} from ${tenantName(recT.value.id)} recorded for ${u.name}. They have been told, and its receipt is under Payments.`
  try {
    // No way of paying is asked: the database keeps its default, and it is never shown for a recorded payment
    const res = await rental.submitUtilityPayment({
      utilityId: u.id,
      amount: recAmount.value,
      tenantId: recT.value.id,
    })
    if (fromUtility) return backToUtility(u, done)
    recDoneId.value = res?.id ?? null
    recTenant.value = recPayers.value.length === 1 ? recPayers.value[0].id : ''
    useSuggested()
  } catch (e) {
    recError.value = e.message
  } finally {
    recBusy.value = false
  }
}

// ── Payments waiting: confirm here, or open one ──
const busyId = ref(null)
const pendError = ref('')
async function quickConfirm(p) {
  pendError.value = ''
  busyId.value = p.id
  try {
    await rental.confirmUtilityPayment(p.id)
    say(`Confirmed ${formatUGX(p.amount)} from ${tenantName(p.tenantId)} for ${p.utilityName}. They have been told.`)
  } catch (e) {
    pendError.value = e.message
  } finally {
    busyId.value = null
  }
}
// A payment's own full page; Reject opens it on "why"
const openPay = (p, reject = false) => router.push(utilityPaymentLink(p.id, 'landlord', reject ? { reject: '1' } : undefined))
// The tenant's line under a waiting payment: the days, how (mobile money or bank only) and the number it came from
const waitLine = (p) =>
  [coverText(p, true), utilityPaidWith(p), p.method === 'mobile_money' && p.payerPhone ? `from ${prettyPhone(p.payerPhone)}` : ''].filter(Boolean).join(' · ')

// ── Records ──
const query = useFilter('q', '')
const show = useFilter('show', 'all', ['all', 'confirmed', 'pending', 'other'])
const only = useFilter('u', '', (v) => /^[0-9a-f-]{36}$/i.test(v))
const SHOWS = [['all', 'All'], ['confirmed', 'Confirmed'], ['pending', 'Waiting'], ['other', 'Not counted']]
const inShow = (p, key) => key === 'all' || (key === 'other' ? p.status === 'rejected' || p.status === 'cancelled' : p.status === key)
const scoped = computed(() => {
  const hit = searcher(query.value)
  return rental.utility_payments
    .filter((p) => !only.value || p.utilityId === only.value)
    .filter((p) =>
      hit(
        p.utilityName, tenantName(p.tenantId), rental.tenantById(p.tenantId)?.phone, formatUGX(p.amount), String(p.amount),
        coverText(p, false), coverText(p, true), utilityPaidWith(p), p.payerPhone,
      ),
    )
})
const counts = computed(() => Object.fromEntries(SHOWS.map(([k]) => [k, scoped.value.filter((p) => inShow(p, k)).length])))
const dayTitle = (d) => {
  const today = dayOf(new Date())
  const yesterday = dayOf(new Date(Date.now() - 864e5))
  if (d === today) return 'Today'
  if (d === yesterday) return 'Yesterday'
  return new Date(`${d}T12:00:00`).toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' })
}
const days = computed(() => {
  const list = scoped.value.filter((p) => inShow(p, show.value)).sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)))
  const map = new Map()
  for (const p of list) {
    const d = dayOf(p.createdAt)
    if (!map.has(d)) map.set(d, { key: d, title: dayTitle(d), rows: [], total: 0 })
    const g = map.get(d)
    g.rows.push(p)
    if (p.status === 'confirmed') g.total += p.amount
  }
  return [...map.values()]
})
const onlyName = computed(() => (only.value ? (rental.utilityById(only.value)?.name ?? 'One utility') : 'All utilities'))
const usedUtilities = computed(() => {
  const ids = new Set(rental.utility_payments.map((p) => p.utilityId))
  return utilities.value.filter((u) => ids.has(u.id))
})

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
  <div class="mx-auto max-w-4xl space-y-5">
    <!-- Top navigation: the three pages of utilities -->
    <TopTabs v-model="tab" :tabs="tabs" label="Utilities pages" class="rise" />

    <div v-if="flash" class="flex items-center gap-3 rounded-2xl border border-emerald-200 bg-emerald-50 p-3.5" role="status">
      <CheckCircle2 class="size-5 shrink-0 text-emerald-600" />
      <p class="flex-1 text-sm text-emerald-800">{{ flash }}</p>
      <button class="rounded-lg p-1 text-emerald-700 hover:bg-emerald-100" aria-label="Dismiss" @click="flash = ''"><X class="size-4" /></button>
    </div>
    <p v-if="!rental.loaded" class="text-sm text-slate-500">Loading…</p>
    <p v-else-if="rental.unavailable.includes('utilities')" class="form-error">Utilities need a database update: run database/update_existing.sql in Supabase.</p>

    <Transition name="tab-swap" mode="out-in">
      <!-- ════════ Utilities ════════ -->
      <div v-if="tab === 'main'" key="main" class="space-y-6">
        <section class="page-hero rise px-4 py-5 min-[360px]:px-5 min-[360px]:py-6 sm:px-8 sm:py-7">
          <p class="text-xs font-semibold tracking-[0.14em] text-white/70 uppercase">Utilities · {{ monthLong(month) }}</p>
          <h1 class="mt-1.5 text-[1.375rem] leading-tight font-bold tracking-tight min-[360px]:text-2xl sm:text-3xl">Bills your tenants pay you</h1>
          <p class="mt-1 max-w-lg text-sm text-white/80">Set them once. Tenants pay them on top of rent, as often as you choose.</p>

          <!-- This month: three numbers side by side (one under another on the smallest phones) -->
          <div class="ut-stats mt-5" data-stats>
            <div class="hero-stat ut-stat" :title="formatUGX(totals.monthIn)">
              <p class="ut-stat-label">Collected</p>
              <p class="ut-stat-value">{{ millionsUGX(totals.monthIn) }}</p>
              <p class="ut-stat-sub">UGX this month</p>
            </div>
            <div class="hero-stat ut-stat" :title="formatUGX(totals.owed)">
              <p class="ut-stat-label">Not paid</p>
              <p class="ut-stat-value">{{ millionsUGX(totals.owed) }}</p>
              <p class="ut-stat-sub">UGX owed</p>
            </div>
            <button type="button" class="hero-stat hero-stat-link ut-stat text-left" data-stat-confirm @click="tab = 'record'">
              <span class="ut-stat-label">To confirm</span>
              <span class="ut-stat-value">{{ pending.length }}</span>
              <span class="ut-stat-sub">payment{{ pending.length === 1 ? '' : 's' }}</span>
            </button>
          </div>

          <!-- Add utility: the one way to add one -->
          <button type="button" class="add-utility mt-5 w-full" data-add-utility @click="addUtility()">
            <span class="add-ico"><Plus class="size-5" stroke-width="2.6" /></span>
            <span class="min-w-0 flex-1 truncate text-left text-[15px] font-bold">Add utility</span>
            <ChevronRight class="size-5 shrink-0 text-[#5b7a77]" />
          </button>
        </section>

        <!-- Tenants' payments waiting -->
        <button v-if="pending.length" type="button" class="wait-banner rise flex w-full items-center gap-3 rounded-2xl p-3.5 text-left" style="--d: 40ms" @click="tab = 'record'">
          <span class="icon-tile tile-amber size-10"><HandCoins class="size-5" /></span>
          <span class="min-w-0 flex-1 text-sm text-amber-900"><strong>{{ pending.length }} utility payment{{ pending.length === 1 ? '' : 's' }}</strong> waiting for you to confirm.</span>
          <ChevronRight class="size-4 shrink-0 text-amber-700" />
        </button>

        <!-- The utilities -->
        <section v-if="utilities.length" class="rise" style="--d: 80ms">
          <h2 class="section-title">Your utilities · {{ totals.on }} on</h2>
          <div class="grid gap-3 sm:grid-cols-2">
            <RouterLink v-for="u in utilities" :key="u.id" :to="`/landlord/utilities/${u.id}`" class="ut-card group" :class="!u.active && 'ut-card-off'" :data-utility="u.id">
              <div class="flex items-start gap-3.5">
                <UtilityIcon :name="u.name" size="lg" />
                <div class="min-w-0 flex-1">
                  <p class="flex items-center gap-2">
                    <span class="truncate text-base font-bold text-slate-900">{{ u.name }}</span>
                    <span v-if="!u.active" class="ut-off"><Pause class="size-3" /> Paused</span>
                  </p>
                  <p class="mt-0.5 text-sm font-semibold text-slate-700 tabular-nums">{{ formatUGX(u.amount) }} <span class="font-medium text-slate-400">{{ perText(u) }}</span></p>
                  <p class="mt-0.5 truncate text-xs text-slate-500"><Users class="mr-1 inline size-3.5 align-[-2px]" />{{ whoPays(u) }} · {{ summaries.get(u.id)?.payers ?? 0 }} pay{{ summaries.get(u.id)?.payers === 1 ? 's' : '' }}</p>
                </div>
                <ChevronRight class="mt-1 size-4 shrink-0 text-slate-300 transition group-hover:translate-x-0.5 group-hover:text-slate-500" />
              </div>

              <!-- Today: paid up / waiting / not paid -->
              <template v-if="u.active && summaries.get(u.id)?.payers">
                <div class="ut-bar mt-4" role="img" :aria-label="`${summaries.get(u.id).paid} of ${summaries.get(u.id).payers} paid up to date`">
                  <span class="ut-bar-paid" :style="{ width: `${pct(summaries.get(u.id).paid, summaries.get(u.id).payers)}%` }" />
                  <span class="ut-bar-wait" :style="{ width: `${pct(summaries.get(u.id).waiting, summaries.get(u.id).payers)}%` }" />
                </div>
                <div class="mt-2 flex items-center justify-between gap-2 text-xs">
                  <p class="text-slate-500">
                    <strong class="text-slate-900">{{ summaries.get(u.id).paid }} of {{ summaries.get(u.id).payers }}</strong> paid up to date
                    <template v-if="summaries.get(u.id).waiting"> · <span class="font-semibold text-amber-700">{{ summaries.get(u.id).waiting }} waiting</span></template>
                  </p>
                  <span class="flex shrink-0 items-center gap-1 text-slate-400" :aria-label="u.methods.map((m) => METHOD_WORD[m]).join(', ')">
                    <component :is="METHOD_ICON[m]" v-for="m in u.methods" :key="m" class="size-3.5" />
                  </span>
                </div>
              </template>
              <p v-else-if="u.active" class="mt-3 rounded-xl bg-slate-50 px-3 py-2 text-xs text-slate-500">No tenant pays it yet.</p>
              <p v-else class="mt-3 rounded-xl bg-slate-50 px-3 py-2 text-xs text-slate-500">Paused: nobody is asked to pay it.</p>
            </RouterLink>
          </div>
        </section>

        <!-- None yet: start from a suggestion -->
        <section v-else-if="rental.loaded" class="sheet rise overflow-hidden" style="--d: 80ms">
          <div class="px-5 pt-7 pb-5 text-center sm:px-8">
            <span class="icon-tile tile-sky mx-auto size-14"><Receipt class="size-7" /></span>
            <h2 class="mt-4 text-lg font-bold text-slate-900">Add the utilities your tenants pay</h2>
            <p class="mx-auto mt-1 max-w-sm text-sm text-slate-500">Each tenant then sees them in the app, pays them like rent, and gets a receipt. Tap one to start.</p>
          </div>
          <div class="grid grid-cols-2 gap-2 px-4 pb-5 sm:grid-cols-3 sm:px-6">
            <button v-for="s in starters" :key="s.name" type="button" class="starter" @click="addUtility(s.name)">
              <UtilityIcon :name="s.name" size="sm" />
              <span class="min-w-0 flex-1 truncate text-left text-sm font-semibold text-slate-800">{{ s.name }}</span>
              <Plus class="size-4 shrink-0 text-slate-400" />
            </button>
          </div>
          <div class="border-t border-slate-100 p-4 sm:px-6">
            <button type="button" class="btn-primary h-12 w-full rounded-2xl" @click="addUtility()"><Plus class="size-4" /> Add your own utility</button>
          </div>
        </section>
      </div>

      <!-- ════════ Record payment ════════ -->
      <div v-else-if="tab === 'record'" key="record" class="space-y-8">
        <!-- Tenants' payments waiting for a check -->
        <section v-if="pending.length" class="rise">
          <h2 class="section-title">Waiting for you · {{ pending.length }}</h2>
          <ul class="grid gap-2.5 lg:grid-cols-2">
            <li v-for="p in pending" :key="p.id" class="wait-card" :data-pending="p.id">
              <button type="button" class="flex w-full items-start gap-3.5 text-left" @click="openPay(p)">
                <UtilityIcon :name="p.utilityName" />
                <span class="min-w-0 flex-1">
                  <span class="block text-xl font-extrabold tracking-tight text-slate-900 tabular-nums">{{ formatUGX(p.amount) }}</span>
                  <span class="block truncate text-sm text-slate-600">by <strong class="text-slate-900">{{ tenantName(p.tenantId) }}</strong> · {{ p.utilityName }}</span>
                  <span class="mt-0.5 block text-xs text-slate-500">{{ waitLine(p) }}</span>
                </span>
                <span class="flex shrink-0 items-center gap-1 rounded-full bg-amber-100 px-2 py-0.5 text-[11px] font-semibold text-amber-800"><Clock class="size-3" /> Waiting</span>
              </button>
              <div class="mt-3 grid grid-cols-2 gap-2">
                <button type="button" class="soft-danger h-11 rounded-xl text-sm" :disabled="busyId === p.id" @click="openPay(p, true)">Reject</button>
                <button type="button" class="btn-primary h-11 rounded-xl text-sm" :data-busy="busyId === p.id" :disabled="Boolean(busyId)" @click="quickConfirm(p)">
                  <CheckCircle2 class="size-4" /> {{ busyId === p.id ? 'Confirming…' : 'Confirm' }}
                </button>
              </div>
            </li>
          </ul>
          <p v-if="pendError" class="form-error mt-2" role="alert">{{ pendError }}</p>
        </section>

        <!-- Record money received: one plain form across the page -->
        <section class="rise" style="--d: 60ms" data-record>
          <h2 class="text-lg font-bold tracking-tight text-slate-900 sm:text-xl">Record a payment</h2>
          <p class="mt-0.5 text-sm text-slate-500">Money a tenant paid you for a utility. It counts at once, and they get the receipt.</p>

          <!-- Just recorded -->
          <div v-if="recDone" class="done-card mt-4 rounded-2xl p-4" role="status" data-recorded>
            <div class="flex items-start gap-3">
              <CheckCircle2 class="mt-0.5 size-5 shrink-0 text-emerald-600" />
              <div class="min-w-0 flex-1 text-sm text-emerald-900">
                <p class="font-semibold">{{ formatUGX(recDone.amount) }} from {{ tenantName(recDone.tenantId) }} recorded</p>
                <p class="mt-0.5 text-emerald-800">{{ recDone.utilityName }} · {{ coverText(recDone) }}. They have been told, and it is in Records.</p>
              </div>
              <button type="button" class="rounded-lg p-1 text-emerald-700 hover:bg-emerald-100" aria-label="Dismiss" @click="recDoneId = null"><X class="size-4" /></button>
            </div>
            <div class="mt-3 grid grid-cols-2 gap-2">
              <RouterLink :to="utilityPaymentLink(recDone.id, 'landlord')" class="done-link" data-see-payment>See payment</RouterLink>
              <button type="button" class="dl-btn" :disabled="Boolean(saving)" data-done-receipt @click="downloadOnce(recDone)">
                <Loader2 v-if="saving === recDone.id" class="size-4 animate-spin" /><ImageDown v-else class="size-4" /> {{ saving === recDone.id ? 'Saving…' : 'Receipt' }}
              </button>
            </div>
          </div>

          <div v-if="!activeUtilities.length" class="sheet mt-4">
            <EmptyState kind="money" :title="utilities.length ? 'Every utility is paused' : 'No utilities yet'" :text="utilities.length ? 'Turn one on to record payments for it.' : 'Add a utility first, then record what tenants pay for it.'">
              <button type="button" class="btn-primary mt-5 h-11 rounded-2xl px-5" @click="utilities.length ? (tab = 'main') : addUtility()"><Plus v-if="!utilities.length" class="size-4" /> {{ utilities.length ? 'See utilities' : 'Add utility' }}</button>
            </EmptyState>
          </div>

          <form v-else class="mt-5" novalidate data-record-form @submit.prevent="record">
            <div class="grid gap-5 sm:grid-cols-2">
              <div class="min-w-0">
                <label class="label" for="rec-utility">Utility</label>
                <BaseSelect id="rec-utility" v-model="recUtility" :options="utilityOptions" :icon="Zap" placeholder="Choose the utility" />
              </div>
              <div class="min-w-0">
                <label class="label" for="rec-tenant">Paid by</label>
                <BaseSelect id="rec-tenant" v-model="recTenant" :options="tenantOptions" :icon="Users" placeholder="Choose the tenant" empty-text="No tenant pays this utility" />
                <p v-if="recState" class="mt-1.5 text-xs" :class="recState.owedDays ? 'text-amber-700' : 'text-slate-500'" data-rec-state>
                  <template v-if="recState.owedDays">Owes {{ formatUGX(recState.owedAmount) }}: {{ rangesText(recState.owed) }}</template>
                  <template v-else-if="recMost && !recMost.days">Paid a year ahead already</template>
                  <template v-else-if="recState.now === 'paid'">Paid up to {{ fullDate(dayAfter(recState.upTo)) }}</template>
                  <template v-else-if="recState.now === 'waiting'">A payment of theirs is waiting for you to confirm</template>
                  <template v-else>Pays it from {{ fullDate(recState.first) }}</template>
                </p>
              </div>
              <div class="min-w-0">
                <label class="label" for="rec-amount">Amount paid</label>
                <div class="money-box">
                  <span class="money-cur">UGX</span>
                  <input id="rec-amount" :value="recAmountText" class="money-in tabular-nums" inputmode="numeric" autocomplete="off" data-cap="off" placeholder="0" @input="onRecAmount" />
                </div>
                <div v-if="recU" class="mt-2 flex flex-wrap gap-1.5">
                  <button v-if="owedNow && (!recMost || owedNow <= recMost.amount)" type="button" class="chip" :class="recAmount === owedNow && 'chip-on'" data-amount-owed @click="setAmount(owedNow)">Owed · {{ formatUGX(owedNow) }}</button>
                  <button v-if="onePeriod && onePeriod.amount !== owedNow" type="button" class="chip" :class="recAmount === onePeriod.amount && 'chip-on'" data-amount-period @click="setAmount(onePeriod.amount)">{{ onePeriod.text }} · {{ formatUGX(onePeriod.amount) }}</button>
                </div>
              </div>
              <div class="min-w-0">
                <p id="rec-pays-label" class="label">It pays for</p>
                <div class="pays-box" :class="recCheck && 'pays-box-bad'" role="status" aria-labelledby="rec-pays-label" data-rec-pays>
                  <CalendarRange class="size-[1.1rem] shrink-0" />
                  <span class="min-w-0 flex-1 truncate font-semibold" data-rec-duration>{{ recPaysText }}</span>
                  <span v-if="recU && !recCheck && recDays" class="shrink-0 text-xs text-slate-500">{{ formatUGX(recU.amount) }} {{ perText(recU) }}</span>
                </div>
                <p v-if="recCheck" class="mt-1.5 text-xs text-red-600" data-rec-check>{{ recCheck }}</p>
                <p v-else-if="recLeftover > 0" class="mt-1.5 text-xs text-slate-500" data-rec-leftover>{{ formatUGX(recLeftover) }} of it is less than one day, so it does not add a day.</p>
                <p v-else-if="recU" class="mt-1.5 text-xs text-slate-500">Worked out from the amount: the oldest days not paid come first.</p>
              </div>
            </div>

            <!-- The total, and Confirm -->
            <div class="rec-foot mt-6">
              <dl class="rec-facts" data-rec-summary>
                <div class="flex w-full items-baseline justify-between gap-3">
                  <dt>Total</dt>
                  <dd class="tabular-nums">{{ formatUGX(recAmount) }}</dd>
                </div>
              </dl>
              <p v-if="recError" class="form-error mt-4" role="alert">{{ recError }}</p>
              <div class="mt-4 flex flex-col-reverse items-stretch gap-3 sm:flex-row sm:items-center sm:justify-between">
                <p class="text-center text-xs text-slate-400 sm:text-left">It counts at once. {{ recT ? firstName(recT.id) : 'The tenant' }} gets a notification and the receipt.</p>
                <button type="submit" class="btn-primary h-12 shrink-0 rounded-2xl px-8 text-[15px]" :data-busy="recBusy" :disabled="recBusy" data-rec-submit>
                  <CheckCircle2 class="size-5" /> {{ recBusy ? 'Recording…' : 'Confirm payment' }}
                </button>
              </div>
            </div>
          </form>
        </section>
      </div>

      <!-- ════════ Records ════════ -->
      <div v-else key="records" class="space-y-4">
        <div class="flex items-center gap-2">
          <div class="relative min-w-0 flex-1">
            <Search class="pointer-events-none absolute top-1/2 left-3.5 size-4 -translate-y-1/2 text-slate-400" />
            <input v-model="query" class="input h-11 rounded-xl bg-white pl-10" placeholder="Search tenant, utility or amount" />
          </div>
          <DropMenu label="Choose utility" title="Utility" width="w-64" trigger-class="tool-btn" :class="only && 'is-on'">
            <template #trigger>
              <SlidersHorizontal class="size-[1.1rem]" />
              <span class="hidden max-w-[9rem] truncate sm:inline">{{ onlyName }}</span>
              <ChevronDown class="hidden size-4 text-slate-400 sm:block" />
              <span v-if="only" class="tool-dot sm:hidden" />
            </template>
            <template #default="{ close }">
              <button type="button" class="menu-item" :class="!only && 'menu-item-on'" @click="only = ''; close()">
                <span class="flex-1 text-left">All utilities</span><span v-if="!only" class="menu-check"><Check class="size-3" stroke-width="3" /></span>
              </button>
              <button v-for="u in usedUtilities" :key="u.id" type="button" class="menu-item" :class="only === u.id && 'menu-item-on'" @click="only = u.id; close()">
                <UtilityIcon :name="u.name" size="sm" />
                <span class="flex-1 truncate text-left">{{ u.name }}</span><span v-if="only === u.id" class="menu-check"><Check class="size-3" stroke-width="3" /></span>
              </button>
            </template>
          </DropMenu>
        </div>

        <div class="-mx-4 flex gap-2 overflow-x-auto px-4 pb-1 sm:mx-0 sm:px-0" role="tablist" aria-label="Show">
          <button
            v-for="s in SHOWS"
            :key="s[0]"
            type="button"
            role="tab"
            :aria-selected="show === s[0]"
            class="flex h-9 shrink-0 items-center gap-1.5 rounded-full px-4 text-sm font-medium transition"
            :class="show === s[0] ? 'bg-slate-900 text-white' : 'bg-white text-slate-600 ring-1 ring-slate-200 hover:bg-slate-50'"
            @click="show = s[0]"
          >{{ s[1] }} <span class="text-xs opacity-60 tabular-nums">{{ counts[s[0]] }}</span></button>
        </div>
        <p v-if="receiptError" class="form-error" role="alert">{{ receiptError }}</p>

        <div v-for="g in days" :key="g.key" :data-day="g.key">
          <div class="mb-2 flex items-baseline justify-between gap-3 px-1">
            <h3 class="text-sm font-semibold text-slate-900">{{ g.title }}</h3>
            <p class="text-xs text-slate-500 tabular-nums"><span class="font-semibold text-slate-900">{{ formatUGX(g.total) }}</span> · {{ g.rows.length }} payment{{ g.rows.length === 1 ? '' : 's' }}</p>
          </div>
          <div class="sheet">
            <ul class="divide-y divide-slate-100">
              <UtilityPaymentRow v-for="p in g.rows" :key="p.id" :p="p" mode="records" :saving="saving" @download="downloadOnce" />
            </ul>
          </div>
        </div>

        <div v-if="!days.length" class="sheet">
          <EmptyState
            :kind="rental.utility_payments.length ? 'search' : 'money'"
            :title="rental.utility_payments.length ? 'Nothing matches' : 'No utility payments yet'"
            :text="rental.utility_payments.length ? 'Try another search or filter.' : 'Payments tenants send, and ones you record, show here with their receipts.'"
          />
        </div>
        <p v-if="days.length" class="flex items-center justify-center gap-1.5 px-2 text-center text-xs text-slate-400">
          <Wallet class="size-3.5 shrink-0" /> Receipts save to your phone or computer, like rent receipts. Tap a payment for its details.
        </p>
      </div>
    </Transition>
  </div>
</template>

<style scoped>
/* The page swaps between its three tabs with a short slide */
.tab-swap-enter-active, .tab-swap-leave-active { transition: opacity 0.2s ease, transform 0.25s cubic-bezier(0.22, 1, 0.36, 1); }
.tab-swap-enter-from { opacity: 0; transform: translateY(6px); }
.tab-swap-leave-to { opacity: 0; transform: translateY(-4px); }

/* Add utility: a big white button on the header */
.add-utility { --color-white: #fff; display: flex; height: 3.5rem; align-items: center; gap: 0.8rem; border-radius: 1.2rem; padding: 0 0.9rem 0 0.7rem; color: #0a3b38; background: #fff; box-shadow: 0 14px 28px -14px rgb(0 0 0 / 0.55); transition: transform 0.15s ease, box-shadow 0.15s ease; }
.add-utility:hover { transform: translateY(-1px); box-shadow: 0 18px 32px -14px rgb(0 0 0 / 0.6); }
.add-utility:active { transform: scale(0.98); }
.add-ico { display: flex; width: 2.25rem; height: 2.25rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 0.9rem; color: #fff; background: linear-gradient(140deg, #2dd4bf, #0f766e); box-shadow: 0 6px 14px -6px rgb(15 118 110 / 0.8); }
html.dark .add-utility { color: #fff; background: #0b0b0b; box-shadow: inset 0 0 0 1px #2e2e2e; }
html.dark .add-utility .text-\[\#5b7a77\] { color: #9a9a9a; }

/* The three numbers on the header: label, number, what it counts. Side by side; on phones under 360px wide each is a
   row (label and what it counts on the left, the number on the right), so nothing is cut off */
.ut-stats { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.5rem; }
.ut-stat { display: grid; min-width: 0; grid-template-areas: 'label' 'value' 'sub'; align-content: start; padding: 0.7rem 0.75rem; }
.ut-stat-label { grid-area: label; overflow: hidden; font-size: 0.6875rem; font-weight: 600; text-overflow: ellipsis; white-space: nowrap; color: rgb(255 255 255 / 0.75); }
.ut-stat-value { grid-area: value; margin-top: 0.15rem; overflow: hidden; font-size: 1.125rem; font-weight: 700; letter-spacing: -0.01em; text-overflow: ellipsis; white-space: nowrap; font-variant-numeric: tabular-nums; }
.ut-stat-sub { grid-area: sub; margin-top: 0.05rem; overflow: hidden; font-size: 0.6875rem; font-weight: 500; text-overflow: ellipsis; white-space: nowrap; color: rgb(255 255 255 / 0.65); }
@media (min-width: 640px) {
  .ut-stats { gap: 0.625rem; }
  .ut-stat { padding: 0.85rem 1rem; }
  .ut-stat-value { font-size: 1.375rem; }
}
@media (max-width: 359.98px) {
  .ut-stats { grid-template-columns: minmax(0, 1fr); }
  .ut-stat { grid-template-areas: 'label value' 'sub value'; grid-template-columns: minmax(0, 1fr) auto; align-items: center; column-gap: 0.75rem; padding: 0.55rem 0.8rem; }
  .ut-stat-value { margin-top: 0; text-align: right; }
}
html.dark .ut-stat-label, html.dark .ut-stat-sub { color: #9a9a9a; }

.wait-banner { background: #fffbeb; box-shadow: inset 0 0 0 1px #fde68a; }
html.dark .wait-banner { background: #000000; box-shadow: inset 0 0 0 1px #574213; }

/* A utility's card */
.ut-card { display: block; border-radius: 1.35rem; padding: 1rem 1rem 1.05rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200), 0 1px 2px rgb(15 23 42 / 0.04); transition: transform 0.15s ease, box-shadow 0.15s ease; }
.ut-card:hover { box-shadow: inset 0 0 0 1px var(--color-slate-300), 0 14px 28px -20px rgb(15 23 42 / 0.4); transform: translateY(-1px); }
.ut-card:active { transform: scale(0.99); }
.ut-card-off { opacity: 0.75; }
.ut-card-off :deep(.icon-tile) { filter: grayscale(0.85); }
.ut-off { display: inline-flex; flex-shrink: 0; align-items: center; gap: 0.2rem; border-radius: 9999px; padding: 0.1rem 0.5rem; font-size: 0.6875rem; font-weight: 600; color: var(--color-slate-600); background: var(--color-slate-100); }
.ut-bar { display: flex; height: 0.5rem; overflow: hidden; border-radius: 9999px; background: var(--color-slate-100); }
.ut-bar-paid { background: linear-gradient(90deg, #34d399, #059669); transition: width 0.5s cubic-bezier(0.22, 1, 0.36, 1); }
.ut-bar-wait { background: repeating-linear-gradient(135deg, #fbbf24 0 6px, #f59e0b 6px 12px); transition: width 0.5s cubic-bezier(0.22, 1, 0.36, 1); }
.starter { display: flex; align-items: center; gap: 0.6rem; border-radius: 1rem; padding: 0.55rem 0.7rem 0.55rem 0.55rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); transition: box-shadow 0.15s ease, transform 0.12s ease; }
.starter:hover { box-shadow: inset 0 0 0 1.5px var(--color-brand-300); }
.starter:active { transform: scale(0.97); }

/* Record payment */
.wait-card { border-radius: 1.25rem; padding: 1rem; background: var(--color-white); box-shadow: inset 0 0 0 1px #fde68a, 0 10px 24px -20px rgb(180 83 9 / 0.6); }
html.dark .wait-card { box-shadow: inset 0 0 0 1px #574213; }
.soft-danger { display: inline-flex; align-items: center; justify-content: center; font-weight: 600; color: #b91c1c; background: #fef2f2; box-shadow: inset 0 0 0 1px #fecaca; }
html.dark .soft-danger { color: #fca5a5; background: #000000; box-shadow: inset 0 0 0 1px rgb(248 113 113 / 0.35); }
.done-card { background: #ecfdf5; box-shadow: inset 0 0 0 1px #a7f3d0; }
html.dark .done-card { background: #000000; box-shadow: inset 0 0 0 1px rgb(52 211 153 / 0.4); }
.dl-btn { display: inline-flex; height: 2.75rem; align-items: center; justify-content: center; gap: 0.45rem; border-radius: 0.9rem; font-size: 0.875rem; font-weight: 600; color: #fff; background: linear-gradient(140deg, #34d399, #059669); }
.done-link { display: inline-flex; height: 2.75rem; align-items: center; justify-content: center; border-radius: 0.9rem; font-size: 0.875rem; font-weight: 600; color: var(--color-emerald-800); background: var(--color-white); box-shadow: inset 0 0 0 1px #a7f3d0; }
html.dark .done-link { color: #6ee7b7; box-shadow: inset 0 0 0 1px rgb(52 211 153 / 0.4); }

/* Record a payment: plain fields, all the same height, then what it covers, the total and Confirm */
.money-box, .pays-box { display: flex; height: 3rem; align-items: center; gap: 0.6rem; border-radius: 0.875rem; padding: 0 0.9rem; transition: box-shadow 0.15s ease; }
.money-box { background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
.money-box:focus-within { box-shadow: inset 0 0 0 1px var(--color-brand-500), 0 0 0 3px var(--color-brand-100); }
.money-cur { flex-shrink: 0; font-size: 0.75rem; font-weight: 700; letter-spacing: 0.06em; color: var(--color-slate-400); }
.money-in { min-width: 0; flex: 1; border: 0; background: transparent; font-size: 1.05rem; font-weight: 700; color: var(--color-slate-900); outline: none; box-shadow: none; }
/* What the amount pays for: worked out, not typed */
.pays-box { color: var(--color-brand-800); background: var(--color-brand-50); box-shadow: inset 0 0 0 1px var(--color-brand-100); }
.pays-box-bad { color: #b91c1c; background: #fef2f2; box-shadow: inset 0 0 0 1px #fecaca; }
html.dark .pays-box-bad { color: #fca5a5; background: #000000; box-shadow: inset 0 0 0 1px rgb(248 113 113 / 0.35); }
.chip { height: 2rem; border-radius: 9999px; padding: 0 0.8rem; font-size: 0.75rem; font-weight: 600; color: var(--color-slate-600); background: var(--color-slate-100); transition: background-color 0.15s ease, color 0.15s ease; }
.chip:hover { background: var(--color-slate-200); }
.chip-on { color: var(--color-brand-700); background: var(--color-brand-50); box-shadow: inset 0 0 0 1px var(--color-brand-200); }
.rec-foot { border-top: 1px solid var(--color-slate-200); padding-top: 1.25rem; }
.rec-facts { display: flex; flex-wrap: wrap; align-items: flex-start; justify-content: space-between; gap: 0.75rem 1.5rem; }
.rec-facts dt { font-size: 0.75rem; color: var(--color-slate-500); }
.rec-facts dd { margin-top: 0.1rem; font-size: 0.9375rem; font-weight: 600; color: var(--color-slate-900); }

/* Records toolbar (as on Payments) */
:deep(.tool-btn) { position: relative; display: inline-flex; height: 2.75rem; min-width: 2.75rem; align-items: center; justify-content: center; gap: 0.5rem; border-radius: 0.875rem; border: 1px solid var(--color-slate-200); background: var(--color-white); padding: 0 0.85rem; font-size: 0.875rem; font-weight: 500; color: var(--color-slate-700); }
:deep(.tool-btn:hover) { background: var(--color-slate-50); }
.is-on :deep(.tool-btn) { border-color: var(--color-brand-200); color: var(--color-brand-700); }
.tool-dot { position: absolute; top: 0.45rem; right: 0.45rem; width: 0.5rem; height: 0.5rem; border-radius: 9999px; background: var(--color-brand-600); box-shadow: 0 0 0 2px var(--color-white); }
@media (prefers-reduced-motion: reduce) {
  .tab-swap-enter-active, .tab-swap-leave-active, .ut-bar-paid, .ut-bar-wait { transition: none; }
}
</style>
