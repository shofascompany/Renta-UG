<script setup>
import { computed, onMounted, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { UserRound, Mail, ShieldCheck, CalendarDays, CheckCircle2, KeyRound, ChevronRight, Wallet, ArrowRight } from '@lucide/vue'
import { useAuthStore } from '@/stores/auth'
import { formatDate } from '@/utils/format'
import SettingsSubpage from '@/components/SettingsSubpage.vue'
import BaseSelect from '@/components/BaseSelect.vue'
import GoogleSignInButton from '@/components/GoogleSignInButton.vue'
import { googleAvailable } from '@/lib/googleSignIn'
import { TENANT_PAY_METHODS, payMethod } from '@/lib/payMethods'

const auth = useAuthStore()
const route = useRoute()
// Opened from the Pay page's "Change payment method": the page opens on the dropdown, which glows briefly
const fromPay = computed(() => route.hash === '#pay-method')

const name = ref('')
const phone = ref('')
const reset = () => {
  name.value = auth.profile?.full_name ?? ''
  phone.value = auth.profile?.phone ?? ''
}
watch(() => auth.profile, reset, { immediate: true })

const dirty = computed(
  () => name.value.trim() !== (auth.profile?.full_name ?? '') || phone.value.trim() !== (auth.profile?.phone ?? ''),
)
const busy = ref(false)
const error = ref('')
const saved = ref(false)

async function save() {
  error.value = ''
  saved.value = false
  if (name.value.trim().length < 2) {
    error.value = 'Please enter your full name.'
    return
  }
  if (phone.value.trim() && !/^\+?[\d\s-]{9,15}$/.test(phone.value.trim())) {
    error.value = 'Enter a valid phone number, e.g. 0772 123456 or +256 772 123456.'
    return
  }
  busy.value = true
  try {
    await auth.updateProfile({ name: name.value, phone: phone.value })
    saved.value = true
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}

// Preferred way to pay (tenants): a dropdown, saved as soon as one is picked
const preferred = computed(() => (['mobile_money', 'bank'].includes(auth.profile?.preferred_payment) ? auth.profile.preferred_payment : ''))
const prefOptions = TENANT_PAY_METHODS.map((m) => ({ value: m.id, label: m.label, sub: m.hint }))
const prefChoice = ref('')
watch(preferred, (v) => (prefChoice.value = v), { immediate: true })
const prefBusy = ref(false)
const prefError = ref('')
const prefSaved = ref(false)
async function choosePreferred(id) {
  if (!id || id === preferred.value || prefBusy.value) return
  prefBusy.value = true
  prefError.value = ''
  prefSaved.value = false
  try {
    await auth.setPreferredPayment(id)
    prefSaved.value = true
  } catch (e) {
    prefError.value = e.message
    prefChoice.value = preferred.value // show what is really saved
  } finally {
    prefBusy.value = false
  }
}
watch(prefChoice, choosePreferred)

// ── Sign-in methods: Continue with Google, linked or not ──
const googleOk = googleAvailable()
const methods = ref(null) // { password, google: { email, linkedAt } | null }
const googleBusy = ref(false)
const googleError = ref('')
const googleSaved = ref('')
const confirmUnlink = ref(false)
const loadMethods = async () => (methods.value = await auth.signInMethods())
onMounted(loadMethods)
async function onLinked(res) {
  googleSaved.value = `Google is linked. You can now log in with Continue with Google (${res.email}).`
  await loadMethods()
}
async function unlinkGoogle() {
  googleBusy.value = true
  googleError.value = ''
  googleSaved.value = ''
  try {
    await auth.unlinkGoogle()
    googleSaved.value = 'Google is unlinked. Log in with your email and password.'
    confirmUnlink.value = false
    await loadMethods()
  } catch (e) {
    googleError.value = e.message
  } finally {
    googleBusy.value = false
  }
}

const details = computed(() => [
  { icon: Mail, label: 'Email', value: auth.user?.email },
  { icon: ShieldCheck, label: 'Account type', value: auth.isLandlord ? 'Landlord' : 'Tenant' },
  { icon: CalendarDays, label: 'Member since', value: formatDate(auth.profile?.created_at) },
])
</script>

<template>
  <SettingsSubpage title="Account details" subtitle="Your personal details on Renta." :icon="UserRound">
    <!-- Editable -->
    <form class="card space-y-5 p-6" @submit.prevent="save">
      <h2 class="text-base font-semibold text-slate-900">Personal information</h2>
      <div>
        <label class="label" for="acc-name">Full name</label>
        <input id="acc-name" v-model="name" class="input" autocomplete="name" required @input="saved = false" />
      </div>
      <div>
        <label class="label" for="acc-phone">Phone number</label>
        <input
          id="acc-phone"
          v-model="phone"
          type="tel"
          class="input"
          placeholder="e.g. 0772 123456"
          autocomplete="tel"
          @input="saved = false"
        />
        <p class="mt-1 text-xs text-slate-500">Optional. Used so {{ auth.isLandlord ? 'tenants' : 'your landlord' }} can reach you.</p>
      </div>

      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <p v-if="saved" class="flex items-center gap-2 text-sm text-emerald-700">
        <CheckCircle2 class="size-4" /> Your details were saved.
      </p>

      <div class="flex justify-end gap-2 pt-1">
        <button v-if="dirty" type="button" class="btn-secondary" @click="reset">Cancel</button>
        <button :data-busy="Boolean(busy)" type="submit" class="btn-primary" :disabled="busy || !dirty">{{ busy ? 'Saving…' : 'Save changes' }}</button>
      </div>
    </form>

    <!-- Read-only -->
    <div class="card divide-y divide-slate-100">
      <div v-for="d in details" :key="d.label" class="flex items-center gap-4 px-6 py-4">
        <component :is="d.icon" class="size-5 shrink-0 text-slate-400" />
        <p class="w-32 shrink-0 text-sm text-slate-500">{{ d.label }}</p>
        <p class="min-w-0 flex-1 truncate text-sm font-medium text-slate-900">{{ d.value }}</p>
      </div>
    </div>
    <p class="px-1 text-xs text-slate-400">
      To change your email address, contact {{ auth.isLandlord ? 'Renta UG support' : 'your landlord' }}.
    </p>

    <!-- Tenants: the way they prefer to pay (the Pay page opens on it) -->
    <section v-if="auth.isTenant" id="pay-method">
      <h2 class="mb-3 px-1 text-xs font-medium tracking-wide text-slate-400 uppercase">Preferred way to pay</h2>
      <div class="card p-4 sm:p-5" :class="fromPay && 'pm-flash'">
        <label class="label" for="acc-pay-method">Payment method</label>
        <BaseSelect
          id="acc-pay-method"
          v-model="prefChoice"
          :options="prefOptions"
          :icon="payMethod(prefChoice)?.icon ?? Wallet"
          placeholder="Choose how you pay"
          :disabled="prefBusy"
        />
        <p v-if="prefError" class="form-error mt-3" role="alert">{{ prefError }}</p>
        <p v-else-if="prefBusy" class="mt-3 text-xs text-slate-500">Saving…</p>
        <p v-else-if="prefSaved" class="mt-3 flex items-center gap-1.5 text-xs text-emerald-700"><CheckCircle2 class="size-3.5" /> Saved. The Pay page now opens on {{ payMethod(preferred).label.toLowerCase() }}.</p>
        <p v-else class="mt-3 text-xs text-slate-500">{{ preferred ? `You pay with ${payMethod(preferred).label.toLowerCase()}: the Pay page opens on it.` : 'Not chosen yet.' }}</p>
        <RouterLink v-if="fromPay && preferred" :to="{ name: 'tenant-pay' }" class="btn-primary mt-4 h-11 w-full rounded-2xl">
          Continue to pay rent <ArrowRight class="size-4" />
        </RouterLink>
      </div>
    </section>

    <!-- Sign-in methods: Continue with Google -->
    <section v-if="!auth.isSuperadmin && (googleOk || methods?.google)">
      <h2 class="mb-3 px-1 text-xs font-medium tracking-wide text-slate-400 uppercase">Sign-in methods</h2>
      <div class="card p-4 sm:p-5">
        <div class="flex items-center gap-4">
          <div class="flex size-10 shrink-0 items-center justify-center rounded-lg bg-slate-100">
            <svg viewBox="0 0 48 48" class="size-5" aria-hidden="true">
              <path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z" />
              <path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z" />
              <path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z" />
              <path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z" />
            </svg>
          </div>
          <div class="min-w-0 flex-1">
            <p class="text-sm font-medium text-slate-900">Google</p>
            <p class="mt-0.5 truncate text-sm text-slate-500">{{ methods?.google ? `Linked: ${methods.google.email}` : 'Not linked' }}</p>
          </div>
          <button
            v-if="methods?.google && methods.password && !confirmUnlink"
            type="button"
            class="btn-secondary shrink-0"
            :disabled="googleBusy"
            @click="(confirmUnlink = true), (googleSaved = '')"
          >
            Unlink
          </button>
        </div>

        <div v-if="confirmUnlink" class="mt-4 rounded-2xl bg-slate-50 p-4 text-sm text-slate-700">
          <p>Unlink Google? You will log in with your email and password. You can link it again at any time.</p>
          <div class="mt-3 flex justify-end gap-2">
            <button type="button" class="btn-secondary" :disabled="googleBusy" @click="confirmUnlink = false">Cancel</button>
            <button type="button" class="btn-primary" :disabled="googleBusy" :data-busy="googleBusy" @click="unlinkGoogle">{{ googleBusy ? 'Unlinking…' : 'Unlink Google' }}</button>
          </div>
        </div>

        <div v-if="!methods?.google && googleOk" class="mt-4">
          <p class="mb-3 text-xs text-slate-500">Link the Google account that uses {{ auth.user?.email }}, then log in with one tap. Your password keeps working too.</p>
          <GoogleSignInButton mode="link" context="use" :terms="false" @done="onLinked" />
        </div>
        <p v-if="methods?.google && methods.password === false" class="mt-3 text-xs text-slate-500">
          You made this account with Google, so Google is how you log in. To also log in with a password, set one on the
          <RouterLink :to="`${auth.home}/settings/password`" class="font-medium text-brand-700">Password</RouterLink> page.
        </p>
        <p v-if="googleError" class="form-error mt-3" role="alert">{{ googleError }}</p>
        <p v-if="googleSaved" class="mt-3 flex items-center gap-1.5 text-xs text-emerald-700"><CheckCircle2 class="size-3.5 shrink-0" /> {{ googleSaved }}</p>
      </div>
    </section>

    <!-- Password -->
    <section>
      <h2 class="mb-3 px-1 text-xs font-medium tracking-wide text-slate-400 uppercase">Password</h2>
      <RouterLink
        :to="`${auth.home}/settings/password`"
        class="card flex items-center gap-4 px-5 py-4 transition-colors hover:bg-slate-50"
      >
        <div class="flex size-10 shrink-0 items-center justify-center rounded-lg bg-slate-100 text-slate-600">
          <KeyRound class="size-5" />
        </div>
        <div class="min-w-0 flex-1">
          <p class="text-sm font-medium text-slate-900">Change password</p>
          <p class="mt-0.5 text-sm text-slate-500">Keep your account secure</p>
        </div>
        <ChevronRight class="size-5 shrink-0 text-slate-400" />
      </RouterLink>
    </section>
  </SettingsSubpage>
</template>

<style scoped>
/* Arrived from the Pay page: a short glow so the eye lands on the dropdown */
/* No end frame: it fades back to the card's own shadow (dark mode has one) */
.pm-flash { animation: pm-flash 1.8s ease-out 0.15s backwards; }
@keyframes pm-flash {
  0%, 35% { box-shadow: 0 0 0 3px var(--color-brand-500), 0 8px 24px -8px var(--color-brand-500); }
}
@media (prefers-reduced-motion: reduce) {
  .pm-flash { animation: none; box-shadow: 0 0 0 2px var(--color-brand-500); }
}
</style>
