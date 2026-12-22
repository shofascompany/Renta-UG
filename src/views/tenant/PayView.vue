<script setup>
import { computed, ref, watch, onMounted, onUnmounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ArrowLeft, Phone, PhoneCall, Send, Clock, ShieldCheck, BadgeCheck, X, MessageCircle } from '@lucide/vue'
import { useTenant } from '@/composables/useTenant'
import { formatUGX, formatDate } from '@/utils/format'
import { coverage, debtSplit, isoDay } from '@/utils/rentCycle'
import { useAuthStore } from '@/stores/auth'
import { payMethod } from '@/lib/payMethods'
import { copyText } from '@/lib/clipboard'
import { scrollPageTo } from '@/lib/pageScroll'
import { whatsappDigits } from '@/lib/phone'
import { NETWORKS, NETWORK_IDS, prettyPhone, validUgPhone, sendCodeOf, canOpenUssd, dialHref, sendSteps } from '@/lib/networks'
import BaseModal from '@/components/BaseModal.vue'
import PaymentCoverage from '@/components/PaymentCoverage.vue'
import PhotoEditor from '@/components/PhotoEditor.vue'

// Tenant pays rent with mobile money, straight to the landlord's own number. Renta UG has no payment provider, so it
// cannot see the money: the tenant pays from their phone and submits it, and the landlord checks it against their own
// MTN / Airtel messages before approving (nothing is credited until then).
//   1. /tenant/pay             number, name registered to it, network, amount + where the money goes → "Pay USh … with MTN",
//                              which only opens the instructions (nothing is dialled yet)
//   2. ?step=send              instructions + the Dial button: it opens the phone app with the network's code typed in
//                              (the tenant presses call). Coming back from the network's menu opens step 3
//   3. ?step=confirm           full-page "Submit this payment?" → SUBMIT, or "Not yet" back to the instructions
//   4. Submitted: waiting for the landlord to check their messages and approve
// The PIN is typed only in the network's own menu. Renta UG cannot see the PIN or whether the money left.
// The number and name are typed by the tenant and are never checked by Renta UG (database/62).
const route = useRoute()
const router = useRouter()
const { rental, tenant, property, dues, balance } = useTenant()

const rent = computed(() => Number(property.value?.rent ?? 0))
// Rent owed from before (months in debt, utils/payState.js). A new tenant's first month is not a debt.
const pay = computed(() => (tenant.value ? rental.payStateFor(tenant.value.id) : null))
const debt = computed(() => (pay.value && pay.value.owed > 0 && (pay.value.ended || dues.value.length) ? pay.value : null))
const label = computed(() => String(route.query.label || 'Rent'))
const landlordName = computed(() => rental.owner?.full_name || 'Your landlord')
const accounts = computed(() => (tenant.value ? rental.payAccountsOf(tenant.value.landlordId) : []))
const accountFor = (id) => accounts.value.find((a) => a.network === id) ?? null
// Money already sent and waiting for the landlord: it is counted first
const waiting = computed(() =>
  tenant.value ? rental.cashForTenant(tenant.value.id).filter((c) => c.status === 'pending').reduce((s, c) => s + c.amount, 0) : 0,
)

// ── The details (kept while moving between the steps) ──
const lastMine = computed(() => (tenant.value ? rental.cashForTenant(tenant.value.id).find((c) => c.payerPhone) : null))
const phone = ref('')
const network = ref(null)
const typed = ref('')
watch(
  [tenant, lastMine],
  () => {
    if (!phone.value) phone.value = lastMine.value?.payerPhone ? prettyPhone(lastMine.value.payerPhone) : tenant.value?.phone ? prettyPhone(tenant.value.phone) : ''
  },
  { immediate: true },
)
const suggested = computed(() => Math.max(0, Math.round(Number(route.query.amount) || 0)) || balance.value || rent.value || 0)
watch(suggested, (v) => (typed.value = typed.value || (v ? String(v) : '')), { immediate: true })
// Bank: nothing is typed, the amount is what is owed (or a month's rent)
const amount = computed(() => (method.value === 'bank' ? suggested.value : Math.round(Number(String(typed.value).replace(/[^\d]/g, '')) || 0)))

// The network from the number (Uganda numbering plan: MTN 076–079, 079 since March 2025; Airtel 070, 074, 075)
const PREFIX = { mtn: ['76', '77', '78', '79'], airtel: ['70', '74', '75'] }
watch(
  [phone, accounts],
  ([v]) => {
    // The landlord has only one line: always pay to it
    if (accounts.value.length === 1) return (network.value = accounts.value[0].network)
    // Otherwise the same network as the tenant's number: MTN number → landlord's MTN line, Airtel → Airtel
    const d = String(v).replace(/\D/g, '').replace(/^256/, '').replace(/^0/, '')
    const guess = d.length >= 2 ? NETWORK_IDS.find((id) => PREFIX[id].includes(d.slice(0, 2))) : null
    if (guess && accountFor(guess)) network.value = guess
    else if (!accountFor(network.value) && accounts.value.length) network.value = accounts.value[0].network // e.g. a Lycamobile number
  },
  { immediate: true }, // the number filled in for them picks the line too
)
const account = computed(() => (network.value ? accountFor(network.value) : null))
const net = computed(() => (network.value ? NETWORKS[network.value] : null))
// The form takes the network's colours only once a full number is typed
const tint = computed(() => (mobile.value && net.value && validUgPhone(phone.value) ? { background: net.value.gradient, color: net.value.ink } : null))
// The pay button says exactly what it does: "Pay USh 300,000 with MTN"
const payLabel = computed(() => {
  if (method.value === 'bank') return amount.value >= 500 ? `Submit bank payment of ${formatUGX(amount.value)}` : 'Submit bank payment'
  return net.value && amount.value >= 500 ? `Pay ${formatUGX(amount.value)} with ${net.value.short}` : 'Pay now'
})

// ── How they pay: mobile money, bank or cash. Opens on the way they prefer (Settings → Account, database/68) ──
const auth = useAuthStore()
// The landlord's bank accounts (none, one or two; database/69): the tenant pays into any of them
const banks = computed(() => (tenant.value ? rental.bankAccountsOf(tenant.value.landlordId) : []))
// The one the tenant pays into: chosen from a drop-down when there are two
const bankId = ref('')
const bank = computed(() => banks.value.find((b) => b.id === bankId.value) ?? banks.value[0] ?? null)
// Chosen only on the profile (Settings → Account): bank, otherwise mobile money
const method = computed(() => (auth.profile?.preferred_payment === 'bank' ? 'bank' : 'mobile_money'))
const methodInfo = computed(() => payMethod(method.value))
const mobile = computed(() => method.value === 'mobile_money')
// Colours of the submit page: the network's for mobile money, bank blue for bank
const heroStyle = computed(() =>
  mobile.value && net.value ? { background: net.value.gradient, color: net.value.ink } : { background: 'linear-gradient(140deg, #0ea5e9, #0369a1)', color: '#fff' },
)
// Bank: nothing is typed; the receipt photo sent on WhatsApp is what the landlord checks
const today = isoDay(new Date())

const errors = computed(() => ({
  ...(mobile.value
    ? {
        phone: validUgPhone(phone.value) ? '' : 'Enter the Ugandan number you will pay from, for example 0772 123 456.',
        network: account.value ? '' : 'Choose the line to pay to.',
      }
    : {}),
  ...(method.value === 'bank'
    ? {
        bank: bank.value ? '' : 'Your landlord has not added a bank account.',
      }
    : {}),
  amount: amount.value >= 500 ? '' : 'Enter at least UGX 500.',
}))
const valid = computed(() => Object.values(errors.value).every((e) => !e))
const touched = ref(false)
const cover = computed(() => coverage({ tenant: tenant.value, dues: dues.value, rent: rent.value, amount: amount.value, before: waiting.value }))
// Debt days are paid first; only the rest is added to the rental time (the payment stays one payment)
const split = computed(() => debtSplit(sentCover.value ?? cover.value, tenant.value))
const dayWord = (n) => `${n} day${n === 1 ? '' : 's'}`

// ── Steps ──
const sent = ref(false)
// One payment request per run: the instructions and submit steps only open after "Pay" is tapped on the form in
// this visit. Reloading, a saved link or going back after submitting starts again from the form.
const started = ref(false)
const step = computed(() => (sent.value ? 'sent' : started.value && valid.value &&['send', 'confirm'].includes(route.query.step) ? route.query.step : 'form'))
const go = (s) => router.push({ query: { ...route.query, step: s } })
// The Send Money menu (MTN *165*1#, Airtel *185*1#). The tenant types the landlord's number and the amount there
// themselves (shown on this page), then comes back and submits.
const dial = computed(() => sendCodeOf(account.value))
// Android opens the code in the phone app; an iPhone does not let a web page do that (the code is typed by hand there)
const ussd = canOpenUssd()
const steps = computed(() =>
  account.value ? [...sendSteps(account.value, { amount: amount.value, payee: `${account.value.accountName.toUpperCase()}'s` }).slice(0, -1), 'Come back to this app: the payment opens for you to submit.'] : [],
)
// After tapping Dial, the tenant leaves for the phone app and the network's menu. When they come back to this page,
// the submit step opens by itself. (A web page cannot see the network's menu, so it cannot know whether the money
// really left.)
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
function confirmAndPay() {
  touched.value = true
  if (!valid.value || sent.value) return
  started.value = true
  // Bank: first the receipt photo goes to the landlord on WhatsApp, then the submit page opens
  if (!mobile.value) return pickReceipt()
  // Mobile money: only to the instructions. Dialling is the Dial button there.
  go('send')
}

// ── Bank: send the payment receipt photo to the landlord on WhatsApp ──
// The tenant picks the photo; the phone's share list opens with it (choose WhatsApp, then the landlord). A web page
// cannot attach a photo to one WhatsApp chat directly. Where sharing photos isn't possible, the landlord's WhatsApp
// chat opens with the message and the tenant attaches the photo there. Either way the submit page is next.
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
const receiptText = computed(
  () => `Hello ${landlordName.value}, this is my payment receipt for rent of ${formatUGX(amount.value)}, paid by bank.`,
)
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
      if (e?.name === 'AbortError') return // closed without sending: stay here
      if (e?.name !== 'NotAllowedError') return (shareError.value = 'Could not open the share list. Try again.')
      return (shareError.value = 'Tap "Send to WhatsApp" to open it.') // the phone wants one more tap
    }
  }
  // No photo sharing here: open the landlord's WhatsApp chat with the message; the photo is attached there
  window.open(`https://wa.me/${landlordWa.value || ''}?text=${encodeURIComponent(receiptText.value)}`, '_blank', 'noopener')
  toConfirm()
}
function toConfirm() {
  receiptFile.value = null
  started.value = true
  go('confirm')
}
function back() {
  if (step.value === 'form') return window.history.state?.back ? router.back() : router.push('/tenant/payments')
  router.back()
}

// ── Cancel ──
const askCancel = ref(false)
// Waiting page: Cancel withdraws the request sent to the landlord (only while they have not checked it)
const sentId = ref(null)
const askWithdraw = ref(false)
const withdrawing = ref(false)
const withdrawError = ref('')
async function withdraw() {
  withdrawError.value = ''
  withdrawing.value = true
  try {
    if (sentId.value) await rental.cancelPaymentRequest(sentId.value)
    sentId.value = null
    askWithdraw.value = false
    leave()
  } catch (e) {
    withdrawError.value = e.message
  } finally {
    withdrawing.value = false
  }
}
// Waiting page: once the landlord confirms (or rejects) the request, go to the dashboard by itself
const sentStatus = computed(() =>
  sentId.value && tenant.value ? rental.cashForTenant(tenant.value.id).find((c) => c.id === sentId.value)?.status : null,
)
watch(sentStatus, (s) => {
  if (step.value === 'sent' && s && s !== 'pending' && s !== 'cancelled') router.replace({ name: 'tenant-dashboard' })
})
// Every cancel goes back to the payment details (the form), ready for a new payment from the start
function leave() {
  askCancel.value = false
  sent.value = false
  started.value = false
  error.value = ''
  router.replace({ query: { ...route.query, step: undefined } })
  scrollPageTo({ top: 0, behavior: 'smooth' })
}

// ── SUBMIT TO LANDLORD ──
const busy = ref(false)
const error = ref('')
const sentCover = ref(null)
async function submit() {
  if (busy.value || sent.value || !started.value) return // submitted once only
  error.value = ''
  busy.value = true
  sentCover.value = { ...cover.value } // what it buys, before it joins the waiting list
  try {
    if (method.value === 'bank') {
      sentId.value = await rental.submitPayment({ amount: amount.value, paidOn: today, method: 'bank', note: `Bank payment into ${bank.value.bankName} ${bank.value.phone}: receipt photo sent to the landlord on WhatsApp` })
    } else {
      sentId.value = await rental.submitMobilePayment({ amount: amount.value, network: network.value, payerPhone: phone.value, payerName: null })
    }
    sent.value = true
    started.value = false
    scrollPageTo({ top: 0, behavior: 'smooth' })
  } catch (e) {
    error.value = e.message
    if (!mobile.value) started.value = false // bank / cash: fix the form and submit again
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
      <p v-else-if="step === 'form'" class="ml-auto text-xs font-semibold tracking-[0.12em] text-slate-400 uppercase">{{ label }}</p>
    </div>

    <!-- ── 4. Submitted ── -->
    <section v-if="step === 'sent'" class="card-in pt-4 text-center">
      <div class="review-ring mx-auto flex size-20 items-center justify-center rounded-full bg-amber-50 text-amber-600"><Clock class="size-9" /></div>
      <h1 class="mt-5 text-2xl font-bold tracking-tight text-slate-900">Sent to {{ landlordName }}</h1>
      <p class="mx-auto mt-2 max-w-sm text-[15px] leading-relaxed text-slate-600">
        Your payment of <strong class="text-slate-900">{{ formatUGX(amount) }}</strong> is waiting for approval.
      </p>
      <dl class="sheet mx-auto mt-6 max-w-sm divide-y divide-slate-100 px-4 text-left text-sm">
        <div class="flex justify-between gap-3 py-3">
          <dt class="text-slate-500">Paid to</dt>
          <dd class="text-right font-medium text-slate-900">
            <template v-if="method === 'bank'">{{ bank?.bankName }} · {{ bank?.phone }}</template>
            <template v-else>{{ net?.short }} {{ prettyPhone(account?.phone) }}</template>
          </dd>
        </div>
        <div v-if="split.debtPaid" class="flex justify-between gap-3 py-3"><dt class="text-slate-500">Debt days paid first</dt><dd class="text-right font-semibold text-slate-900">{{ dayWord(split.debtPaid) }}</dd></div>
        <div class="flex justify-between gap-3 py-3"><dt class="text-slate-500">{{ split.debtPaid ? 'Days added once approved' : 'Once approved' }}</dt><dd class="text-right font-semibold text-slate-900">+{{ dayWord(split.added) }} · to {{ formatDate((sentCover ?? cover).end) }}</dd></div>
      </dl>
      <p class="mx-auto mt-4 flex max-w-sm items-start gap-2 text-left text-sm text-slate-600"><BadgeCheck class="mt-0.5 size-4.5 shrink-0 text-brand-600" /> You get a notification when it is approved, and your rent updates everywhere.</p>
      <div class="mx-auto mt-6 grid max-w-sm gap-2.5">
        <RouterLink :to="{ name: 'tenant-dashboard' }" class="btn-primary h-12 rounded-2xl">Go to dashboard</RouterLink>
      </div>
    </section>

    <!-- ── 1. The details ── -->
    <section v-else-if="step === 'form'" key="form" class="card-in">
      <h1 class="text-2xl font-bold tracking-tight text-slate-900">Pay rent</h1>
      <p class="mt-1 text-sm text-slate-500">Enter your payment details</p>

      <!-- The rent, and what is owed only when something is -->
      <div class="rent-card mt-5 rounded-3xl p-5" :style="tint">
        <p class="text-xs font-semibold tracking-[0.14em] uppercase opacity-75">Rent</p>
        <p class="mt-1 text-[2rem] leading-tight font-bold tracking-tight tabular-nums">{{ formatUGX(rent) }} <span class="text-sm font-medium opacity-75">a month</span></p>
        <p class="mt-0.5 truncate text-sm opacity-80">{{ property?.name }}</p>
      </div>
      <div v-if="debt" class="debt-card mt-3 flex items-start gap-3 rounded-2xl p-4" role="status">
        <span class="debt-dot mt-1.5 size-2.5 shrink-0 rounded-full" aria-hidden="true" />
        <div class="min-w-0 flex-1">
          <p class="flex flex-wrap items-baseline justify-between gap-x-3 text-sm font-semibold text-red-800"><span>Unpaid rent</span><span class="text-lg font-bold tabular-nums">{{ formatUGX(debt.owed) }}</span></p>
          <p class="mt-0.5 text-xs text-red-700">{{ debt.how }}<template v-if="debt.months[0]?.from"> · since {{ formatDate(debt.months[0].from) }}</template></p>
        </div>
      </div>

      <!-- How to pay: set on the profile only (Settings → Account) -->
      <div class="method-row mt-5 flex items-center gap-3 rounded-2xl p-3">
        <span class="flex size-9 shrink-0 items-center justify-center rounded-xl bg-brand-50 text-brand-700"><component :is="methodInfo.icon" class="size-4.5" /></span>
        <p class="min-w-0 flex-1 text-sm"><span class="block text-xs text-slate-500">Paying with</span><span class="font-semibold text-slate-900">{{ methodInfo.label }}</span></p>
        <RouterLink :to="{ name: 'tenant-settings-account', hash: '#pay-method' }" class="amt-chip inline-flex items-center">Change payment method</RouterLink>
      </div>

      <div v-if="mobile && !accounts.length" class="mt-5 rounded-2xl border border-slate-200 bg-white p-4 text-sm text-slate-600">
        <p class="font-medium text-slate-900">Mobile money isn't set up yet</p>
        <p class="mt-1">{{ landlordName }} hasn't added the number they receive money on. Change your payment method to bank, or ask them to add it.</p>
      </div>
      <div v-else-if="method === 'bank' && !bank" class="mt-5 rounded-2xl border border-slate-200 bg-white p-4 text-sm text-slate-600">
        <p class="font-medium text-slate-900">Bank payment isn't set up yet</p>
        <p class="mt-1">{{ landlordName }} hasn't added a bank account. Change your payment method to mobile money, or ask them to add it.</p>
      </div>

      <form v-else class="mt-5 space-y-5" novalidate @submit.prevent="confirmAndPay">
        <div v-if="mobile">
          <label class="label" for="pay-phone">Mobile Money Number</label>
          <input id="pay-phone" v-model="phone" type="tel" class="input h-12 text-base" placeholder="+256 7XX XXX XXX" autocomplete="tel" inputmode="tel" />
          <p v-if="touched && errors.phone" class="field-error mt-1.5">{{ errors.phone }}</p>
          <!-- The line is picked automatically from the number (or the landlord's only line) -->
          <p v-else-if="account" class="mt-1.5 text-xs text-slate-500">Paying to {{ landlordName }}'s <strong class="text-slate-700">{{ net.label }}</strong> line</p>
        </div>

        <!-- Bank: the landlord's account to pay into, then what the landlord needs to find the money -->
        <template v-else-if="method === 'bank'">
          <div class="sheet p-4">
            <p class="flex items-baseline justify-between gap-3 text-sm"><span class="text-slate-500">Amount to pay</span><span class="text-lg font-bold text-slate-900 tabular-nums">{{ formatUGX(amount) }}</span></p>
            <p v-if="touched && errors.amount" class="field-error mt-1.5">There is no rent to pay right now.</p>
          </div>
          <div v-if="banks.length > 1">
            <label class="label" for="pay-bank">Bank you are paying to</label>
            <select id="pay-bank" v-model="bankId" class="input h-12 text-base">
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
        <div v-if="mobile">
          <label class="label" for="pay-amount">Amount (UGX)</label>
          <input id="pay-amount" v-model="typed" class="input h-14 text-xl font-bold tabular-nums" inputmode="numeric" autocomplete="off" data-cap="off" />
          <div v-if="(rent && amount !== rent) || (debt && amount !== balance)" class="mt-2 flex flex-wrap gap-2">
            <button v-if="rent && amount !== rent" type="button" class="amt-chip" @click="typed = String(rent)">One month · {{ formatUGX(rent) }}</button>
            <button v-if="debt && balance !== rent && amount !== balance" type="button" class="amt-chip" @click="typed = String(balance)">Everything owed · {{ formatUGX(balance) }}</button>
          </div>
          <p v-if="touched && errors.amount" class="field-error mt-1.5">{{ errors.amount }}</p>
          <!-- What this money pays for: months, days and their dates -->
          <PaymentCoverage v-if="amount >= 500 && tenant" class="mt-3" :tenant="tenant" :dues="dues" :rent="rent" :amount="amount" :before="waiting" />
        </div>

        <p v-if="!mobile && error" class="form-error" role="alert">{{ error }}</p>
        <template v-if="mobile">
          <button type="submit" class="pay-btn h-13 w-full rounded-2xl text-[15px] font-bold" :style="tint" :data-busy="busy" :disabled="busy">
            <Phone class="size-4.5" /> {{ busy ? 'Submitting…' : payLabel }}
          </button>
        </template>
        <template v-else>
          <input ref="receiptInput" type="file" accept="image/*" class="hidden" @change="onReceiptPicked" />
          <button v-if="receiptFile" type="button" class="wa-btn h-13 w-full rounded-2xl text-[15px] font-bold" @click="shareReceipt">
            <MessageCircle class="size-4.5" /> Send to WhatsApp
          </button>
          <button v-else type="submit" class="wa-btn h-13 w-full rounded-2xl text-[15px] font-bold">
            <MessageCircle class="size-4.5" /> Send payment receipt on WhatsApp
          </button>
          <p v-if="shareError" class="field-error text-center">{{ shareError }}</p>
          <p class="text-center text-xs text-slate-500">Pick a clear photo of your bank receipt and send it to {{ landlordName }}. Then come back here to submit the payment.</p>
          <PhotoEditor v-model="receiptEditor" :file="receiptPick" title="Your bank receipt" done-text="Use this photo" @done="onReceiptReady" />
        </template>
        <p v-if="mobile" class="flex items-center justify-center gap-1.5 text-xs text-slate-400"><ShieldCheck class="size-3.5" /> You enter your PIN only in the {{ net?.short ?? 'network' }} menu. Renta UG never asks for it.</p>
        <p v-else class="flex items-center justify-center gap-1.5 text-center text-xs text-slate-400"><ShieldCheck class="size-3.5 shrink-0" /> Submit only after you have paid. {{ landlordName }} checks it before it counts.</p>
      </form>
    </section>

    <!-- ── 2. Entered the PIN? Submit it to the landlord, or cancel ── -->
    <section v-else-if="step === 'send'" key="send" class="card-in mx-auto max-w-sm">
      <h1 class="text-xl font-bold tracking-tight text-slate-900">Instructions</h1>
      <ol class="sheet mt-4 space-y-3 p-4">
        <li v-for="(s, i) in steps" :key="i" class="flex gap-3 text-sm leading-relaxed text-slate-700"><span class="step-no" :class="`step-${network}`">{{ i + 1 }}</span><span class="pt-0.5">{{ s }}</span></li>
      </ol>

      <!-- DIAL: opens the phone app with the network's Send Money code typed in (the tenant presses call there),
           then they fill in the landlord's number and the amount in the menu -->
      <a :href="dialHref(dial)" @click="dialed = true" class="dial-btn mt-5 flex items-center gap-3 rounded-2xl p-3 pr-3.5" :style="{ background: net.gradient, color: net.ink }" :aria-label="`Dial ${dial}: opens your phone app with the code`" data-dial>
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

    </section>

    <!-- ── 3. SUBMIT TO LANDLORD: a full page, opened when the tenant comes back from the network's menu ── -->
    <section v-else-if="step === 'confirm' && (mobile ? account : bank)" key="confirm" class="card-in mx-auto max-w-sm">
      <div class="confirm-hero relative overflow-hidden rounded-3xl p-6 text-center" :style="heroStyle">
        <span class="confirm-ico mx-auto flex size-14 items-center justify-center rounded-2xl"><Send class="size-6" /></span>
        <p class="mt-4 text-xs font-semibold tracking-[0.14em] uppercase opacity-80">Submit this payment?</p>
        <p class="mt-1 text-[2.25rem] leading-tight font-extrabold tracking-tight tabular-nums">{{ formatUGX(amount) }}</p>
        <p class="mt-1 text-sm opacity-85">to {{ landlordName }} · {{ mobile ? net.short : bank.bankName }}</p>
      </div>

      <div v-if="split.debtPaid" class="sheet mt-4 px-4 py-1.5">
        <dl class="divide-y divide-slate-100 text-sm">
          <div class="flex justify-between gap-3 py-2.5"><dt class="text-slate-500">Debt days paid first</dt><dd class="font-medium text-slate-900">{{ dayWord(split.debtPaid) }}</dd></div>
          <div class="flex justify-between gap-3 py-2.5"><dt class="text-slate-500">Days added</dt><dd class="font-bold text-slate-900">{{ dayWord(split.added) }}</dd></div>
        </dl>
      </div>

      <p class="confirm-note mt-4 flex items-start gap-2.5 rounded-2xl p-3.5 text-sm">
        <ShieldCheck class="mt-0.5 size-4.5 shrink-0" />
        <span>{{ mobile ? 'Submit only after the money has left your phone.' : `Your receipt was sent to ${landlordName} on WhatsApp. Submit the payment so they can confirm it.` }}</span>
      </p>
      <p v-if="error" class="form-error mt-3" role="alert">{{ error }}</p>

      <button type="button" class="pay-btn mt-5 h-14 w-full rounded-2xl text-base font-bold" :style="heroStyle" :data-busy="busy" :disabled="busy" @click="submit">
        <BadgeCheck class="size-5" /> {{ busy ? 'Submitting…' : 'Yes, submit payment' }}
      </button>
      <button type="button" class="btn-secondary mt-2.5 h-12 w-full rounded-2xl" :disabled="busy" @click="router.back()">{{ mobile ? 'Not yet, back to instructions' : 'Back to the details' }}</button>
    </section>

    <!-- CANCEL PAYMENT: asks first -->
    <BaseModal v-model="askCancel" title="Cancel this payment?" center>
      <p class="text-sm leading-relaxed text-slate-600">
        Nothing is sent to {{ landlordName }}. If you <strong class="text-slate-900">already entered your PIN</strong> and {{ formatUGX(amount) }} left your phone, submit it instead: cancelling here does not return money you have sent.
      </p>
      <div class="mt-5 grid gap-2.5 sm:grid-cols-2">
        <button type="button" class="btn-secondary h-12 rounded-2xl" @click="askCancel = false">Go back</button>
        <button type="button" class="btn-danger-soft h-12 rounded-2xl" @click="leave">Yes, cancel payment</button>
      </div>
    </BaseModal>

    <!-- Waiting page: withdraw the request sent to the landlord -->
    <BaseModal v-model="askWithdraw" title="Cancel this payment request?" center>
      <p class="text-sm leading-relaxed text-slate-600">
        Your request of <strong class="text-slate-900">{{ formatUGX(amount) }}</strong> is taken back and {{ landlordName }} will not confirm it. Cancelling here does not return money you have already sent.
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
/* No colour until a number is typed; then the network's colours come from :style */
.rent-card { color: var(--color-slate-900); background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200), 0 18px 40px -30px rgb(0 0 0 / 0.35); transition: background 0.25s ease, color 0.25s ease; }
html.dark .rent-card:not([style]) { background: #000000; }
.debt-card { background: #fef2f2; box-shadow: inset 0 0 0 1px #fecaca; }
.debt-dot { background: #dc2626; box-shadow: 0 0 0 4px rgb(220 38 38 / 0.15); }
html.dark .debt-card { background: #000000; box-shadow: inset 0 0 0 1px rgb(248 113 113 / 0.35); }
.btn-danger-soft { display: inline-flex; align-items: center; justify-content: center; font-weight: 600; color: #b91c1c; background: #fef2f2; box-shadow: inset 0 0 0 1px #fecaca; }
html.dark .btn-danger-soft { color: #fca5a5; background: #000000; box-shadow: inset 0 0 0 1px rgb(248 113 113 / 0.35); }
.debt-paid { color: #065f46; background: #ecfdf5; box-shadow: inset 0 0 0 1px #a7f3d0; }
html.dark .debt-paid { color: #6ee7b7; background: #000000; box-shadow: inset 0 0 0 1px rgb(52 211 153 / 0.4); }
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
.method-row { background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
.amt-chip { height: 2.1rem; border-radius: 9999px; padding: 0 0.9rem; font-size: 0.75rem; font-weight: 600; color: var(--color-brand-700); background: var(--color-brand-50); }
.net-card { background: var(--color-white); box-shadow: inset 0 0 0 1.5px var(--color-slate-200); }
.net-card:disabled { cursor: not-allowed; opacity: 0.45; }
/* own class names: the app-wide .net-mtn / .net-airtel chips are tinted, these cards stay black until chosen */
.pick-mtn { color: #a37a00; }
.pick-airtel { color: #c40000; }
html.dark .pick-mtn:not(.net-on) { color: #ffdf6b; }
html.dark .pick-airtel:not(.net-on) { color: #ff9a9a; }
/* The pay button: the network's own colours once one is chosen */
.pay-btn { display: inline-flex; align-items: center; justify-content: center; gap: 0.5rem; color: #fff; background: #334155; box-shadow: 0 12px 26px -16px rgb(0 0 0 / 0.55); transition: transform 0.12s ease, filter 0.15s ease; }
.pay-btn:hover { filter: brightness(1.05); }
.pay-btn:active { transform: scale(0.98); }
.pick-mtn.net-on { color: #1f1a00; background: #ffcc00; box-shadow: inset 0 0 0 2px #e0a800; }
.pick-airtel.net-on { color: #fff; background: #e40000; box-shadow: inset 0 0 0 2px #9e0000; }
.net-card:not(.net-on):not(:disabled):hover { box-shadow: inset 0 0 0 1.5px var(--color-slate-400); }
.step-no { display: flex; width: 1.6rem; height: 1.6rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 9999px; font-size: 0.75rem; font-weight: 700; }
.step-mtn { color: #1f1a00; background: #ffcc00; }
.step-airtel { color: #fff; background: #e40000; }
.h-13 { height: 3.25rem; }
.pay-btn:disabled { opacity: 0.7; cursor: wait; }
/* Submit page */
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
  .card-in, .review-ring, .pin-ring { animation: none; }
}
</style>
