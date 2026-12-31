<script setup>
import { computed, ref, watch } from 'vue'
import { UserPlus, DoorOpen, AtSign, User, Info, Contact, CalendarDays, Wallet, Smartphone, Clock, UserCog, ChevronRight, Loader2, KeyRound, CheckCircle2 } from '@lucide/vue'
import { useRentalStore, naturalCompare } from '@/stores/rental'
import { formatUGX } from '@/utils/format'
import { isoDay } from '@/utils/rentCycle'
import BaseModal from './BaseModal.vue'
import PaymentCoverage from './PaymentCoverage.vue'
import BaseSelect from './BaseSelect.vue'
import PhoneInput from './PhoneInput.vue'
import AppInvite from './AppInvite.vue'
import { isValidPhone, toE164, samePhone, prettyPhone } from '@/lib/phone'

// Landlord adds a tenant with just TWO things: their EMAIL or PHONE NUMBER (one box) and the house / room.
// Everything else (their own name and details) comes from the tenant when they set up their account.
// `managed`: a tenant WITHOUT a smartphone (they never fill anything in), so their phone number is asked
// for here: it is how they get their notifications and, later, their app access.
// A tenant with a smartphone: once added, one more card asks "Connect them to the app?":
//   Now      their login is made at once: the first time they sign in with that email or phone number they choose a
//            password and their dashboard opens (the same as app access for a tenant without a smartphone)
//   Later    nothing yet: Connect tenant on their page, when they are ready
//   No need  direct entry: the landlord runs their account and records their payments (no app)
// Emits saved(tenant, how): how = 'now' | 'later' | 'none' | 'code' (they already have a Renta account of their own:
// the page opens their connection code) | 'managed' (added without a smartphone).
const props = defineProps({
  prefillId: { type: String, default: null }, // a former stay: their name / email is copied in
  propertyId: { type: String, default: null }, // house / room picked already
  managed: { type: Boolean, default: false },
})
const open = defineModel({ type: Boolean, default: false })
const emit = defineEmits(['saved'])

const rental = useRentalStore()
const who = ref('') // email (managed: their name)
const phone = ref('') // international number, from any country
const kind = ref('email') // how a tenant with a smartphone is reached: email | phone
const propertyId = ref('')
const saving = ref(false)
const error = ref('')

// Payment when they move in: "Not paid yet" keeps the account as normal (nothing recorded).
// "Paid" asks for the amount received and the date; it is recorded like a cash payment the landlord received,
// so the same calculations run (first month starts on that date, extra goes to months ahead).
const today = () => isoDay(new Date())
const payStatus = ref('unpaid') // unpaid | paid
const payAmount = ref('')
const paidOn = ref(today())
const created = ref(null) // tenant already added (if only the payment failed, a retry does not add them twice)
const payValue = computed(() => Math.round(Number(String(payAmount.value).replace(/[^\d]/g, '')) || 0))
const placeRent = computed(() => rental.propertyById(propertyId.value)?.rent ?? 0)

const vacant = computed(() =>
  rental.properties
    .filter((p) => !rental.tenantForProperty(p.id))
    .sort((a, b) => naturalCompare(rental.placeName(a.id), rental.placeName(b.id))),
)

// Vacant places as dropdown options, grouped under their rental business
const placeOptions = computed(() =>
  vacant.value.map((p) => ({
    value: p.id,
    label: p.name,
    group: (p.rentalId && rental.rentals.find((r) => r.id === p.rentalId)?.name) || undefined,
    sub: p.rent ? `${formatUGX(p.rent)} / month` : 'Rent not set',
    hint: p.rent ? formatUGX(p.rent) : '',
  })),
)
// ── After adding a tenant with a smartphone: connect them to the app now, later, or not at all ──
const step = ref('form') // form | connect | done
const connectBusy = ref('')
const connectError = ref('')
const needsCode = ref(false) // they already have a Renta account of their own: a connection code joins it
const access = ref(null) // { phone, email, signInWith } once their login is made
let told = false // saved(...) already sent for this tenant
const addedTenant = computed(() => (created.value ? rental.tenantById(created.value.id) ?? created.value : null))
const firstName = computed(() => (addedTenant.value?.name ?? 'The tenant').split(' ')[0])
// What they sign in with: the phone number, else the email they were added with
const signInText = computed(() => {
  const t = addedTenant.value
  if (!t) return 'their email or phone number'
  if (t.phone) return prettyPhone(t.phone)
  return t.email && !t.email.endsWith('@phone-signin.example.com') ? t.email : 'their email or phone number'
})
const connectOptions = computed(() => [
  { id: 'now', label: 'Now', sub: `They sign in with ${signInText.value} the first time, choose a password and use the app.`, icon: Smartphone, tone: 'opt-now' },
  { id: 'later', label: 'Later', sub: 'Connect them from their page when they are ready.', icon: Clock, tone: 'opt-later' },
  { id: 'none', label: 'No need', sub: 'You run their account and record their payments. No app.', icon: UserCog, tone: 'opt-none' },
])
function tell(how) {
  if (told || !created.value) return
  told = true
  emit('saved', rental.tenantById(created.value.id) ?? created.value, how)
}
function close(how) {
  tell(how)
  open.value = false
}
async function chooseConnect(how) {
  if (connectBusy.value) return
  connectError.value = ''
  needsCode.value = false
  if (how === 'later') return close('later')
  connectBusy.value = how
  try {
    if (how === 'none') {
      await rental.setManagedByLandlord(created.value.id, true)
      return close('none')
    }
    access.value = await rental.giveAppAccess(created.value.id)
    step.value = 'done'
  } catch (e) {
    connectError.value = e.message
    // Their phone number or email already has a Renta account: they join it with a connection code instead
    needsCode.value = /already used by another Renta account/i.test(e.message)
  } finally {
    connectBusy.value = ''
  }
}

watch(
  open,
  (v) => {
    // Closed another way (×, outside): a tenant already added is still told to the page
    if (!v) return tell(step.value === 'done' ? 'now' : props.managed ? 'managed' : 'later')
    step.value = 'form'
    connectBusy.value = ''
    connectError.value = ''
    needsCode.value = false
    access.value = null
    told = false
    error.value = ''
    phone.value = ''
    kind.value = 'email'
    payStatus.value = 'unpaid'
    payAmount.value = ''
    paidOn.value = today()
    created.value = null
    const pre = props.prefillId && rental.tenantById(props.prefillId)
    const realEmail = pre?.email && !pre.email.endsWith('@phone-signin.example.com') ? pre.email : ''
    who.value = !pre ? '' : props.managed ? pre.name ?? '' : realEmail
    if (pre && (props.managed || !realEmail)) phone.value = toE164(pre.phone) || ''
    if (pre && !props.managed && !realEmail && pre.phone) kind.value = 'phone'
    propertyId.value = props.propertyId && vacant.value.some((p) => p.id === props.propertyId) ? props.propertyId : ''
  },
  { immediate: true },
)

const isEmail = computed(() => /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(who.value.trim()))
const looksLikeEmail = computed(() => who.value.includes('@'))
// "john.mukasa@gmail.com" → "John Mukasa" until the tenant connects and their own name replaces it
const nameFromEmail = (e) => e.split('@')[0].replace(/[._\-+\d]+/g, ' ').trim() || 'New tenant'

// The number that will be used: always for a tenant without a smartphone, or when "Phone" is chosen
const usesPhone = computed(() => props.managed || kind.value === 'phone')

// A person can only live in ONE place at a time (same email, or same phone number)
const alreadyRenting = computed(() => {
  const email = !props.managed && kind.value === 'email' && isEmail.value ? who.value.trim().toLowerCase() : ''
  return rental.currentTenants.find((t) => (email && t.email?.toLowerCase() === email) || (usesPhone.value && samePhone(t.phone, phone.value)))
})
async function save() {
  error.value = ''
  if (created.value) return finish(created.value) // tenant added already: only the payment is left
  const value = who.value.trim()
  if (props.managed && value.length < 2) return (error.value = "Enter the tenant's name.")
  if (!props.managed && kind.value === 'email' && !isEmail.value) {
    return (error.value = looksLikeEmail.value ? 'That email address does not look right.' : 'Enter their email address, e.g. john@gmail.com.')
  }
  if (usesPhone.value && !isValidPhone(phone.value)) {
    return (error.value = 'Enter their phone number: pick the country, then type the number (at least 9 digits with the country code).')
  }
  if (!propertyId.value) return (error.value = 'Choose the house or room.')
  if (alreadyRenting.value) return (error.value = `${alreadyRenting.value.name} already rents ${rental.placeName(alreadyRenting.value.propertyId)}. End that tenancy first.`)
  if (payStatus.value === 'paid' && !checkPayment()) return
  saving.value = true
  try {
    created.value = await rental.addTenant({
      // Until they connect: a stand-in name (their own name replaces it)
      name: props.managed ? value : kind.value === 'email' ? nameFromEmail(value) : 'New tenant',
      email: !props.managed && kind.value === 'email' ? value.toLowerCase() : null,
      phone: usesPhone.value ? toE164(phone.value) : null,
      propertyId: propertyId.value,
      managedByLandlord: props.managed,
    })
  } catch (e) {
    error.value = e.code === '23505' ? 'A current tenant already uses this email.' : e.message
    saving.value = false
    return
  }
  saving.value = false
  await finish(created.value)
}

function checkPayment() {
  if (!payValue.value) return !(error.value = 'Enter the amount received.')
  if (!paidOn.value) return !(error.value = 'Choose the date it was paid.')
  if (paidOn.value > today()) return !(error.value = 'The payment date cannot be in the future.')
  if (!placeRent.value) return !(error.value = 'This house or room has no monthly rent set. Set the rent first, or choose "Not paid yet".')
  if (payValue.value > placeRent.value * 24) return !(error.value = 'That covers more than 2 years. Enter a smaller amount.')
  return true
}

// Records the move-in payment (if any), then closes
async function finish(tenant) {
  if (payStatus.value === 'paid') {
    if (!checkPayment()) return
    saving.value = true
    try {
      await rental.submitPayment({ tenantId: tenant.id, amount: payValue.value, paidOn: paidOn.value, method: 'cash', note: 'Paid when moving in' })
    } catch (e) {
      error.value = `The tenant was added, but the payment was not saved: ${e.message}`
      return
    } finally {
      saving.value = false
    }
  }
  // Without a smartphone: done. With one: connect them to the app now, later, or not at all.
  if (props.managed) return close('managed')
  step.value = 'connect'
}
</script>

<template>
  <BaseModal
    v-model="open"
    center
    width="max-w-md"
    :title="step === 'connect' ? 'Connect them to the app?' : step === 'done' ? 'Connected' : managed ? 'Add tenant without a smartphone' : 'Add tenant'"
  >
    <!-- Added (a tenant with a smartphone): connect them to the app now, later, or not at all -->
    <div v-if="step === 'connect'" class="space-y-3" data-connect-step>
      <p class="flex items-start gap-2 rounded-2xl bg-emerald-50 p-3 text-sm text-emerald-800">
        <CheckCircle2 class="mt-0.5 size-4 shrink-0" />
        <span><strong>{{ addedTenant?.name }}</strong> was added to {{ rental.placeName(addedTenant?.propertyId) }}.</span>
      </p>
      <p class="text-sm text-slate-600">Do you want to connect {{ firstName }} to their app?</p>
      <button
        v-for="o in connectOptions"
        :key="o.id"
        type="button"
        class="connect-opt"
        :data-connect-choice="o.id"
        :disabled="Boolean(connectBusy)"
        @click="chooseConnect(o.id)"
      >
        <span class="connect-ico" :class="o.tone"><component :is="o.icon" class="size-5" /></span>
        <span class="min-w-0 flex-1 text-left">
          <span class="block text-[15px] font-semibold text-slate-900">{{ o.label }}</span>
          <span class="block text-xs leading-relaxed text-slate-500">{{ o.sub }}</span>
        </span>
        <Loader2 v-if="connectBusy === o.id" class="size-4.5 shrink-0 animate-spin text-slate-400" />
        <ChevronRight v-else class="size-4.5 shrink-0 text-slate-400" />
      </button>
      <p v-if="connectError" class="form-error" role="alert">{{ connectError }}</p>
      <!-- Their number or email already has a Renta account: they join it with a connection code -->
      <button v-if="needsCode" type="button" class="btn-primary h-11 w-full" data-connect-code @click="close('code')">
        <KeyRound class="size-4" /> Get a connection code
      </button>
    </div>

    <!-- Connected: how they sign in the first time, and the link to send them -->
    <div v-else-if="step === 'done'" class="space-y-4" data-connect-done>
      <p class="flex items-start gap-2.5 rounded-2xl bg-emerald-50 p-3.5 text-sm leading-relaxed text-emerald-900">
        <CheckCircle2 class="mt-0.5 size-4.5 shrink-0" />
        <span>
          {{ firstName }} can sign in now with <strong>{{ access?.phone ? prettyPhone(access.phone) : access?.email ?? signInText }}</strong>. The first
          time, they choose their password, then their dashboard opens. No code is needed.
        </span>
      </p>
      <AppInvite v-if="addedTenant?.userId" :tenant-id="addedTenant.id" />
      <button type="button" class="btn-primary h-11 w-full" @click="close('now')">Done</button>
    </div>

    <form v-else class="space-y-4" @submit.prevent="save">
      <!-- Tenant with a smartphone: reached by email OR phone number -->
      <div v-if="!managed" class="grid grid-cols-2 gap-1 rounded-xl bg-slate-100 p-1 text-sm font-medium" role="tablist" aria-label="How to reach the tenant">
        <button
          v-for="k in [{ id: 'email', label: 'Email' }, { id: 'phone', label: 'Phone number' }]"
          :key="k.id"
          type="button"
          role="tab"
          :aria-selected="kind === k.id"
          class="h-9 rounded-lg transition"
          :class="kind === k.id ? 'bg-white text-slate-900 shadow-sm' : 'text-slate-500'"
          :disabled="Boolean(created)"
          @click="kind = k.id"
        >{{ k.label }}</button>
      </div>

      <div v-if="managed || kind === 'email'">
        <label class="label" for="tf-who">{{ managed ? 'Full name' : 'Email' }}</label>
        <div class="relative">
          <component :is="managed ? User : looksLikeEmail ? AtSign : Contact" class="pointer-events-none absolute top-1/2 left-3.5 size-4.5 -translate-y-1/2 text-slate-400" />
          <input
            id="tf-who"
            v-model="who"
            :type="managed ? 'text' : 'email'"
            class="input h-12 pl-10 text-base"
            :placeholder="managed ? 'e.g. Sarah Nakato' : 'e.g. john@gmail.com'"
            :data-cap="managed ? 'words' : 'off'"
            autocomplete="off"
            autofocus
            required
          />
        </div>
      </div>

      <div v-if="usesPhone">
        <label class="label" for="tf-phone">Phone number</label>
        <PhoneInput id="tf-phone" v-model="phone" required />
        <p class="mt-1 text-xs text-slate-500">Any country: pick it, then type the number.</p>
      </div>
      <div>
        <label class="label" for="tf-prop">House or room</label>
        <BaseSelect id="tf-prop" v-model="propertyId" :options="placeOptions" :icon="DoorOpen" placeholder="Choose a vacant house or room" empty-text="No vacant houses or rooms" :disabled="Boolean(created)" required />
      </div>

      <div>
        <label class="label" for="tf-pay">Payment</label>
        <BaseSelect
          id="tf-pay"
          v-model="payStatus"
          :icon="Wallet"
          :options="[
            { value: 'unpaid', label: 'Not paid yet', sub: 'Their account stays as normal' },
            { value: 'paid', label: 'Paid', sub: 'Enter the amount and the date it was paid' },
          ]"
        />
      </div>

      <template v-if="payStatus === 'paid'">
        <div class="grid grid-cols-2 gap-3">
          <div>
            <label class="label" for="tf-amount">Amount received (UGX)</label>
            <input id="tf-amount" v-model="payAmount" type="text" inputmode="numeric" class="input" placeholder="e.g. 500000" data-cap="off" required />
            <button v-if="placeRent" type="button" class="mt-1 text-xs font-medium text-brand-600" @click="payAmount = String(placeRent)">One month · {{ formatUGX(placeRent) }}</button>
          </div>
          <div>
            <label class="label" for="tf-date">Date paid</label>
            <div class="relative">
              <CalendarDays class="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-slate-400" />
              <input id="tf-date" v-model="paidOn" type="date" class="input pl-9" :max="today()" required />
            </div>
          </div>
        </div>
        <!-- What the money pays for: months, days and their dates (their first month starts on the day it was paid) -->
        <PaymentCoverage v-if="payValue && paidOn && placeRent" :tenant="{ leaseEnd: null }" :rent="placeRent" :amount="payValue" :pay-day="paidOn" :you="false" />
      </template>

      <p class="flex items-start gap-2.5 rounded-2xl bg-slate-50 p-3 text-xs leading-relaxed text-slate-600">
        <Info class="mt-0.5 size-4 shrink-0 text-brand-600" />
        <span v-if="managed">You'll manage this tenant: you record their payments and they get a notification for each one. Give them app access later if they get a smartphone.</span>
        <span v-else>Next you choose when to connect them to the app: <strong>now</strong> (they sign in the first time with this email or phone number and choose a password), <strong>later</strong>, or <strong>no need</strong> (you run their account).</span>
      </p>

      <p v-if="error" class="form-error" role="alert">{{ error }}</p>

      <div class="grid grid-cols-2 gap-2 pt-1">
        <button type="button" class="btn-secondary h-11" @click="open = false">Cancel</button>
        <button :data-busy="Boolean(saving)" type="submit" class="btn-primary h-11" :disabled="saving">
          <UserPlus class="size-4" /> {{ saving ? 'Adding…' : 'Add tenant' }}
        </button>
      </div>
    </form>
  </BaseModal>
</template>


<style scoped>
/* "Connect them to the app?": one card per answer */
.connect-opt {
  display: flex;
  width: 100%;
  align-items: center;
  gap: 0.8rem;
  border-radius: 1.1rem;
  padding: 0.85rem 0.9rem;
  background: var(--color-white);
  box-shadow: inset 0 0 0 1px var(--color-slate-200);
  transition: transform 0.15s ease, box-shadow 0.15s ease;
}
.connect-opt:hover { box-shadow: inset 0 0 0 1.5px var(--color-brand-300); }
.connect-opt:active { transform: scale(0.98); }
.connect-opt:disabled { opacity: 0.6; }
.connect-ico { display: flex; width: 2.6rem; height: 2.6rem; flex-shrink: 0; align-items: center; justify-content: center; border-radius: 0.85rem; color: #fff; }
.opt-now { background: linear-gradient(135deg, #14b8a6, #0f766e); }
.opt-later { background: linear-gradient(135deg, #fbbf24, #d97706); }
.opt-none { background: linear-gradient(135deg, #a78bfa, #7c3aed); }
</style>
