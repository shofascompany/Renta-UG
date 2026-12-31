<script setup>
import { computed, reactive, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import {
  Phone, Mail, DoorClosed, Wallet, CalendarClock, CalendarDays, Smartphone, UserCog, KeyRound, ReceiptText, ArrowLeft, Link2, LogOut,
  HandCoins, Trash2, FileWarning, Download, MessageCircle, Pencil, Save, X, ChevronRight, CalendarPlus,
} from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { useReceiptDownload } from '@/composables/useReceiptDownload'
import { useTenantHistory } from '@/composables/useTenantHistory'
import { formatUGX, formatDate, formatPeriod, timeLeft } from '@/utils/format'
import { rentDaysLeft, rentEnded, timeNow } from '@/lib/now'
import { anchorOf, daysBetween, monthEnd, monthsBetween, partsText } from '@/utils/rentCycle'
import { daysLeftAt, rentEnds, ugandaDay } from '@/utils/exactTime'
import { paymentSpans } from '@/utils/rentWindows'
import { cashRecordOf } from '@/utils/paymentGroups'
import { isValidPhone, samePhone, toE164, prettyPhone } from '@/lib/phone'
import { isPlaceholderEmail } from '@/lib/placeholderEmail'
import BaseModal from '@/components/BaseModal.vue'
import PhoneInput from '@/components/PhoneInput.vue'
import AppInvite from '@/components/AppInvite.vue'
import ConnectCodeModal from '@/components/ConnectCodeModal.vue'
import RecordPaymentModal from '@/components/RecordPaymentModal.vue'
import DeleteTenantModal from '@/components/DeleteTenantModal.vue'
import EndTenancyModal from '@/components/EndTenancyModal.vue'
import ChangeRoomModal from '@/components/ChangeRoomModal.vue'
import PayStatus from '@/components/PayStatus.vue'
import EmptyState from '@/components/EmptyState.vue'
import AgreementsPanel from '@/components/AgreementsPanel.vue'


// Full page about ONE tenant, every kind (with the app, not connected yet, or without a smartphone): who they are
// (details the landlord can fill in or change while the tenant does not use the app), where they live, their rental
// time and rent, and a button each for their Recent months and Payments: it opens the whole list on its own page
// (TenantHistoryView), where each month or payment opens its page (PaymentDetailView: the dates, the receipt to save
// or send on WhatsApp, Edit for a tenant without a smartphone, Reverse). Bottom tabs are hidden here (route meta
// focus); a back button returns to the list.
const props = defineProps({ id: { type: String, required: true } })
const rental = useRentalStore()
const router = useRouter()
const back = () => (window.history.state?.back ? router.back() : router.push('/landlord/tenants'))

const t = computed(() => rental.tenantById(props.id) ?? null)
const house = computed(() => t.value && rental.propertyById(t.value.propertyId))
const dues = computed(() => (t.value ? rental.duesForTenant(t.value.id) : []))
const late = computed(() => rentEnded(t.value))
const owed = computed(() => (dues.value.length || late.value ? pay.value?.owed ?? 0 : 0)) // every month in debt
const overdue = computed(() => late.value || dues.value.some((p) => p.status === 'overdue'))
const paid = computed(() => (t.value ? rental.paymentsForTenant(t.value.id).filter((p) => p.amountPaid).reduce((s, p) => s + p.amountPaid, 0) : 0))
const left = computed(() => rentDaysLeft(t.value))
// Whole months paid since they started (calendar months, database/82 and 89)
const months = computed(() => {
  if (!t.value?.leaseStart || !t.value?.leaseEnd) return null
  return Math.max(1, monthsBetween(t.value.leaseStart, t.value.leaseEnd))
})
// The current rent month (see utils/rentCycle.js)
const cycle = computed(() => (t.value ? rental.cycleFor(t.value.id) : { started: false }))
const lastPaidOn = computed(() => (t.value ? rental.lastPaidOn(t.value.id) : null))
// Exact time of that payment, from the database. Confirmed cash / mobile money is saved at 12:00 on the day paid
// (a placeholder), so the real moment is when it was reported or recorded (cash_payments.created_at) on that day.
// Older payments with only a day stay without a time.
const kampalaDay = (iso) => new Date(iso).toLocaleDateString('en-CA', { timeZone: 'Africa/Kampala' })
const lastPaidTime = computed(() => {
  if (!t.value || !lastPaidOn.value) return null
  const receipt = rental.payment_receipts
    .filter((r) => r.tenantId === t.value.id && r.receivedAt)
    .sort((a, b) => String(b.receivedAt).localeCompare(String(a.receivedAt)))[0]
  const placeholder = (iso) => { const d = new Date(iso); return d.getUTCHours() === 12 && !d.getUTCMinutes() && !d.getUTCSeconds() }
  const cash = rental.cashForTenant(t.value.id)
    .filter((c) => c.status === 'confirmed' && c.paidOn === lastPaidOn.value && c.createdAt && kampalaDay(c.createdAt) === lastPaidOn.value)[0]
  const at = cash?.createdAt ?? (receipt && !placeholder(receipt.receivedAt) ? receipt.receivedAt : null)
  return at ? new Date(at).toLocaleTimeString('en-GB', { hour: 'numeric', minute: '2-digit', hour12: true, timeZone: 'Africa/Kampala' }) : null
})
// The day their next month ends (it runs on from this one's end, a month later)
const nextEnd = computed(() => (cycle.value.started ? monthEnd(cycle.value.end, anchorOf(t.value)) : null))
const showPay = ref(false)
const deleteOpen = ref(false)
const pay = computed(() => (t.value ? rental.payStateFor(t.value.id) : null)) // Paid / Part paid / Not paid
// Not paid (with the app or without a smartphone): a "Rent not paid" notice, like a receipt, to save or send them
const { saving, saveNotice, shareNotice, unpaidNotice, canShare, windowsFor } = useReceiptDownload()
const notice = computed(() => (t.value ? unpaidNotice(t.value.id) : null))

// ── The current payment, and payments made ahead (utils/rentWindows.js paymentSpans). Money that paid two months is
//    one payment: the card shows it from the day its first month starts to the day its last month ends. A payment
//    made while days were still left gets a card of its own below, and stays there until the one before it ends;
//    then it is the current payment. The tenant is told the day it starts (database/91). ──
const spans = computed(() =>
  t.value?.leaseEnd
    ? paymentSpans(t.value, rental.receiptsByTenant.get(t.value.id) ?? [], windowsFor(t.value.id), timeNow())
    : { list: [], current: null, ahead: [] },
)
const lengthText = (parts) => {
  const text = partsText(parts)
  return text === '1 month' ? 'one full month' : text
}
// What the first card shows: the current payment (no payment bought their time, a date typed in: the rent month)
const card = computed(() => {
  const c = cycle.value
  if (!c.started) return { started: false }
  const s = spans.value.current
  if (!s) {
    return {
      started: true, ended: c.ended, left: left.value, startsOn: c.startsOn, end: c.end, paidOn: lastPaidOn.value,
      debtDays: c.debtDays, lateDays: c.lateDays, days: c.fullDays, paidDays: c.paidDays, length: 'one full month',
    }
  }
  // (the last payment ends when their rent does)
  const daysLeft = s === spans.value.list.at(-1) ? left.value : daysLeftAt(rentEnds({ ...t.value, leaseEnd: s.to }), timeNow())
  // Paid late: the debt days saved when it was confirmed (database/68), as on its receipt; otherwise from the dates
  const saved = cashRecordOf(s, rental.cashForTenant(t.value.id))?.debtDays ?? 0
  const late = s.first ? 0 : Math.min(s.days, saved > 0 ? saved : s.late)
  return {
    started: true,
    ended: daysLeft <= 0,
    left: daysLeft,
    startsOn: s.start,
    end: s.to,
    paidOn: s.paidOn,
    debtDays: daysLeft <= 0 ? c.debtDays : 0,
    lateDays: late,
    days: s.days,
    paidDays: s.days - late,
    length: lengthText(s.parts),
  }
})
const used = computed(() => {
  const c = card.value
  if (!c.started || !c.days) return 0
  return Math.min(100, Math.max(0, Math.round(((c.days - Math.max(0, c.left)) / c.days) * 100)))
})
// Paid ahead: each starts the day after the one before it ends
const ahead = computed(() => {
  const today = ugandaDay(timeNow())
  return spans.value.ahead.map((a) => {
    const n = daysBetween(today, a.start)
    return {
      ...a,
      length: lengthText(a.parts),
      startsIn: n <= 0 ? 'Starts today' : n === 1 ? 'Starts tomorrow' : `Starts in ${timeLeft(n, a.start).replace(/ left$/, '')}`,
    }
  })
})
// A tenant with a debt: "Complete payment" records what is left (prefilled)
const payAmount = ref(0)
const partMonth = computed(() => dues.value.find((p) => p.amountPaid > 0) ?? null)
const waitingFromTenant = computed(() => (t.value ? rental.cashForTenant(t.value.id).filter((c) => c.status === 'pending') : []))
function recordPay(amount = 0) {
  payAmount.value = amount
  showPay.value = true
}
const account = computed(() =>
  !t.value ? null : t.value.usesApp
    ? { text: 'Uses the Renta app', icon: Smartphone, cls: 'bg-emerald-50 text-emerald-700' }
    : t.value.managedByLandlord
      ? { text: t.value.userId ? 'Invited · not registered yet' : 'No smartphone · managed by you', icon: UserCog, cls: 'bg-slate-100 text-slate-700' }
      : { text: 'Not connected yet', icon: KeyRound, cls: 'bg-amber-50 text-amber-700' },
)
const initials = (name) => String(name ?? '').trim().split(/\s+/).filter(Boolean).map((p) => p[0]).slice(0, 2).join('').toUpperCase() || '?'
const firstName = computed(() => String(t.value?.name ?? '').trim().split(/\s+/)[0] || 'They')
const realEmail = (e) => (e && !isPlaceholderEmail(e) ? e : '')

// ── Their rent months and payments: a button each (how many, and a word on them); the lists are on their own page ──
const { rentMonths, payments } = useTenantHistory(() => props.id)
const unpaidMonths = computed(() => rentMonths.value.filter((m) => m.p.status !== 'paid').length)
const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`
const dayOf = (d) => (d ? new Date(d).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'Africa/Kampala' }) : '—')

// ── Their details: name, phone, email. The landlord fills in or changes them until the tenant uses the app (then the
//    tenant keeps their own). The number or email a login was made with stays what they sign in with. ──
const canEdit = computed(() => Boolean(t.value && !t.value.usesApp))
// Signs in with an email of their own (database/88): that email, and their number, stay as they are
const signsInWithEmail = computed(() => Boolean(t.value?.userId && realEmail(t.value.email)))
const canEditPhone = computed(() => Boolean(t.value && (!t.value.userId || (t.value.managedByLandlord && !signsInWithEmail.value))))
const canEditEmail = computed(() => Boolean(t.value && !signsInWithEmail.value))
const editDetails = ref(false)
const form = reactive({ name: '', email: '', phone: '' })
const detailError = ref('')
const detailSaving = ref(false)
function startEdit() {
  Object.assign(form, { name: t.value.name ?? '', email: realEmail(t.value.email), phone: toE164(t.value.phone) || '' })
  detailError.value = ''
  editDetails.value = true
}
// Opened with "?edit=1" (an older link to the account page of a tenant without a smartphone): the form is open
const route = useRoute()
watch(
  () => t.value?.id,
  (id) => {
    if (id && route.query.edit === '1' && canEdit.value && !editDetails.value) startEdit()
  },
  { immediate: true },
)
async function saveDetails() {
  detailError.value = ''
  const name = form.name.trim()
  const email = canEditEmail.value ? form.email.trim() : realEmail(t.value.email)
  const phone = canEditPhone.value ? toE164(form.phone) : t.value.phone
  if (name.length < 2) return (detailError.value = "Enter the tenant's name.")
  if (canEditEmail.value && email && !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(email)) return (detailError.value = 'That email address does not look right.')
  if (canEditPhone.value && form.phone && !isValidPhone(form.phone)) return (detailError.value = 'That phone number does not look right: pick the country, then type the number.')
  if (!phone && !email) return (detailError.value = 'Add their phone number or email.')
  if (canEditPhone.value && t.value.userId && !phone) return (detailError.value = 'They sign in with their phone number: keep one.')
  const clash = phone && rental.currentTenants.find((x) => x.id !== t.value.id && samePhone(x.phone, phone))
  if (clash) return (detailError.value = `${clash.name} already uses this phone number.`)
  detailSaving.value = true
  try {
    // Login made but never used: the number they sign in with changes too
    if (canEditPhone.value && t.value.userId && !samePhone(phone, t.value.phone)) await rental.changeManagedPhone(t.value.id, phone)
    // (an empty email keeps a stand-in email the database may hold for a phone login)
    await rental.updateTenantDetails(t.value.id, { name, email: email || (isPlaceholderEmail(t.value.email) ? t.value.email : ''), phone })
    editDetails.value = false
  } catch (e) {
    detailError.value = e.code === '23505' ? 'A current tenant already uses this email.' : e.message
  } finally {
    detailSaving.value = false
  }
}

// ── Connect (only while not connected): let them sign in now with their phone number or email (the first time they
//    add their details and choose a password), or, for a tenant who already has a Renta account, a connection code ──
const showCode = ref(false)
const accessOpen = ref(false)
const busy = ref(false)
const error = ref('')
const done = ref('')
const needsCode = ref(false)
const signInPreview = computed(() => (t.value?.phone ? prettyPhone(t.value.phone) || t.value.phone : realEmail(t.value?.email)))
function connect() {
  error.value = ''
  needsCode.value = false
  accessOpen.value = true
}
function useCode() {
  accessOpen.value = false
  showCode.value = true
}
async function giveAccess() {
  busy.value = true
  error.value = ''
  needsCode.value = false
  try {
    const res = await rental.giveAppAccess(t.value.id)
    accessOpen.value = false
    const how = res?.phone ? prettyPhone(res.phone) || res.phone : res?.signInWith || 'their phone number or email'
    done.value = `Connected. ${firstName.value} can now sign in with ${how}. The first time, they add their details and choose a password.`
  } catch (e) {
    error.value = e.message
    // Already has a Renta account of their own: they join with a connection code instead
    needsCode.value = /already used by another Renta account/i.test(e.message)
  } finally {
    busy.value = false
  }
}

// ── End tenancy (asks first) ──
const endOpen = ref(false)
// ── Change room: the room now, the empty room to move to, then Confirm move ──
const roomOpen = ref(false)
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

    <div v-else class="space-y-5 pb-6">      <!-- Who -->
      <div class="relative overflow-hidden rounded-3xl px-5 pt-6 pb-5 text-center text-white" style="background: linear-gradient(140deg, #14918a, #0f766e 50%, #0a3b38)">
        <div class="mx-auto flex size-16 items-center justify-center rounded-2xl bg-white/15 text-xl font-bold ring-1 ring-white/25">{{ initials(t.name) }}</div>
        <p class="mt-3 text-xl font-semibold">{{ t.name }}</p>
        <p class="mt-0.5 text-sm text-white/75">{{ rental.placeName(t.propertyId) }}</p>
        <span class="mt-3 inline-flex items-center gap-1.5 rounded-full bg-white/15 px-3 py-1 text-xs font-medium ring-1 ring-white/20">
          <component :is="account.icon" class="size-3.5" /> {{ account.text }}
        </span>
      </div>

      <!-- Money -->
      <div class="grid grid-cols-2 gap-3">
        <div class="rounded-2xl p-4" :class="pay?.key === 'paid' ? 'bg-emerald-50' : pay?.key === 'part' ? 'bg-amber-50' : 'bg-red-50'">
          <PayStatus :tenant-id="t.id" />
          <p class="mt-1.5 text-lg font-bold text-slate-900 tabular-nums">{{ pay?.key === 'paid' ? 'Nothing to pay' : formatUGX(pay?.owed ?? owed) }}</p>
          <p class="text-[11px] text-slate-500">{{ pay?.detail }}</p>
        </div>
        <div class="rounded-2xl bg-slate-50 p-4">
          <p class="text-xs font-medium text-slate-500">Paid so far</p>
          <p class="mt-1 text-lg font-bold text-slate-900 tabular-nums">{{ formatUGX(paid) }}</p>
        </div>
      </div>

      <!-- Debt: complete the payment -->
      <div v-if="owed" class="debt-card overflow-hidden rounded-3xl">
        <div class="flex items-start gap-3.5 p-4 sm:p-5">
          <span class="debt-ico flex size-11 shrink-0 items-center justify-center rounded-2xl"><HandCoins class="size-5.5" /></span>
          <div class="min-w-0 flex-1">
            <p class="text-xs font-semibold tracking-[0.12em] uppercase" :class="overdue ? 'text-red-700' : 'text-amber-700'">{{ partMonth ? 'Complete payment' : 'Unpaid rent' }}</p>
            <p class="mt-0.5 text-2xl font-bold tracking-tight text-slate-900 tabular-nums">{{ formatUGX(owed) }} <span class="text-sm font-medium text-slate-500">still owed</span></p>
            <p v-if="partMonth" class="mt-0.5 text-sm text-slate-600">
              {{ formatPeriod(partMonth.period) }}: {{ formatUGX(partMonth.amountPaid) }} of {{ formatUGX(partMonth.amount) }} paid<template v-if="partMonth.creditedDays"> ({{ partMonth.creditedDays }} day{{ partMonth.creditedDays === 1 ? '' : 's' }} covered)</template>.
            </p>
            <p class="mt-0.5 text-sm text-slate-600">{{ pay.how }}</p>
          </div>
        </div>
        <div v-if="partMonth" class="px-4 sm:px-5">
          <div class="h-2 overflow-hidden rounded-full bg-white/70"><span class="debt-fill block h-full rounded-full" :style="{ width: `${Math.round((partMonth.amountPaid / partMonth.amount) * 100)}%` }" /></div>
        </div>
        <p v-if="waitingFromTenant.length" class="mx-4 mt-3 rounded-xl bg-white/70 px-3 py-2 text-xs text-slate-700 sm:mx-5">
          {{ firstName }} says they sent {{ formatUGX(waitingFromTenant.reduce((s, c) => s + c.amount, 0)) }}.
          <RouterLink to="/landlord/payments" class="font-semibold text-brand-700 underline">Confirm it on Payments</RouterLink>
        </p>
        <div class="grid gap-2 p-4 sm:grid-cols-2 sm:p-5">
          <button type="button" class="btn-primary h-11 rounded-xl" @click="recordPay(partMonth ? partMonth.balance : owed)">
            <HandCoins class="size-4.5" /> Record {{ partMonth ? 'the rest' : 'it all' }} · {{ formatUGX(partMonth ? partMonth.balance : owed) }}
          </button>
          <button type="button" class="btn-secondary h-11 rounded-xl" @click="recordPay(0)">Another amount</button>
        </div>
      </div>

      <!-- Not paid: a notice that tells them so, the same picture as a receipt (for every tenant, app or not) -->
      <div v-if="notice" class="flex flex-col gap-3 rounded-2xl border border-red-200 bg-red-50/60 p-4 sm:flex-row sm:items-center" data-unpaid-notice>
        <div class="flex min-w-0 flex-1 items-start gap-3">
          <span class="flex size-10 shrink-0 items-center justify-center rounded-xl bg-red-100 text-red-700"><FileWarning class="size-5" /></span>
          <div class="min-w-0">
            <p class="text-sm font-semibold text-slate-900">Rent not paid notice</p>
            <p class="mt-0.5 text-xs leading-relaxed text-slate-600">
              Tells {{ firstName }} they have not paid {{ formatUGX(notice.owed) }}. Save it, or send it on WhatsApp.
            </p>
          </div>
        </div>
        <div class="flex shrink-0 gap-2">
          <button type="button" class="btn-secondary h-10 flex-1 rounded-xl px-3 text-sm sm:flex-none" :data-busy="saving === `notice-${t.id}`" :disabled="!!saving" @click="saveNotice(t.id)">
            <Download class="size-4" /> Save notice
          </button>
          <button v-if="canShare" type="button" class="btn-secondary h-10 flex-1 rounded-xl px-3 text-sm text-[#128c4a] sm:flex-none" @click="shareNotice(t.id)">
            <MessageCircle class="size-4" /> WhatsApp
          </button>
        </div>
      </div>

      <!-- The current payment (money that paid two months is one payment): starts on (the day its first month starts),
           ends on (the day its last month ends), paid on, debt days, days paid for -->
      <div class="overflow-hidden rounded-2xl border" :class="card.ended ? 'border-red-200' : 'border-slate-200'" data-current-payment>
        <div class="flex items-center justify-between gap-3 px-4 pt-4">
          <p class="flex items-center gap-2 text-sm font-medium text-slate-700"><CalendarClock class="size-4 text-slate-400" /> {{ card.ended ? 'Rent due' : 'Current payment' }}</p>
          <span class="rounded-full px-2.5 py-1 text-xs font-semibold" :class="!card.started ? 'bg-slate-100 text-slate-600' : card.ended ? 'bg-red-50 text-red-700' : card.left <= 7 ? 'bg-amber-50 text-amber-700' : 'bg-emerald-50 text-emerald-700'">
            {{ !card.started ? 'Not started' : timeLeft(card.left, card.end) }}
          </span>
        </div>

        <p v-if="!card.started" class="px-4 pt-2 pb-4 text-sm text-slate-500">Nothing paid yet. When you record their first payment, you choose the date it was paid and their first month starts that day.</p>

        <template v-else>
          <div v-if="!card.ended" class="mx-4 mt-3 h-2 overflow-hidden rounded-full bg-slate-100">
            <div class="h-full rounded-full bg-gradient-to-r from-teal-400 to-teal-700" :style="{ width: `${used}%` }" />
          </div>
          <dl class="mt-3 grid grid-cols-2 gap-px bg-slate-100 text-sm">
            <!-- The payment's dates: the day its first month starts (the day after the time before it ended) and the day
                 its last month ends -->
            <div class="bg-white p-3" data-month-starts>
              <dt class="text-xs text-slate-500">Rent starts on</dt>
              <dd class="mt-0.5 font-semibold text-slate-900">{{ formatDate(card.startsOn) }}</dd>
            </div>
            <div class="bg-white p-3">
              <dt class="text-xs text-slate-500">{{ card.ended ? 'Ended on' : 'Ends on' }}</dt>
              <dd class="mt-0.5 font-semibold" :class="card.ended ? 'text-red-600' : 'text-slate-900'">{{ formatDate(card.end) }}</dd>
            </div>
            <div class="bg-white p-3">
              <dt class="text-xs text-slate-500">Rent paid on</dt>
              <dd class="mt-0.5 font-semibold text-slate-900">{{ card.paidOn ? formatDate(card.paidOn) : '—' }}</dd>
            </div>
            <div class="bg-white p-3">
              <dt class="text-xs text-slate-500">Debt days</dt>
              <dd class="mt-0.5 font-semibold" :class="card.debtDays || card.lateDays ? 'text-red-600' : 'text-emerald-700'">
                <template v-if="card.debtDays">{{ card.debtDays }} unpaid now</template>
                <template v-else-if="card.lateDays">{{ card.lateDays }} (paid late)</template>
                <template v-else>None</template>
              </dd>
            </div>
            <div class="col-span-2 bg-white p-3">
              <dt class="text-xs text-slate-500">Days paid for</dt>
              <dd class="mt-0.5 font-semibold text-slate-900">
                {{ card.paidDays }} day{{ card.paidDays === 1 ? '' : 's' }}
                <span v-if="card.lateDays" class="block text-[11px] font-normal text-slate-500">{{ card.days }} − {{ card.lateDays }} debt days</span>
                <span v-else class="block text-[11px] font-normal text-slate-500">{{ card.length }}</span>
              </dd>
            </div>
          </dl>
          <p v-if="card.debtDays" class="bg-red-50 px-4 py-2.5 text-xs leading-relaxed text-red-800">
            {{ firstName }} owes {{ card.debtDays }} day{{ card.debtDays === 1 ? '' : 's' }}. When they pay, these days come off their next month: it still ends {{ formatDate(nextEnd) }}.
          </p>
          <p v-else class="px-4 pb-3 pt-2 text-xs text-slate-500">Renting since {{ formatDate(t.leaseStart) }} · {{ months ? `${months} month${months === 1 ? '' : 's'} paid` : '' }}</p>
        </template>
      </div>

      <!-- Paid ahead: a payment made while days were still left. It starts the day after the one before it ends; then it
           is the current payment above, and the tenant gets a notification that day (database/91). -->
      <div v-for="(a, i) in ahead" :key="a.key" class="overflow-hidden rounded-2xl border border-sky-200" data-paid-ahead>
        <div class="flex items-center justify-between gap-3 px-4 pt-4">
          <p class="flex items-center gap-2 text-sm font-medium text-slate-700"><CalendarPlus class="size-4 text-sky-600" /> {{ ahead.length > 1 ? `Paid ahead · ${i + 1} of ${ahead.length}` : 'Paid ahead' }}</p>
          <span class="rounded-full bg-sky-50 px-2.5 py-1 text-xs font-semibold text-sky-700">{{ a.startsIn }}</span>
        </div>
        <p class="px-4 pt-2 text-xs leading-relaxed text-slate-500">
          Starts when {{ i === 0 ? 'the current payment' : 'the payment before it' }} ends.<template v-if="t.usesApp"> {{ firstName }} gets a notification that day.</template>
        </p>
        <dl class="mt-3 grid grid-cols-2 gap-px bg-slate-100 text-sm">
          <div class="bg-white p-3">
            <dt class="text-xs text-slate-500">Rent starts on</dt>
            <dd class="mt-0.5 font-semibold text-slate-900">{{ formatDate(a.start) }}</dd>
          </div>
          <div class="bg-white p-3">
            <dt class="text-xs text-slate-500">Ends on</dt>
            <dd class="mt-0.5 font-semibold text-slate-900">{{ formatDate(a.to) }}</dd>
          </div>
          <div class="bg-white p-3">
            <dt class="text-xs text-slate-500">Rent paid on</dt>
            <dd class="mt-0.5 font-semibold text-slate-900">{{ a.paidOn ? formatDate(a.paidOn) : '—' }}</dd>
          </div>
          <div class="bg-white p-3">
            <dt class="text-xs text-slate-500">Days paid for</dt>
            <dd class="mt-0.5 font-semibold text-slate-900">
              {{ a.days }} day{{ a.days === 1 ? '' : 's' }}
              <span class="block text-[11px] font-normal text-slate-500">{{ a.length }}</span>
            </dd>
          </div>
        </dl>
      </div>

      <!-- Not counted yet: money they say they sent -->
      <p v-if="waitingFromTenant.length && !owed" class="rounded-xl border border-amber-200 bg-amber-50 p-3 text-sm text-amber-800">
        {{ formatUGX(waitingFromTenant.reduce((s, c) => s + c.amount, 0)) }} is waiting for you to confirm.
        <RouterLink to="/landlord/payments" class="font-semibold underline">Confirm it on Payments</RouterLink>
      </p>

      <!-- Details: fill in what is missing, or change it, while the tenant does not use the app -->
      <div class="flex items-center justify-between pt-1">
        <h2 class="text-xs font-semibold tracking-[0.12em] text-slate-500 uppercase">Details</h2>
        <button v-if="canEdit && !editDetails" type="button" class="inline-flex items-center gap-1 text-xs font-semibold text-brand-700" data-edit-details @click="startEdit"><Pencil class="size-3.5" /> Edit</button>
      </div>

      <form v-if="editDetails" class="space-y-4 rounded-2xl border border-slate-200 p-4" data-details-form @submit.prevent="saveDetails">
        <div>
          <label class="label" for="td-name">Full name</label>
          <input id="td-name" v-model="form.name" class="input" data-cap="words" required />
        </div>
        <div>
          <label class="label" for="td-phone">Phone number</label>
          <PhoneInput v-if="canEditPhone" id="td-phone" v-model="form.phone" />
          <p v-else class="text-sm text-slate-600">{{ t.phone ? prettyPhone(t.phone) || t.phone : '—' }} <span v-if="t.userId" class="text-xs text-slate-400">(stays as it is: they sign in with their email)</span></p>
        </div>
        <div>
          <label class="label" for="td-email">Email</label>
          <input v-if="canEditEmail" id="td-email" v-model="form.email" type="email" class="input" placeholder="name@example.com" data-cap="off" />
          <p v-else class="text-sm text-slate-600">{{ realEmail(t.email) }} <span class="text-xs text-slate-400">(the email they sign in with)</span></p>
        </div>
        <p class="text-xs text-slate-500">A phone number or an email is needed.</p>
        <p v-if="detailError" class="form-error" role="alert">{{ detailError }}</p>
        <div class="grid grid-cols-2 gap-2">
          <button type="button" class="btn-secondary h-11" @click="editDetails = false"><X class="size-4" /> Cancel</button>
          <button type="submit" class="btn-primary h-11" :data-busy="detailSaving" :disabled="detailSaving"><Save class="size-4" /> {{ detailSaving ? 'Saving…' : 'Save' }}</button>
        </div>
      </form>

      <dl class="divide-y divide-slate-100 text-sm">
        <div class="flex items-center gap-3 py-3">
          <Phone class="size-4 text-slate-400" /><dt class="flex-1 text-slate-500">Phone</dt>
          <dd class="flex items-center gap-3">
            <a v-if="t.phone" :href="`tel:${toE164(t.phone) || t.phone}`" class="font-medium text-brand-700">{{ prettyPhone(t.phone) || t.phone }}</a>
            <button v-else-if="canEdit" type="button" class="text-xs font-semibold text-brand-700 underline" @click="startEdit">Add</button>
            <span v-else class="text-slate-400">—</span>
          </dd>
        </div>
        <div class="flex items-center gap-3 py-3">
          <Mail class="size-4 text-slate-400" /><dt class="flex-1 text-slate-500">Email</dt>
          <dd class="min-w-0 truncate">
            <a v-if="realEmail(t.email)" :href="`mailto:${realEmail(t.email)}`" class="font-medium text-slate-900">{{ realEmail(t.email) }}</a>
            <button v-else-if="canEdit" type="button" class="text-xs font-semibold text-brand-700 underline" @click="startEdit">Add</button>
            <span v-else class="text-slate-400">—</span>
          </dd>
        </div>
        <div class="flex items-center gap-3 py-3">
          <DoorClosed class="size-4 text-slate-400" /><dt class="flex-1 text-slate-500">Lives in</dt>
          <dd class="flex items-center gap-3 text-right font-medium text-slate-900">
            {{ rental.placeName(t.propertyId) }}
            <button v-if="t.propertyId" type="button" class="text-xs font-semibold text-brand-700 underline" data-change-room @click="roomOpen = true">Change</button>
          </dd>
        </div>
        <div class="flex items-center gap-3 py-3">
          <Wallet class="size-4 text-slate-400" /><dt class="flex-1 text-slate-500">Rent</dt>
          <dd class="font-medium text-slate-900">{{ formatUGX(house?.rent) }} a month</dd>
        </div>
        <div class="flex items-center gap-3 py-3">
          <ReceiptText class="size-4 text-slate-400" /><dt class="flex-1 text-slate-500">Last paid on</dt>
          <dd class="font-medium text-slate-900">{{ lastPaidOn ? formatDate(lastPaidOn) : 'Not yet' }}<template v-if="lastPaidTime">, {{ lastPaidTime }}</template></dd>
        </div>
        <div class="flex items-center gap-3 py-3">
          <CalendarDays class="size-4 text-slate-400" /><dt class="flex-1 text-slate-500">Tenant since</dt>
          <dd class="font-medium text-slate-900">{{ formatDate(t.leaseStart ?? t.createdAt) }}</dd>
        </div>
      </dl>

      <p v-if="done && !t.usesApp" class="form-ok" role="status">{{ done }}</p>
      <p v-if="error && !accessOpen" class="form-error" role="alert">{{ error }}</p>

      <!-- App access given: the link to send, then the app icon once they have registered -->
      <AppInvite v-if="t.userId" :tenant-id="t.id" />

      <!-- Tenancy agreement, for the whole stay: their own, or the one of the property they live in (Change for them
           gives them their own) -->
      <AgreementsPanel :tenant-id="t.id" editable />

      <!-- Recent months and Payments: a button each; it opens the whole list on its own page (TenantHistoryView), where
           each month or payment opens its page (dates, receipt, WhatsApp, Edit, Reverse) -->
      <div class="grid grid-cols-2 gap-3" data-history-buttons>
        <RouterLink :to="`/landlord/tenants/${t.id}/months`" class="tv-tile group" data-recent-months>
          <span class="flex items-start justify-between gap-2">
            <span class="icon-disc disc-brand"><CalendarDays class="size-5" /></span>
            <ChevronRight class="size-4 shrink-0 text-slate-300 transition-colors group-hover:text-slate-500" />
          </span>
          <span class="mt-3 block font-semibold text-slate-900">Recent months</span>
          <span class="mt-0.5 block text-xs text-slate-500 tabular-nums">{{ rentMonths.length ? plural(rentMonths.length, 'month') : 'None yet' }}</span>
          <span v-if="rentMonths.length" class="mt-1.5 inline-block rounded-md px-1.5 py-0.5 text-[11px] font-semibold" :class="unpaidMonths ? 'bg-red-50 text-red-700' : 'bg-emerald-50 text-emerald-700'">
            {{ unpaidMonths ? `${unpaidMonths} not fully paid` : 'All paid' }}
          </span>
        </RouterLink>
        <RouterLink :to="`/landlord/tenants/${t.id}/payments`" class="tv-tile group" data-payments-list>
          <span class="flex items-start justify-between gap-2">
            <span class="icon-disc disc-emerald"><ReceiptText class="size-5" /></span>
            <ChevronRight class="size-4 shrink-0 text-slate-300 transition-colors group-hover:text-slate-500" />
          </span>
          <span class="mt-3 block font-semibold text-slate-900">Payments</span>
          <span class="mt-0.5 block text-xs text-slate-500 tabular-nums">{{ payments.length ? plural(payments.length, 'payment') : 'None yet' }}</span>
          <span v-if="payments.length" class="mt-1.5 inline-block rounded-md bg-slate-100 px-1.5 py-0.5 text-[11px] font-semibold text-slate-600 tabular-nums">Last {{ dayOf(payments[0].at) }}</span>
        </RouterLink>
      </div>

      <!-- Actions -->
      <div class="grid gap-2.5 pt-1">
        <button type="button" class="btn-primary h-12 w-full rounded-2xl text-[15px]" @click="recordPay(0)">
          <HandCoins class="size-5" /> Record payment
        </button>
        <button v-if="!t.userId" type="button" class="btn-secondary h-12 w-full rounded-2xl text-[15px]" @click="connect">
          <Link2 class="size-5" /> Connect tenant
        </button>
        <button type="button" class="btn-secondary h-12 w-full rounded-2xl border-red-200 text-[15px] text-red-600 hover:bg-red-50" @click="endOpen = true">
          <LogOut class="size-5" /> End tenancy
        </button>
        <button type="button" class="btn h-12 w-full rounded-2xl bg-red-600 text-[15px] text-white hover:bg-red-700" @click="deleteOpen = true">
          <Trash2 class="size-5" /> Delete tenant
        </button>
      </div>
    </div>

    <template v-if="t">
      <ConnectCodeModal v-if="showCode" v-model="showCode" :tenant-id="t.id" />
      <RecordPaymentModal v-model="showPay" :tenant-id="t.id" :preset-amount="payAmount" />
      <DeleteTenantModal v-model="deleteOpen" :tenant="t" @deleted="router.replace('/landlord/tenants')" @end-instead="endOpen = true" />

      <!-- Connect: their phone number or email becomes their login; the first time they sign in they add their details
           and choose a password, then their dashboard opens -->
      <BaseModal v-model="accessOpen" title="Connect tenant" width="max-w-md">
        <div class="space-y-4" data-connect-modal>
          <p class="text-sm leading-relaxed text-slate-600">
            {{ t.name || 'The tenant' }} will sign in to Renta with <strong class="text-slate-900">{{ signInPreview || 'their phone number or email' }}</strong>.
            The first time, they add their details and choose a password, then their dashboard opens. No code is needed.
          </p>
          <p v-if="!signInPreview" class="rounded-xl bg-amber-50 p-3 text-sm text-amber-800">Add their phone number or email first (Details → Edit).</p>
          <p v-if="error" class="form-error" role="alert">{{ error }}</p>
          <button v-if="!t.managedByLandlord || needsCode" type="button" class="w-full rounded-xl bg-slate-50 px-4 py-3 text-left text-sm text-slate-700 hover:bg-slate-100" data-connect-code @click="useCode">
            <span class="flex items-center gap-2 font-semibold text-slate-900"><KeyRound class="size-4 text-brand-700" /> Get a connection code instead</span>
            <span class="mt-0.5 block text-xs text-slate-500">For a tenant who already has a Renta account: they enter the code in their app.</span>
          </button>
          <div class="flex justify-end gap-2">
            <button type="button" class="btn-secondary" @click="accessOpen = false">Cancel</button>
            <button type="button" class="btn-primary" :data-busy="busy" :disabled="busy || !signInPreview" data-connect-now @click="giveAccess">{{ busy ? 'Connecting…' : 'Let them sign in now' }}</button>
          </div>
        </div>
      </BaseModal>

      <EndTenancyModal v-model="endOpen" :tenant="t" @ended="router.replace('/landlord/tenants')" @record="recordPay" />
      <ChangeRoomModal v-model="roomOpen" :tenant="t" @record="recordPay" />
    </template>
  </div>
</template>

<style scoped>
.debt-card { background: linear-gradient(160deg, var(--color-amber-50) 0%, var(--color-white) 75%); box-shadow: inset 0 0 0 1.5px #fcd34d, 0 18px 40px -30px rgb(146 64 14 / 0.6); }
.debt-ico { color: #fff; background: linear-gradient(140deg, #fbbf24, #d97706); box-shadow: 0 10px 20px -12px rgb(217 119 6 / 0.9); }
.debt-fill { background: linear-gradient(90deg, #fbbf24, #d97706); }
html.dark .debt-card { background: var(--color-white); box-shadow: inset 0 0 0 1.5px #574213; }
/* Recent months / Payments: a button that opens the list on its own page (white and slate tokens follow dark mode) */
.tv-tile { display: block; min-width: 0; padding: 1rem; border-radius: 1.25rem; border: 1px solid var(--color-slate-200); background: var(--color-white); box-shadow: 0 1px 2px rgb(15 23 42 / 0.04); transition: background-color 0.15s, transform 0.15s; }
.tv-tile:hover { background: var(--color-slate-50); }
.tv-tile:active { transform: scale(0.98); background: var(--color-slate-100); }
</style>
