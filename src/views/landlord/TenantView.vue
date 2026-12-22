<script setup>
import { computed, ref } from 'vue'
import { useRouter } from 'vue-router'
import {
  Phone, Mail, DoorClosed, Wallet, CalendarClock, CalendarDays, Smartphone, UserCog, KeyRound, ReceiptText, ArrowLeft, Link2, LogOut,
  HandCoins, Trash2,
} from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { formatUGX, formatDate, formatPeriod, timeLeft } from '@/utils/format'
import { rentDaysLeft, rentEnded } from '@/lib/now'
import { anchorOf, monthEnd, monthsBetween } from '@/utils/rentCycle'
import BaseModal from '@/components/BaseModal.vue'
import AppInvite from '@/components/AppInvite.vue'
import ConnectCodeModal from '@/components/ConnectCodeModal.vue'
import RecordPaymentModal from '@/components/RecordPaymentModal.vue'
import DeleteTenantModal from '@/components/DeleteTenantModal.vue'
import EndTenancyModal from '@/components/EndTenancyModal.vue'
import PayStatus from '@/components/PayStatus.vue'
import EmptyState from '@/components/EmptyState.vue'
import AgreementsPanel from '@/components/AgreementsPanel.vue'


// Full page about ONE tenant: who they are, where they live, their rental time and rent.
// Bottom tabs are hidden here (route meta focus); a back button returns to the list.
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
// Whole months paid since they started (calendar months, database/82)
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
// The day their next month ends (it runs on from this one's end, a calendar month later)
const nextEnd = computed(() => (cycle.value.started ? monthEnd(cycle.value.end, anchorOf(t.value)) : null))
const used = computed(() => {
  const c = cycle.value
  if (!c.started || !c.fullDays) return 0
  return Math.min(100, Math.max(0, Math.round(((c.fullDays - Math.max(0, c.daysLeft)) / c.fullDays) * 100)))
})
const showPay = ref(false)
const deleteOpen = ref(false)
const pay = computed(() => (t.value ? rental.payStateFor(t.value.id) : null)) // Paid / Part paid / Not paid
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
const initials = (name) => (name ?? '?').split(' ').map((p) => p[0]).slice(0, 2).join('').toUpperCase()

// ── Connect (only while not connected) ──
const showCode = ref(false)
const accessOpen = ref(false)
const busy = ref(false)
const error = ref('')
const done = ref('')
function connect() {
  error.value = ''
  if (t.value.managedByLandlord) accessOpen.value = true // no smartphone → give app access by phone number
  else showCode.value = true // has a smartphone → 20-minute connection code
}
async function giveAccess() {
  busy.value = true
  error.value = ''
  try {
    const res = await rental.giveAppAccess(t.value.id)
    accessOpen.value = false
    done.value = `Connected. ${t.value.name.split(' ')[0]} can now sign in with ${res.phone} and create their password.`
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}

// ── End tenancy (asks first) ──
const endOpen = ref(false)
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
          {{ t.name.split(' ')[0] }} says they sent {{ formatUGX(waitingFromTenant.reduce((s, c) => s + c.amount, 0)) }}.
          <RouterLink to="/landlord/payments" class="font-semibold text-brand-700 underline">Confirm it on Payments</RouterLink>
        </p>
        <div class="grid gap-2 p-4 sm:grid-cols-2 sm:p-5">
          <button type="button" class="btn-primary h-11 rounded-xl" @click="recordPay(partMonth ? partMonth.balance : owed)">
            <HandCoins class="size-4.5" /> Record {{ partMonth ? 'the rest' : 'it all' }} · {{ formatUGX(partMonth ? partMonth.balance : owed) }}
          </button>
          <button type="button" class="btn-secondary h-11 rounded-xl" @click="recordPay(0)">Another amount</button>
        </div>
      </div>

      <!-- This rent month: paid on, ends, debt days, days paid for -->
      <div class="overflow-hidden rounded-2xl border" :class="cycle.ended ? 'border-red-200' : 'border-slate-200'">
        <div class="flex items-center justify-between gap-3 px-4 pt-4">
          <p class="flex items-center gap-2 text-sm font-medium text-slate-700"><CalendarClock class="size-4 text-slate-400" /> {{ cycle.ended ? 'Rent due' : 'This rent month' }}</p>
          <span class="rounded-full px-2.5 py-1 text-xs font-semibold" :class="!cycle.started ? 'bg-slate-100 text-slate-600' : cycle.ended ? 'bg-red-50 text-red-700' : left <= 7 ? 'bg-amber-50 text-amber-700' : 'bg-emerald-50 text-emerald-700'">
            {{ !cycle.started ? 'Not started' : timeLeft(left, cycle.end) }}
          </span>
        </div>

        <p v-if="!cycle.started" class="px-4 pt-2 pb-4 text-sm text-slate-500">Nothing paid yet. When you record their first payment, you choose the date it was paid and their first month starts that day.</p>

        <template v-else>
          <div v-if="!cycle.ended" class="mx-4 mt-3 h-2 overflow-hidden rounded-full bg-slate-100">
            <div class="h-full rounded-full bg-gradient-to-r from-teal-400 to-teal-700" :style="{ width: `${used}%` }" />
          </div>
          <dl class="mt-3 grid grid-cols-2 gap-px bg-slate-100 text-sm">
            <div class="bg-white p-3">
              <dt class="text-xs text-slate-500">Rent paid on</dt>
              <dd class="mt-0.5 font-semibold text-slate-900">{{ lastPaidOn ? formatDate(lastPaidOn) : '—' }}</dd>
            </div>
            <div class="bg-white p-3">
              <dt class="text-xs text-slate-500">{{ cycle.ended ? 'Month ended' : 'Month ends' }}</dt>
              <dd class="mt-0.5 font-semibold" :class="cycle.ended ? 'text-red-600' : 'text-slate-900'">{{ formatDate(cycle.end) }}</dd>
            </div>
            <div class="bg-white p-3">
              <dt class="text-xs text-slate-500">Debt days</dt>
              <dd class="mt-0.5 font-semibold" :class="cycle.debtDays || cycle.lateDays ? 'text-red-600' : 'text-emerald-700'">
                <template v-if="cycle.debtDays">{{ cycle.debtDays }} unpaid now</template>
                <template v-else-if="cycle.lateDays">{{ cycle.lateDays }} (paid late)</template>
                <template v-else>None</template>
              </dd>
            </div>
            <div class="bg-white p-3">
              <dt class="text-xs text-slate-500">Days paid for</dt>
              <dd class="mt-0.5 font-semibold text-slate-900">
                {{ cycle.paidDays }} day{{ cycle.paidDays === 1 ? '' : 's' }}
                <span v-if="cycle.lateDays" class="block text-[11px] font-normal text-slate-500">{{ cycle.fullDays }} − {{ cycle.lateDays }} debt days</span>
                <span v-else class="block text-[11px] font-normal text-slate-500">one full month</span>
              </dd>
            </div>
          </dl>
          <p v-if="cycle.debtDays" class="bg-red-50 px-4 py-2.5 text-xs leading-relaxed text-red-800">
            {{ t.name.split(' ')[0] }} owes {{ cycle.debtDays }} day{{ cycle.debtDays === 1 ? '' : 's' }}. When they pay, these days come off their next month: it still ends {{ formatDate(nextEnd) }}.
          </p>
          <p v-else class="px-4 pb-3 pt-2 text-xs text-slate-500">Renting since {{ formatDate(t.leaseStart) }} · {{ months ? `${months} month${months === 1 ? '' : 's'} paid` : '' }}</p>
        </template>
      </div>

      <!-- Details -->
      <dl class="divide-y divide-slate-100 text-sm">
        <div class="flex items-center gap-3 py-3">
          <Phone class="size-4 text-slate-400" /><dt class="flex-1 text-slate-500">Phone</dt>
          <dd class="flex items-center gap-3">
            <a v-if="t.phone" :href="`tel:${t.phone}`" class="font-medium text-brand-700">{{ t.phone }}</a><span v-else class="text-slate-400">—</span>
            <!-- A tenant without a smartphone: change their phone number (and name, email) on their account page -->
            <RouterLink v-if="t.managedByLandlord" :to="{ path: `/landlord/managed/${t.id}`, query: { edit: '1' } }" class="text-xs font-semibold text-brand-700 underline">Edit</RouterLink>
          </dd>
        </div>
        <div v-if="t.email && !t.email.endsWith('@phone-signin.example.com')" class="flex items-center gap-3 py-3">
          <Mail class="size-4 text-slate-400" /><dt class="flex-1 text-slate-500">Email</dt>
          <dd class="min-w-0 truncate"><a :href="`mailto:${t.email}`" class="font-medium text-slate-900">{{ t.email }}</a></dd>
        </div>
        <div class="flex items-center gap-3 py-3">
          <DoorClosed class="size-4 text-slate-400" /><dt class="flex-1 text-slate-500">Lives in</dt>
          <dd class="text-right font-medium text-slate-900">{{ rental.placeName(t.propertyId) }}</dd>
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

      <!-- Connect a tenant without a smartphone: their phone number becomes their login -->
      <BaseModal v-model="accessOpen" title="Connect tenant" width="max-w-md">
        <div class="space-y-4">
          <p class="text-sm leading-relaxed text-slate-600">
            {{ t.name }} will sign in to Renta with <strong class="text-slate-900">{{ t.phone || 'their phone number' }}</strong>, then add an email and choose a password. No code is needed.
          </p>
          <p v-if="!t.phone" class="rounded-xl bg-amber-50 p-3 text-sm text-amber-800">Add a phone number for this tenant first.</p>
          <p v-if="error" class="form-error" role="alert">{{ error }}</p>
          <div class="flex justify-end gap-2">
            <button type="button" class="btn-secondary" @click="accessOpen = false">Cancel</button>
            <button type="button" class="btn-primary" :data-busy="busy" :disabled="busy || !t.phone" @click="giveAccess">{{ busy ? 'Connecting…' : 'Connect' }}</button>
          </div>
        </div>
      </BaseModal>

      <EndTenancyModal v-model="endOpen" :tenant="t" @ended="router.replace('/landlord/tenants')" @record="recordPay" />
    </template>
  </div>
</template>

<style scoped>
.debt-card { background: linear-gradient(160deg, var(--color-amber-50) 0%, var(--color-white) 75%); box-shadow: inset 0 0 0 1.5px #fcd34d, 0 18px 40px -30px rgb(146 64 14 / 0.6); }
.debt-ico { color: #fff; background: linear-gradient(140deg, #fbbf24, #d97706); box-shadow: 0 10px 20px -12px rgb(217 119 6 / 0.9); }
.debt-fill { background: linear-gradient(90deg, #fbbf24, #d97706); }
html.dark .debt-card { background: var(--color-white); box-shadow: inset 0 0 0 1.5px #574213; }
</style>
