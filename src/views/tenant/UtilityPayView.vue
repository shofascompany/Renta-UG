<script setup>
import { computed, ref, watch, onMounted, onUnmounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ArrowLeft, Phone, PhoneCall, Send, Clock, ShieldCheck, BadgeCheck, X, MessageCircle, Smartphone, Landmark, Banknote, Check, HandCoins } from '@lucide/vue'
import { useTenant } from '@/composables/useTenant'
import { useAuthStore } from '@/stores/auth'
import { now } from '@/lib/now'
import { copyText } from '@/lib/clipboard'
import { scrollPageTo } from '@/lib/pageScroll'
import { whatsappDigits } from '@/lib/phone'
import { NETWORKS, NETWORK_IDS, prettyPhone, validUgPhone, sendCodeOf, canOpenUssd, dialHref, sendSteps } from '@/lib/networks'
import {
  utilityState, takeDays, mostToPay, daysFor, amountForDays, durationText, rangesText, rangesOf, frequencyOf, perText, fullDate,
  dayAfter, utilityPaymentLink,
} from '@/lib/utilities'
import { formatUGX } from '@/utils/format'
import BaseModal from '@/components/BaseModal.vue'
import PhotoEditor from '@/components/PhotoEditor.vue'
import EmptyState from '@/components/EmptyState.vue'
import UtilityIcon from '@/components/utilities/UtilityIcon.vue'

// Tenant pays a utility, the same way as rent (tenant/PayView.vue): straight to the landlord, who confirms it before
// it counts. Any amount: it pays for whole days of the utility (its amount is for one day, week, month…), the oldest
// days not paid first, up to a year ahead. The days are worked out from the amount and shown as it is typed.
//   1. /tenant/utilities/:id/pay   the amount, way to pay (the ones the landlord takes for this utility), the number paid from
//   2. ?step=send                  mobile money: the steps and the Dial button (coming back opens step 3)
//   3. ?step=confirm               "Submit this payment?" (bank: after the receipt photo went on WhatsApp; cash: after handing it over)
//   4. Sent: waiting for the landlord, with Cancel
const props = defineProps({ id: { type: String, required: true } })
const route = useRoute()
const router = useRouter()
const auth = useAuthStore()
const { rental, tenant } = useTenant()

const u = computed(() => rental.utilityById(props.id) ?? null)
const mine = computed(() => (u.value && tenant.value ? rental.utilityPaymentsFor(u.value.id, tenant.value.id) : []))
const state = computed(() => (u.value && tenant.value ? utilityState(u.value, tenant.value, mine.value, now.value) : null))
const most = computed(() => (u.value && tenant.value ? mostToPay(u.value, tenant.value, mine.value, now.value) : null)) // up to a year ahead
const landlordName = computed(() => rental.owner?.full_name || 'Your landlord')
const waitingAll = computed(() => (tenant.value ? (rental.utilityPaymentsByTenant.get(tenant.value.id) ?? []).filter((p) => p.status === 'pending').length : 0))
const blocked = computed(() => {
  if (!u.value || !tenant.value) return ''
  if (!u.value.active) return `${landlordName.value} has paused ${u.value.name}. There is nothing to pay.`
  if (most.value && !most.value.days) return `You have paid ${u.value.name} a year ahead. That is the most for now.`
  if (waitingAll.value >= 3) return 'You have 3 utility payments waiting for your landlord. Pay again once they are checked.'
  return ''
})

// ── The amount: typed (or one tap), and the days it pays for worked out from it ──
const amountText = ref('')
const amount = computed(() => Math.floor(Number(String(amountText.value).replace(/[^\d]/g, '')) || 0))
const asText = (n) => (n ? Number(n).toLocaleString('en-UG') : '')
const setAmount = (n) => (amountText.value = asText(n))
function onAmount(e) {
  const digits = String(e.target.value).replace(/[^\d]/g, '').replace(/^0+(?=\d)/, '').slice(0, 9)
  amountText.value = digits ? Number(digits).toLocaleString('en-UG') : ''
}
const owedNow = computed(() => state.value?.owedAmount ?? 0)
const onePeriod = computed(() => (u.value ? { amount: u.value.amount, text: durationText(frequencyOf(u.value).days, u.value) } : null))
// Filled in once, when where they stand is known: what they owe, else one period (never past a year ahead)
let picked = false
watch(
  [state, most],
  () => {
    if (!state.value || !most.value || picked) return
    const v = owedNow.value || u.value.amount
    setAmount(most.value.amount && most.value.amount < v ? most.value.amount : v)
    picked = true
  },
  { immediate: true },
)
const days = computed(() => (u.value ? daysFor(u.value, amount.value) : 0))
const take = computed(() => (u.value && tenant.value && days.value ? takeDays(u.value, tenant.value, mine.value, days.value, now.value) : null))
const dates = computed(() => (take.value ? rangesText(take.value.ranges) : '—'))
const leftover = computed(() => (u.value && days.value ? amount.value - amountForDays(u.value, days.value) : 0)) // less than a day: not counted

// ── How: the ways the landlord takes for this utility, and has set up ──
const accounts = computed(() => (tenant.value ? rental.payAccountsOf(tenant.value.landlordId) : []))
const banks = computed(() => (tenant.value ? rental.bankAccountsOf(tenant.value.landlordId) : []))
const WAYS = {
  mobile_money: { label: 'Mobile money', hint: 'MTN or Airtel', icon: Smartphone },
  bank: { label: 'Bank', hint: 'Transfer or deposit', icon: Landmark },
  cash: { label: 'Cash', hint: 'Hand it over', icon: Banknote },
}
const ways = computed(() => (u.value?.methods ?? []).filter((m) => m === 'cash' || (m === 'mobile_money' ? accounts.value.length > 0 : banks.value.length > 0)))
const method = ref('')
watch(
  ways,
  (list) => {
    if (list.includes(method.value)) return
    const pref = auth.profile?.preferred_payment
    method.value = list.includes(pref) ? pref : (list[0] ?? '')
  },
  { immediate: true },
)
const mobile = computed(() => method.value === 'mobile_money')

// Mobile money: the number they pay from picks the landlord's line on the same network
const lastPhone = computed(() => mine.value.find((p) => p.payerPhone)?.payerPhone ?? (tenant.value ? rental.cashForTenant(tenant.value.id).find((c) => c.payerPhone)?.payerPhone : null))
const phone = ref('')
watch([tenant, lastPhone], () => !phone.value && (phone.value = lastPhone.value ? prettyPhone(lastPhone.value) : tenant.value?.phone ? prettyPhone(tenant.value.phone) : ''), { immediate: true })
const network = ref(null)
const accountFor = (id) => accounts.value.find((a) => a.network === id) ?? null
const PREFIX = { mtn: ['76', '77', '78', '79'], airtel: ['70', '74', '75'] }
watch(
  [phone, accounts],
  ([v]) => {
    if (accounts.value.length === 1) return (network.value = accounts.value[0].network)
    const d = String(v).replace(/\D/g, '').replace(/^256/, '').replace(/^0/, '')
    const guess = d.length >= 2 ? NETWORK_IDS.find((id) => PREFIX[id].includes(d.slice(0, 2))) : null
    if (guess && accountFor(guess)) network.value = guess
    else if (!accountFor(network.value) && accounts.value.length) network.value = accounts.value[0].network
  },
  { immediate: true },
)
const account = computed(() => (network.value ? accountFor(network.value) : null))
const net = computed(() => (network.value ? NETWORKS[network.value] : null))
const bankId = ref('')
const bank = computed(() => banks.value.find((b) => b.id === bankId.value) ?? banks.value[0] ?? null)
const tint = computed(() => (mobile.value && net.value && validUgPhone(phone.value) ? { background: net.value.gradient, color: net.value.ink } : null))
const heroStyle = computed(() =>
  mobile.value && net.value
    ? { background: net.value.gradient, color: net.value.ink }
    : method.value === 'bank'
      ? { background: 'linear-gradient(140deg, #0ea5e9, #0369a1)', color: '#fff' }
      : { background: 'linear-gradient(140deg, #14b8a6, #0f766e 60%, #0a3b38)', color: '#fff' },
)

const amountError = computed(() => {
  if (!u.value) return ''
  if (!amount.value) return 'Enter the amount you are paying.'
  if (amount.value > 100_000_000) return 'That amount is too large.'
  if (!days.value) return `${formatUGX(amount.value)} does not pay for one day of ${u.value.name}. Enter at least ${formatUGX(amountForDays(u.value, 1))}.`
  if (take.value?.tooFar) {
    return most.value?.days
      ? `That pays up to ${fullDate(dayAfter(take.value.last))}, more than a year ahead. The most you can pay now is ${formatUGX(most.value.amount)}.`
      : `You have paid ${u.value.name} a year ahead. That is the most for now.`
  }
  return ''
})
// Over the amount on the card: how long it pays for, or why it cannot be paid
const paysLabel = computed(() => {
  if (!amount.value) return 'Enter the amount'
  if (!days.value) return 'Not enough'
  if (amountError.value) return 'Too much'
  return durationText(days.value, u.value)
})
const errors = computed(() => ({
  method: method.value ? '' : 'Choose how you pay.',
  amount: amountError.value,
  ...(mobile.value
    ? {
        phone: validUgPhone(phone.value) ? '' : 'Enter the Ugandan number you will pay from, for example 0772 123 456.',
        network: account.value ? '' : 'Choose the line to pay to.',
      }
    : {}),
  ...(method.value === 'bank' ? { bank: bank.value ? '' : 'Your landlord has not added a bank account.' } : {}),
}))
const valid = computed(() => Object.values(errors.value).every((e) => !e))
const touched = ref(false)
const payLabel = computed(() => {
  if (method.value === 'bank') return 'Send payment receipt on WhatsApp'
  if (method.value === 'cash') return `I have paid ${formatUGX(amount.value)} in cash`
  return net.value ? `Pay ${formatUGX(amount.value)} with ${net.value.short}` : 'Pay now'
})

// ── Steps (as on the rent page) ──
const sent = ref(false)
const started = ref(false)
const step = computed(() => (sent.value ? 'sent' : started.value && valid.value && ['send', 'confirm'].includes(route.query.step) ? route.query.step : 'form'))
const go = (s) => router.push({ query: { ...route.query, step: s } })
const dial = computed(() => sendCodeOf(account.value))
const ussd = canOpenUssd()
const steps = computed(() =>
  account.value ? [...sendSteps(account.value, { amount: amount.value, payee: `${account.value.accountName.toUpperCase()}'s` }).slice(0, -1), 'Come back to this app: the payment opens for you to submit.'] : [],
)
const dialed = ref(false)
function backFromDial() {
  if (document.visibilityState !== 'visible' || !dialed.value || step.value !== 'send') return
  dialed.value = false
  error.value = ''
  go('confirm')
}
onMounted(() => {
  if (route.query.step) router.replace({ query: { ...route.query, step: undefined } }) // always begin at the form
  document.addEventListener('visibilitychange', backFromDial)
  window.addEventListener('focus', backFromDial)
})
onUnmounted(() => {
  document.removeEventListener('visibilitychange', backFromDial)
  window.removeEventListener('focus', backFromDial)
})
function next() {
  touched.value = true
  if (!valid.value || sent.value || blocked.value) return
  started.value = true
  if (method.value === 'bank') return pickReceipt()
  go(mobile.value ? 'send' : 'confirm')
}

// ── Bank: the receipt photo goes to the landlord on WhatsApp, then the submit page ──
// The photo picked opens in the photo editor first: cut to the receipt, turned if need be, and checked for writing (a
// photo with no writing anywhere on it is not accepted). The receipt that comes out of it is what is sent.
const receiptInput = ref(null)
const receiptFile = ref(null)
const receiptPick = ref(null) // the photo picked, while it is in the editor
const receiptEditor = ref(false)
watch(receiptEditor, (v) => {
  if (!v) receiptPick.value = null
})
const shareError = ref('')
const receiptText = computed(() => `Hello ${landlordName.value}, this is my payment receipt for ${u.value?.name} of ${formatUGX(amount.value)} (${dates.value}), paid by bank.`)
const landlordWa = computed(() => whatsappDigits(rental.owner?.phone))
function pickReceipt() {
  shareError.value = ''
  receiptFile.value = null
  receiptInput.value?.click()
}
async function onReceiptPicked(e) {
  const file = e.target.files?.[0]
  e.target.value = ''
  if (!file) return
  receiptPick.value = file
  receiptEditor.value = true
}
async function onReceiptReady(page) {
  URL.revokeObjectURL(page.url)
  URL.revokeObjectURL(page.thumb)
  receiptFile.value = page.file
  await shareReceipt()
}
async function shareReceipt() {
  const file = receiptFile.value
  shareError.value = ''
  if (file && navigator.canShare?.({ files: [file] })) {
    try {
      await navigator.share({ files: [file], text: receiptText.value })
      return toConfirm()
    } catch (e) {
      if (e?.name === 'AbortError') return
      if (e?.name !== 'NotAllowedError') return (shareError.value = 'Could not open the share list. Try again.')
      return (shareError.value = 'Tap "Send to WhatsApp" to open it.')
    }
  }
  window.open(`https://wa.me/${landlordWa.value || ''}?text=${encodeURIComponent(receiptText.value)}`, '_blank', 'noopener')
  toConfirm()
}
function toConfirm() {
  receiptFile.value = null
  started.value = true
  go('confirm')
}
function back() {
  if (step.value === 'form') return window.history.state?.back ? router.back() : router.push(`/tenant/utilities/${props.id}`)
  router.back()
}

// ── Cancel ──
const askCancel = ref(false)
const sentId = ref(null)
const sentDates = ref('')
const sentAmount = ref(0)
const askWithdraw = ref(false)
const withdrawing = ref(false)
const withdrawError = ref('')
function leave() {
  askCancel.value = false
  sent.value = false
  started.value = false
  error.value = ''
  router.replace({ query: { ...route.query, step: undefined } })
  scrollPageTo({ top: 0, behavior: 'smooth' })
}
async function withdraw() {
  withdrawError.value = ''
  withdrawing.value = true
  try {
    if (sentId.value) await rental.cancelUtilityPayment(sentId.value)
    sentId.value = null
    askWithdraw.value = false
    leave()
  } catch (e) {
    withdrawError.value = e.message
  } finally {
    withdrawing.value = false
  }
}
// Waiting page: once the landlord checks it, its own page opens, with the receipt (or the answer)
const sentStatus = computed(() => (sentId.value ? rental.utilityPaymentIndex.get(sentId.value)?.status : null))
watch(sentStatus, (s) => {
  if (step.value === 'sent' && s && s !== 'pending' && s !== 'cancelled') router.replace(utilityPaymentLink(sentId.value, 'tenant'))
})

// ── SUBMIT TO LANDLORD ──
const busy = ref(false)
const error = ref('')
async function submit() {
  if (busy.value || sent.value || !started.value) return
  error.value = ''
  busy.value = true
  try {
    const res = await rental.submitUtilityPayment({
      utilityId: u.value.id,
      amount: amount.value,
      method: method.value,
      network: mobile.value ? network.value : null,
      payerPhone: mobile.value ? phone.value : null,
      note: method.value === 'bank' && bank.value ? `Bank payment into ${bank.value.bankName ?? 'the bank'} ${bank.value.phone}: receipt photo sent to the landlord on WhatsApp` : null,
    })
    sentId.value = res?.id ?? null
    // The days the database gave it (the same as shown, unless another payment came in first)
    sentDates.value = res?.covers?.length ? rangesText(rangesOf({ covers: res.covers })) : dates.value
    sentAmount.value = Number(res?.amount ?? amount.value)
    sent.value = true
    started.value = false
    scrollPageTo({ top: 0, behavior: 'smooth' })
  } catch (e) {
    error.value = e.message
    if (!mobile.value) started.value = false
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div class="mx-auto max-w-lg pb-16">
    <div class="mb-4 flex items-center gap-2">
      <button v-if="step === 'sent'" type="button" class="cancel-btn ml-auto flex h-11 items-center gap-1.5 rounded-2xl px-3.5 text-sm font-semibold" @click="(withdrawError = ''), (askWithdraw = true)"><X class="size-4" /> Cancel</button>
      <button v-else type="button" class="flex h-11 items-center gap-1.5 rounded-2xl bg-white pr-4 pl-3 text-sm font-semibold text-slate-700 shadow-sm ring-1 ring-slate-200 active:scale-95" @click="back">
        <ArrowLeft class="size-[1.1rem]" /> Back
      </button>
      <button v-if="step === 'send' || step === 'confirm'" type="button" class="cancel-btn ml-auto flex h-11 items-center gap-1.5 rounded-2xl px-3.5 text-sm font-semibold" @click="askCancel = true"><X class="size-4" /> Cancel</button>
      <p v-else-if="step === 'form' && u" class="ml-auto truncate text-xs font-semibold tracking-[0.12em] text-slate-400 uppercase">{{ u.name }}</p>
    </div>

    <div v-if="!u || !tenant" class="sheet">
      <EmptyState kind="missing" :title="rental.loaded ? 'This utility is not here' : 'Loading…'" :text="rental.loaded ? 'Your landlord may have removed it.' : ''" to="/tenant/utilities" :action="rental.loaded ? 'Back to utilities' : ''" />
    </div>

    <!-- ── 4. Sent ── -->
    <section v-else-if="step === 'sent'" class="card-in pt-4 text-center">
      <div class="review-ring mx-auto flex size-20 items-center justify-center rounded-full bg-amber-50 text-amber-600"><Clock class="size-9" /></div>
      <h1 class="mt-5 text-2xl font-bold tracking-tight text-slate-900">Sent to {{ landlordName }}</h1>
      <p class="mx-auto mt-2 max-w-sm text-[15px] leading-relaxed text-slate-600">
        Your payment of <strong class="text-slate-900">{{ formatUGX(sentAmount) }}</strong> for {{ u.name }} is waiting for approval.
      </p>
      <dl class="sheet mx-auto mt-6 max-w-sm divide-y divide-slate-100 px-4 text-left text-sm">
        <div class="flex justify-between gap-3 py-3"><dt class="text-slate-500">Pays for</dt><dd class="text-right font-semibold text-slate-900">{{ sentDates }}</dd></div>
        <div v-if="method === 'bank' || mobile" class="flex justify-between gap-3 py-3">
          <dt class="text-slate-500">Paid with</dt>
          <dd class="text-right font-medium text-slate-900">
            <template v-if="method === 'bank'">{{ bank?.bankName }} · {{ bank?.phone }}</template>
            <template v-else>{{ net?.short }} {{ prettyPhone(account?.phone) }}</template>
          </dd>
        </div>
      </dl>
      <p class="mx-auto mt-4 flex max-w-sm items-start gap-2 text-left text-sm text-slate-600"><BadgeCheck class="mt-0.5 size-4.5 shrink-0 text-brand-600" /> You get a notification when it is confirmed, and its receipt is on the Utilities page, under Payments.</p>
      <div class="mx-auto mt-6 grid max-w-sm gap-2.5">
        <RouterLink :to="sentId ? utilityPaymentLink(sentId, 'tenant') : { path: '/tenant/utilities', query: { tab: 'payments' } }" class="btn-primary h-12 rounded-2xl">{{ sentId ? 'See this payment' : 'See my utility payments' }}</RouterLink>
        <RouterLink to="/tenant/utilities" class="btn-secondary h-12 rounded-2xl">Back to utilities</RouterLink>
      </div>
    </section>

    <!-- ── 1. The details ── -->
    <section v-else-if="step === 'form'" key="form" class="card-in">
      <h1 class="text-2xl font-bold tracking-tight text-slate-900">Pay {{ u.name }}</h1>
      <p class="mt-1 text-sm text-slate-500">To {{ landlordName }}, who confirms it</p>

      <!-- The utility, in the network's colours once a number is typed -->
      <div class="sum-card mt-5 rounded-3xl p-5" :style="tint">
        <div class="flex items-center gap-3.5">
          <UtilityIcon :name="u.name" size="lg" />
          <div class="min-w-0 flex-1">
            <p class="truncate text-xs font-semibold tracking-[0.14em] uppercase opacity-75" data-pay-duration>{{ paysLabel }}</p>
            <p class="truncate text-[2rem] leading-tight font-bold tracking-tight tabular-nums">{{ formatUGX(amount) }}</p>
          </div>
        </div>
        <p class="mt-2 text-sm opacity-80">{{ formatUGX(u.amount) }} {{ perText(u) }} · it pays</p>
        <p class="text-sm font-bold" data-pay-dates>{{ amountError ? '—' : dates }}</p>
      </div>

      <p v-if="blocked" class="mt-5 rounded-2xl border border-slate-200 bg-white p-4 text-sm text-slate-600">{{ blocked }}</p>
      <div v-else-if="!ways.length" class="mt-5 rounded-2xl border border-slate-200 bg-white p-4 text-sm text-slate-600">
        <p class="font-medium text-slate-900">No way to pay in the app yet</p>
        <p class="mt-1">{{ landlordName }} takes {{ u.name }} by {{ u.methods.map((m) => WAYS[m].label.toLowerCase()).join(' or ') }}, but has not added where to send it. Ask them to add their {{ u.methods.includes('bank') ? 'mobile money number or bank account' : 'mobile money number' }}.</p>
      </div>

      <form v-else class="mt-5 space-y-5" novalidate @submit.prevent="next">
        <!-- The amount: the days it pays for are worked out from it -->
        <div>
          <label class="label" for="up-amount">Amount you are paying</label>
          <div class="amt-box">
            <span class="amt-cur">UGX</span>
            <input id="up-amount" :value="amountText" class="amt-in tabular-nums" inputmode="numeric" autocomplete="off" data-cap="off" placeholder="0" data-pay-amount @input="onAmount" />
          </div>
          <div class="mt-2 flex flex-wrap gap-1.5">
            <button v-if="owedNow && (!most || owedNow <= most.amount)" type="button" class="pick-chip" :class="amount === owedNow && 'pick-on'" data-pay-owed @click="setAmount(owedNow)">What I owe · {{ formatUGX(owedNow) }}</button>
            <button v-if="onePeriod && onePeriod.amount !== owedNow" type="button" class="pick-chip" :class="amount === onePeriod.amount && 'pick-on'" data-pay-period @click="setAmount(onePeriod.amount)">{{ onePeriod.text }} · {{ formatUGX(onePeriod.amount) }}</button>
          </div>
          <p v-if="(touched || amount) && errors.amount" class="field-error mt-1.5" data-pay-error>{{ errors.amount }}</p>
          <p v-else-if="leftover > 0" class="mt-1.5 text-xs text-slate-500">{{ formatUGX(leftover) }} of it is less than one day, so it does not add a day.</p>
          <p v-else-if="state?.owedDays" class="mt-1.5 text-xs text-slate-500">You owe {{ formatUGX(state.owedAmount) }} ({{ rangesText(state.owed) }}): the oldest days are paid first.</p>
          <p v-else class="mt-1.5 text-xs text-slate-500">Pay any amount: the days it pays for are worked out for you.</p>
        </div>

        <!-- How (only when the landlord takes more than one way) -->
        <div v-if="ways.length > 1">
          <p class="label">Pay with</p>
          <div class="grid gap-2" :class="ways.length === 3 ? 'grid-cols-3' : 'grid-cols-2'">
            <button v-for="w in ways" :key="w" type="button" class="way-btn" :class="method === w && 'way-on'" :aria-pressed="method === w" @click="method = w">
              <span class="way-tick"><Check class="size-3" stroke-width="3" /></span>
              <component :is="WAYS[w].icon" class="size-5" />
              <span class="text-sm font-semibold">{{ WAYS[w].label }}</span>
              <span class="text-[11px] opacity-70">{{ WAYS[w].hint }}</span>
            </button>
          </div>
        </div>
        <p v-else class="flex items-center gap-2 text-sm text-slate-600"><component :is="WAYS[method]?.icon" class="size-4 text-brand-600" /> Paying with <strong class="text-slate-900">{{ WAYS[method]?.label }}</strong></p>

        <!-- Mobile money: the number paid from -->
        <div v-if="mobile">
          <label class="label" for="up-phone">Mobile Money Number</label>
          <input id="up-phone" v-model="phone" type="tel" class="input h-12 text-base" placeholder="+256 7XX XXX XXX" autocomplete="tel" inputmode="tel" />
          <p v-if="touched && errors.phone" class="field-error mt-1.5">{{ errors.phone }}</p>
          <p v-else-if="account" class="mt-1.5 text-xs text-slate-500">Paying to {{ landlordName }}'s <strong class="text-slate-700">{{ net.label }}</strong> line</p>
        </div>

        <!-- Bank: the account to pay into -->
        <template v-else-if="method === 'bank' && bank">
          <div v-if="banks.length > 1">
            <label class="label" for="up-bank">Bank you are paying to</label>
            <select id="up-bank" v-model="bankId" class="input h-12 text-base">
              <option value="">{{ banks[0].bankName }} · ending {{ banks[0].phone.slice(-4) }}</option>
              <option v-for="b in banks.slice(1)" :key="b.id" :value="b.id">{{ b.bankName }} · ending {{ b.phone.slice(-4) }}</option>
            </select>
          </div>
          <div class="sheet p-4">
            <p class="text-xs font-semibold tracking-[0.12em] text-slate-400 uppercase">Pay into</p>
            <dl class="mt-2 space-y-1.5 text-sm">
              <div class="flex justify-between gap-3"><dt class="text-slate-500">Bank</dt><dd class="text-right font-semibold text-slate-900">{{ bank.bankName }}</dd></div>
              <div class="flex justify-between gap-3"><dt class="text-slate-500">Account name</dt><dd class="text-right font-semibold text-slate-900">{{ bank.accountName }}</dd></div>
              <div class="flex items-center justify-between gap-3">
                <dt class="text-slate-500">Account number</dt>
                <dd class="flex items-center gap-2 font-mono font-semibold text-slate-900">{{ bank.phone }}<button type="button" class="amt-chip" @click="copyText(bank.phone)">Copy</button></dd>
              </div>
            </dl>
          </div>
          <p class="-mt-2 text-xs text-slate-500">Pay first (transfer, mobile banking or a deposit at the bank), then send {{ landlordName }} the photo of your receipt.</p>
        </template>

        <!-- Cash -->
        <p v-else-if="method === 'cash'" class="flex items-start gap-2.5 rounded-2xl bg-white p-4 text-sm text-slate-600 ring-1 ring-slate-200">
          <HandCoins class="mt-0.5 size-5 shrink-0 text-brand-600" />
          <span>Hand <strong class="text-slate-900">{{ formatUGX(amount) }}</strong> to {{ landlordName }}, then submit it here so they can confirm it.</span>
        </p>

        <p v-if="error && step === 'form'" class="form-error" role="alert">{{ error }}</p>
        <template v-if="method === 'bank'">
          <input ref="receiptInput" type="file" accept="image/*" class="hidden" @change="onReceiptPicked" />
          <button v-if="receiptFile" type="button" class="wa-btn h-13 w-full rounded-2xl text-[15px] font-bold" @click="shareReceipt"><MessageCircle class="size-4.5" /> Send to WhatsApp</button>
          <button v-else type="submit" class="wa-btn h-13 w-full rounded-2xl text-[15px] font-bold"><MessageCircle class="size-4.5" /> {{ payLabel }}</button>
          <p v-if="shareError" class="field-error text-center">{{ shareError }}</p>
          <p class="text-center text-xs text-slate-500">Pick a clear photo of your bank receipt and send it to {{ landlordName }}. Then come back here to submit the payment.</p>
          <PhotoEditor v-model="receiptEditor" :file="receiptPick" title="Your bank receipt" done-text="Use this photo" @done="onReceiptReady" />
        </template>
        <button v-else type="submit" class="pay-btn h-13 w-full rounded-2xl text-[15px] font-bold" :style="tint">
          <Phone v-if="mobile" class="size-4.5" /><HandCoins v-else class="size-4.5" /> {{ payLabel }}
        </button>
        <p v-if="mobile" class="flex items-center justify-center gap-1.5 text-xs text-slate-400"><ShieldCheck class="size-3.5" /> You enter your PIN only in the {{ net?.short ?? 'network' }} menu. Renta UG never asks for it.</p>
        <p v-else class="flex items-center justify-center gap-1.5 text-center text-xs text-slate-400"><ShieldCheck class="size-3.5 shrink-0" /> Submit only after you have paid. {{ landlordName }} checks it before it counts.</p>
      </form>
    </section>

    <!-- ── 2. Mobile money: the steps and Dial ── -->
    <section v-else-if="step === 'send'" key="send" class="card-in mx-auto max-w-sm">
      <h1 class="text-xl font-bold tracking-tight text-slate-900">Instructions</h1>
      <ol class="sheet mt-4 space-y-3 p-4">
        <li v-for="(s, i) in steps" :key="i" class="flex gap-3 text-sm leading-relaxed text-slate-700"><span class="step-no" :class="`step-${network}`">{{ i + 1 }}</span><span class="pt-0.5">{{ s }}</span></li>
      </ol>
      <a :href="dialHref(dial)" class="dial-btn mt-5 flex items-center gap-3 rounded-2xl p-3 pr-3.5" :style="{ background: net.gradient, color: net.ink }" :aria-label="`Dial ${dial}: opens your phone app with the code`" @click="dialed = true">
        <span class="dial-ico flex size-11 shrink-0 items-center justify-center rounded-xl"><Phone class="size-5" /></span>
        <span class="min-w-0 flex-1">
          <span class="block text-[11px] font-semibold tracking-[0.14em] uppercase opacity-80">{{ net.short }} · opens your phone app</span>
          <span class="block font-mono text-xl font-extrabold tracking-wide">{{ dial }}</span>
        </span>
        <span class="dial-pill flex items-center gap-1.5 rounded-xl px-3.5 py-2 text-sm font-extrabold"><PhoneCall class="size-4" /> Dial</span>
      </a>
      <p v-if="ussd" class="mt-2.5 text-center text-xs text-slate-500">Your phone app opens with {{ dial }} typed in. Press call to start.</p>
      <p v-else class="mt-2.5 flex items-center justify-center gap-2 text-center text-xs text-slate-500">
        If your phone app does not open, dial {{ dial }} yourself.
        <button type="button" class="amt-chip" @click="copyText(dial)">Copy code</button>
      </p>
      <button type="button" class="btn-secondary mt-5 h-12 w-full rounded-2xl" @click="go('confirm')">I have paid: submit it</button>
    </section>

    <!-- ── 3. Submit it ── -->
    <section v-else-if="step === 'confirm'" key="confirm" class="card-in mx-auto max-w-sm">
      <div class="confirm-hero relative overflow-hidden rounded-3xl p-6 text-center" :style="heroStyle">
        <span class="confirm-ico mx-auto flex size-14 items-center justify-center rounded-2xl"><Send class="size-6" /></span>
        <p class="mt-4 text-xs font-semibold tracking-[0.14em] uppercase opacity-80">Submit this payment?</p>
        <p class="mt-1 text-[2.25rem] leading-tight font-extrabold tracking-tight tabular-nums">{{ formatUGX(amount) }}</p>
        <p class="mt-1 text-sm opacity-85">{{ u.name }} · {{ durationText(days, u) }}</p>
        <p class="mt-0.5 text-sm opacity-85">{{ dates }}</p>
        <p class="mt-0.5 text-sm opacity-85">to {{ landlordName }}<template v-if="mobile"> · {{ net?.short }}</template><template v-else-if="method === 'bank'"> · {{ bank?.bankName }}</template></p>
      </div>
      <p class="confirm-note mt-4 flex items-start gap-2.5 rounded-2xl p-3.5 text-sm">
        <ShieldCheck class="mt-0.5 size-4.5 shrink-0" />
        <span>{{ mobile ? 'Submit only after the money has left your phone.' : method === 'bank' ? `Your receipt was sent to ${landlordName} on WhatsApp. Submit the payment so they can confirm it.` : `Submit only after you have handed the money to ${landlordName}.` }}</span>
      </p>
      <p v-if="error" class="form-error mt-3" role="alert">{{ error }}</p>
      <button type="button" class="pay-btn mt-5 h-14 w-full rounded-2xl text-base font-bold" :style="heroStyle" :data-busy="busy" :disabled="busy" @click="submit">
        <BadgeCheck class="size-5" /> {{ busy ? 'Submitting…' : 'Yes, submit payment' }}
      </button>
      <button type="button" class="btn-secondary mt-2.5 h-12 w-full rounded-2xl" :disabled="busy" @click="router.back()">{{ mobile ? 'Not yet, back to instructions' : 'Back to the details' }}</button>
    </section>

    <BaseModal v-model="askCancel" title="Cancel this payment?" center>
      <p class="text-sm leading-relaxed text-slate-600">
        Nothing is sent to {{ landlordName }}. If you <strong class="text-slate-900">already paid</strong> {{ formatUGX(amount) }}, submit it instead: cancelling here does not return money you have sent.
      </p>
      <div class="mt-5 grid gap-2.5 sm:grid-cols-2">
        <button type="button" class="btn-secondary h-12 rounded-2xl" @click="askCancel = false">Go back</button>
        <button type="button" class="btn-danger-soft h-12 rounded-2xl" @click="leave">Yes, cancel payment</button>
      </div>
    </BaseModal>

    <BaseModal v-model="askWithdraw" title="Cancel this payment request?" center>
      <p class="text-sm leading-relaxed text-slate-600">
        Your payment of <strong class="text-slate-900">{{ formatUGX(sentAmount) }}</strong> for {{ u?.name }} is taken back and {{ landlordName }} will not confirm it. Cancelling here does not return money you have already sent.
      </p>
      <p v-if="withdrawError" class="form-error mt-3" role="alert">{{ withdrawError }}</p>
      <div class="mt-5 grid gap-2.5 sm:grid-cols-2">
        <button type="button" class="btn-secondary h-12 rounded-2xl" :disabled="withdrawing" @click="askWithdraw = false">Keep it</button>
        <button type="button" class="btn-danger-soft h-12 rounded-2xl" :data-busy="withdrawing" :disabled="withdrawing" @click="withdraw">{{ withdrawing ? 'Cancelling…' : 'Yes, cancel request' }}</button>
      </div>
    </BaseModal>
  </div>
</template>

<style scoped>
.sum-card { color: var(--color-slate-900); background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200), 0 18px 40px -30px rgb(0 0 0 / 0.35); transition: background 0.25s ease, color 0.25s ease; }
html.dark .sum-card:not([style]) { background: #000000; }
.amt-box { display: flex; height: 3.5rem; align-items: center; gap: 0.6rem; border-radius: 1rem; padding: 0 1rem; background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); transition: box-shadow 0.15s ease; }
.amt-box:focus-within { box-shadow: inset 0 0 0 1px var(--color-brand-500), 0 0 0 3px var(--color-brand-100); }
.amt-cur { flex-shrink: 0; font-size: 0.75rem; font-weight: 700; letter-spacing: 0.06em; color: var(--color-slate-400); }
.amt-in { min-width: 0; flex: 1; border: 0; background: transparent; font-size: 1.25rem; font-weight: 700; color: var(--color-slate-900); outline: none; box-shadow: none; }
.pick-chip { height: 2rem; border-radius: 9999px; padding: 0 0.8rem; font-size: 0.75rem; font-weight: 600; color: var(--color-slate-600); background: var(--color-slate-100); transition: background-color 0.15s ease, color 0.15s ease; }
.pick-chip:hover { background: var(--color-slate-200); }
.pick-on { color: var(--color-brand-700); background: var(--color-brand-50); box-shadow: inset 0 0 0 1px var(--color-brand-200); }
.way-btn { position: relative; display: flex; flex-direction: column; align-items: center; gap: 0.25rem; border-radius: 1rem; padding: 0.85rem 0.4rem 0.7rem; color: var(--color-slate-700); background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); transition: box-shadow 0.15s ease, background-color 0.15s ease; }
.way-on { color: var(--color-brand-800); background: var(--color-brand-50); box-shadow: inset 0 0 0 2px var(--color-brand-500); }
.way-tick { position: absolute; top: 0.4rem; right: 0.4rem; display: flex; width: 1.1rem; height: 1.1rem; align-items: center; justify-content: center; border-radius: 9999px; color: transparent; box-shadow: inset 0 0 0 1.5px var(--color-slate-300); }
.way-on .way-tick { color: #fff; background: var(--color-brand-600); box-shadow: none; }
.btn-danger-soft { display: inline-flex; align-items: center; justify-content: center; font-weight: 600; color: #b91c1c; background: #fef2f2; box-shadow: inset 0 0 0 1px #fecaca; }
html.dark .btn-danger-soft { color: #fca5a5; background: #000000; box-shadow: inset 0 0 0 1px rgb(248 113 113 / 0.35); }
.dial-btn { box-shadow: 0 14px 28px -18px rgb(0 0 0 / 0.6); transition: transform 0.12s ease, filter 0.15s ease; }
.dial-btn:hover { filter: brightness(1.05); }
.dial-btn:active { transform: scale(0.98); }
.dial-ico { background: rgb(255 255 255 / 0.28); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.35); }
.dial-pill { flex-shrink: 0; background: rgb(255 255 255 / 0.32); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.45), 0 4px 10px -6px rgb(0 0 0 / 0.4); }
.cancel-btn { color: #b91c1c; background: var(--color-white); border: 1px solid #fecaca; transition: color 0.15s ease, border-color 0.15s ease, background-color 0.15s ease; }
.cancel-btn:hover { color: #b91c1c; border-color: #fca5a5; background: #fef2f2; }
html.dark .cancel-btn:hover { color: #fca5a5; background: #000000; border-color: rgb(248 113 113 / 0.5); }
.wa-btn { display: inline-flex; align-items: center; justify-content: center; gap: 0.5rem; color: #fff; background: #25d366; box-shadow: 0 12px 26px -16px rgb(0 0 0 / 0.55); }
.wa-btn:active { transform: scale(0.98); }
.amt-chip { height: 2.1rem; border-radius: 9999px; padding: 0 0.9rem; font-size: 0.75rem; font-weight: 600; color: var(--color-brand-700); background: var(--color-brand-50); }
.pay-btn { display: inline-flex; align-items: center; justify-content: center; gap: 0.5rem; color: #fff; background: #334155; box-shadow: 0 12px 26px -16px rgb(0 0 0 / 0.55); transition: transform 0.12s ease, filter 0.15s ease; }
.pay-btn:not([style]) { background: linear-gradient(135deg, #14b8a6, #0f766e 60%, #0a3b38); }
.pay-btn:hover { filter: brightness(1.05); }
.pay-btn:active { transform: scale(0.98); }
.pay-btn:disabled { opacity: 0.7; cursor: wait; }
.step-no { display: flex; width: 1.6rem; height: 1.6rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 9999px; font-size: 0.75rem; font-weight: 700; }
.step-mtn { color: #1f1a00; background: #ffcc00; }
.step-airtel { color: #fff; background: #e40000; }
.h-13 { height: 3.25rem; }
.confirm-hero { box-shadow: 0 20px 40px -24px rgb(0 0 0 / 0.55); }
.confirm-hero::after { content: ''; position: absolute; inset: auto -30% -60% auto; width: 70%; aspect-ratio: 1; border-radius: 9999px; background: rgb(255 255 255 / 0.14); pointer-events: none; }
.confirm-ico { background: rgb(255 255 255 / 0.28); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.4); }
.confirm-note { color: #92400e; background: #fffbeb; box-shadow: inset 0 0 0 1px #fde68a; }
html.dark .confirm-note { color: #fcd34d; background: #000000; box-shadow: inset 0 0 0 1px #78350f; }
.review-ring { animation: ring 2s ease-out infinite; }
@keyframes ring { 0% { box-shadow: 0 0 0 0 rgb(245 158 11 / 0.35); } 100% { box-shadow: 0 0 0 18px rgb(245 158 11 / 0); } }
.card-in { animation: card-in 0.4s cubic-bezier(0.16, 1, 0.3, 1) backwards; }
@keyframes card-in { from { opacity: 0; transform: translateY(8px); } }
@media (prefers-reduced-motion: reduce) {
  .card-in, .review-ring { animation: none; }
}
</style>
