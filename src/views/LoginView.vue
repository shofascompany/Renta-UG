<script setup>
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { CheckCircle2, XCircle, Loader2, House, ScanLine } from '@lucide/vue'
import { useAuthStore } from '@/stores/auth'
import { useRentalStore } from '@/stores/rental'
import { isConfigured } from '@/lib/supabase'
import { loadPendingRoom, clearPendingRoom, roomTitle, formatRoomCode } from '@/lib/roomCode'
import Logo from '@/components/Logo.vue'
import AuthBackground from '@/components/AuthBackground.vue'
import AuthCornerLink from '@/components/AuthCornerLink.vue'
import PasswordInput from '@/components/PasswordInput.vue'
import RoomScanner from '@/components/RoomScanner.vue'
import GoogleSignInButton from '@/components/GoogleSignInButton.vue'
import { googleAvailable, pendingLink } from '@/lib/googleSignIn'

const auth = useAuthStore()
const rental = useRentalStore()
const router = useRouter()
const route = useRoute()

// New tenant: scan the room's QR code (or type its 8 digits) → that room's welcome page → sign up
const scanOpen = ref(false)
const onScanned = (code) => router.push({ name: 'room', params: { code } })
// Came from a room's welcome page with an account already: sign in, then join that room
const joining = ref(route.query.room ? loadPendingRoom() : null)
async function joinAfterSignIn() {
  if (!joining.value || !auth.isTenant) return
  try {
    const res = await rental.claimRoom(joining.value.code)
    // Anything else stays on this device: their dashboard offers the room again and says what went wrong
    if (['ok', 'already_renting', 'not_tenant'].includes(res.status)) clearPendingRoom()
  } catch {
    /* their dashboard offers the room again */
  }
}

const email = ref('')
const password = ref('')
const error = ref('')
// Continue with Google found an account that already uses this email: its password first, then Google is linked
const LINK_INFO = 'You already have a Renta account with this email. Enter its password to log in: your Google account is then linked to it, so next time Continue with Google works too.'
const info = ref(
  route.query.reset === '1'
    ? 'Your password was changed. Sign in with the new one.'
    : route.query.link === 'google' && pendingLink(String(route.query.email ?? ''))
      ? LINK_INFO
      : route.query.known === '1'
        ? 'You already have an account with this email. Enter your password to log in.'
        : '',
)
if (route.query.why === 'profile') error.value = "We couldn't load your account. Check your internet connection and sign in again."
const busy = ref(false)

// ── Live email / phone check ──
// One box takes an email OR a phone number. As soon as either is complete we look it up:
// ✓ tenant / landlord, ✗ no account, or a first-time landlord (no password needed yet).
const status = ref('idle') // idle | checking | first_login | landlord | tenant | suspended | not_found | unknown
let timer = null
let seq = 0
const complete = (v) => /^[^\s@]+@[^\s@]+\.[a-z]{2,}$/i.test(v)
// Ugandan style numbers (0772123456, 772123456, 256 772 123 456) or any country with its code (+254 712 345678)
const completePhone = (v) => {
  const d = v.replace(/[\s\-().]/g, '')
  return d.startsWith('+') ? /^\+[1-9]\d{8,14}$/.test(d) : /^(?:256|0)?[1-9]\d{8}$/.test(d)
}
const isPhone = computed(() => !email.value.includes('@') && /^[+\d\s\-().]+$/.test(email.value.trim()))
const identifier = () => (isPhone.value ? email.value.replace(/[\s\-().]/g, '') : email.value.trim().toLowerCase())

watch(email, (value) => {
  clearTimeout(timer)
  error.value = ''
  const phone = isPhone.value
  const addr = identifier()
  if (phone ? !completePhone(value) : !complete(addr)) {
    status.value = 'idle'
    return
  }
  status.value = 'checking'
  const mine = ++seq
  timer = setTimeout(async () => {
    const result = phone ? await auth.phoneStatus(addr) : await auth.emailStatus(addr)
    if (mine === seq) status.value = result
  }, 350)
})
// From "Get started" with an email that already has an account: filled in (and checked, by the watch above)
if (typeof route.query.email === 'string' && complete(route.query.email.trim())) email.value = route.query.email.trim().toLowerCase()

// ── Sign-in pace ──
// Signing in always takes at least SIGN_IN_MS, with a staged loader in the button.
const SIGN_IN_MS = 8_000
const stages = ['Verifying your details', 'Securing your session', 'Loading your account', 'Almost there']
const stage = ref(0)
const progress = ref(0)
let stageTimer = null

function startLoader() {
  stage.value = 0
  progress.value = 0
  requestAnimationFrame(() => requestAnimationFrame(() => (progress.value = 100))) // CSS transition fills the bar
  const started = Date.now()
  stageTimer = setInterval(() => {
    stage.value = Math.min(stages.length - 1, Math.floor(((Date.now() - started) / SIGN_IN_MS) * stages.length))
  }, 250)
  return new Promise((resolve) => setTimeout(resolve, SIGN_IN_MS))
}

function stopLoader() {
  clearInterval(stageTimer)
  progress.value = 0
}

const tenantFirst = computed(() => status.value === 'tenant_first_login') // app access just given by their landlord
const landlordFirst = computed(() => status.value === 'first_login') // registered by Renta UG: no code needed
const firstLogin = computed(() => landlordFirst.value || tenantFirst.value)
// A new email: "Continue" goes on to create the account (the sign-up, with this email filled in)
const newEmail = computed(() => status.value === 'not_found' && !isPhone.value)
const blocked = computed(() => (status.value === 'not_found' && isPhone.value) || status.value === 'suspended')
const found = computed(() => ['first_login', 'tenant_first_login', 'landlord', 'tenant'].includes(status.value))

const hint = computed(
  () =>
    ({
      // The account type is never shown; only whether it's a first sign-in
      first_login: { ok: true, text: 'First sign-in: tap Continue to create your password' },
      tenant_first_login: { ok: true, text: 'First sign-in: tap Continue to create your password' },
      suspended: { ok: false, text: 'This account has been suspended. Please contact Renta UG.' },
      not_found: isPhone.value
        ? { ok: false, text: 'No account uses this phone number. Check it, or use your email: new here? Your email starts your account.' }
        : { ok: true, fresh: true, text: 'New here? Tap Continue to create your account with this email.' },
    })[status.value],
)

async function signIn() {
  error.value = ''
  info.value = ''
  if (blocked.value) {
    error.value = hint.value.text
    return
  }
  if (newEmail.value) {
    router.push({ name: 'signup', query: { email: identifier(), step: 'new', ...(joining.value ? { room: joining.value.code } : {}) } })
    return
  }
  busy.value = true
  const minimum = startLoader()
  try {
    const addr = identifier()
    const phone = isPhone.value
    if (firstLogin.value) {
      // First sign-in (landlord or tenant): no code, straight to creating their password
      await (phone ? auth.firstLoginPhoneSignIn(addr) : auth.firstLoginSignIn(addr))
      await minimum
      router.push(auth.home) // the router sends them to "Create your password"
      return
    }
    await (phone ? auth.phoneSignIn(addr, password.value) : auth.signIn(addr, password.value))
    await Promise.all([minimum, joinAfterSignIn()])
    const redirect = route.query.redirect
    router.push(typeof redirect === 'string' && redirect.startsWith('/') ? redirect : auth.home)
  } catch (e) {
    error.value =
      /invalid login/i.test(e.message) && found.value
        ? `Incorrect password. Please try again${googleOk ? ', or use Continue with Google if you made your account with Google' : ''}.`
        : e.message
  } finally {
    stopLoader()
    busy.value = false
  }
}

// ── Continue with Google ──
const googleOk = googleAvailable()
const googleBusy = ref(false)
async function afterGoogle() {
  await joinAfterSignIn()
  const redirect = route.query.redirect
  router.push(typeof redirect === 'string' && redirect.startsWith('/') ? redirect : auth.home)
}
// The email already has an account: log in to it with its password (Google is linked right after)
function googleLink({ email: addr }) {
  error.value = ''
  email.value = addr
  password.value = ''
  info.value = LINK_INFO
  setTimeout(() => document.getElementById('password')?.focus(), 400)
}

</script>

<template>
  <div class="relative flex min-h-screen items-center justify-center px-4 py-12">
    <AuthBackground />
    <AuthCornerLink to="/"><House class="size-4" aria-hidden="true" /> Home</AuthCornerLink>
    <div class="relative z-10 w-full max-w-sm">
      <div class="mb-10 flex justify-center"><Logo /></div>

      <!-- From a room's QR code, with an account already -->
      <div v-if="joining" class="join mb-6 flex items-center gap-3 rounded-2xl p-3.5">
        <span class="flex size-10 shrink-0 items-center justify-center rounded-xl bg-white/15 ring-1 ring-white/25"><House class="size-5" /></span>
        <div class="min-w-0">
          <p class="text-xs font-medium text-white/75">Sign in to join</p>
          <p class="truncate font-semibold">{{ roomTitle(joining) || `Room code ${formatRoomCode(joining.code)}` }}</p>
        </div>
      </div>

      <h1 class="text-center text-2xl font-semibold tracking-tight text-slate-900">Log in</h1>
      <p class="mt-2 text-center text-sm text-slate-500">Landlords and tenants log in here. New? Start with your email.</p>

      <p v-if="!isConfigured" class="mt-6 rounded-lg bg-amber-50 p-3 text-sm text-amber-800">
        Supabase isn't configured. Add your project keys to <code>.env</code> and restart the dev server.
      </p>

      <form class="mt-8 space-y-4" @submit.prevent="signIn">
        <!-- Email or phone number with live ✓ / ✗ -->
        <div>
          <label class="label" for="email">Email or phone number</label>
          <div class="relative">
            <input
              id="email"
              v-model="email"
              type="text"
              class="input pr-10"
              :class="{
                'border-emerald-500 focus:border-emerald-500': found,
                'border-red-500 focus:border-red-500': blocked,
              }"
              placeholder="you@gmail.com or 0772 123456"
              required
              :disabled="busy"
              autocomplete="username"
              autocapitalize="off"
              spellcheck="false"
              aria-describedby="email-hint"
            />
            <span class="pointer-events-none absolute inset-y-0 right-3 flex items-center">
              <Loader2 v-if="status === 'checking'" class="size-4.5 animate-spin text-slate-400" />
              <CheckCircle2 v-else-if="found" class="size-5 text-emerald-600" aria-label="Account found" />
              <XCircle v-else-if="blocked" class="size-5 text-red-600" aria-label="No account" />
            </span>
          </div>
          <p v-if="status === 'checking'" id="email-hint" class="mt-1.5 text-xs text-slate-500">Checking…</p>
          <p
            v-else-if="hint"
            id="email-hint"
            class="mt-1.5 flex items-center gap-1.5 text-xs font-medium"
            :class="hint.fresh ? 'text-brand-700' : hint.ok ? 'text-emerald-700' : 'text-red-600'"
          >
            {{ hint.text }}
          </p>
        </div>

        <!-- Password (a first sign-in needs nothing else: no code, no password) -->
        <div v-if="!firstLogin && !newEmail" class="relative">
          <div>
            <div class="flex items-center justify-between">
              <label class="label" for="password">Password</label>
              <RouterLink
                :to="{ name: 'forgot-password', query: email.includes('@') ? { email: email.trim() } : {} }"
                class="mb-1.5 text-xs font-medium text-brand-600 hover:text-brand-700"
              >
                Forgot password?
              </RouterLink>
            </div>
            <PasswordInput id="password" v-model="password" placeholder="••••••••" autocomplete="current-password" />
          </div>
        </div>

        <p v-if="firstLogin" class="text-sm text-slate-600">
          <template v-if="tenantFirst">Welcome to Renta! Your landlord has set up your account. Next, add your details and create your password.</template>
          <template v-else>Welcome to Renta! After this first sign-in you'll create your own password.</template>
        </p>
        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
        <p v-if="info" class="text-sm text-emerald-700">{{ info }}</p>
        <button
          type="submit"
          class="btn-primary relative w-full overflow-hidden"
          :class="busy && 'cursor-wait disabled:opacity-100'"
          :disabled="busy || googleBusy || blocked || status === 'checking'"
          :aria-busy="busy"
        >
          <span v-if="busy" class="flex items-center justify-center gap-2.5" role="status" aria-live="polite">
            <Loader2 class="size-4.5 animate-spin" aria-hidden="true" />
            <Transition
              mode="out-in"
              enter-active-class="transition duration-300 ease-out"
              enter-from-class="translate-y-1.5 opacity-0"
              leave-active-class="transition duration-200 ease-in"
              leave-to-class="-translate-y-1.5 opacity-0"
            >
              <span :key="stage">{{ stages[stage] }}…</span>
            </Transition>
          </span>
          <template v-else>{{ newEmail ? 'Continue: create my account' : tenantFirst ? 'Continue: set up my account' : firstLogin ? 'Continue: create my password' : 'Log in' }}</template>
          <!-- Progress line along the bottom of the button -->
          <span
            v-if="busy"
            class="absolute inset-x-0 bottom-0 h-0.5 bg-white/20"
            aria-hidden="true"
          >
            <span
              class="block h-full bg-white/80 ease-linear"
              :style="{ width: progress + '%', transitionProperty: 'width', transitionDuration: progress ? SIGN_IN_MS + 'ms' : '0ms' }"
            />
          </span>
        </button>
      </form>

      <!-- Continue with Google, and beside it the room's QR code for a new tenant moving in -->
      <div class="mt-7 flex items-center gap-3 text-xs font-medium text-slate-400" aria-hidden="true">
        <span class="h-px flex-1 bg-slate-200" /> or <span class="h-px flex-1 bg-slate-200" />
      </div>
      <GoogleSignInButton class="mt-5" :disabled="busy" @busy="googleBusy = $event" @done="afterGoogle" @link-required="googleLink">
        <template #beside>
          <button
            type="button"
            class="scan-btn flex h-[32px] min-w-0 flex-1 items-center justify-center gap-1.5 rounded-full px-2 text-center text-xs leading-tight font-semibold min-[380px]:text-[13px] min-[420px]:px-3 min-[420px]:text-sm"
            :disabled="busy || googleBusy"
            @click="scanOpen = true"
          >
            <ScanLine class="hidden size-4 shrink-0 min-[420px]:block" aria-hidden="true" /> Scan to connect
          </button>
        </template>
      </GoogleSignInButton>
    </div>
    <RoomScanner v-model="scanOpen" @code="onScanned" />
  </div>
</template>

<style scoped>
.join {
  color: #fff;
  background: linear-gradient(135deg, #14918a 0%, #0f766e 55%, #0a3b38 100%);
  box-shadow: 0 12px 28px -16px rgb(15 118 110 / 0.8);
}
/* Scan to connect: same height and shape as Google's button beside it (32 px, in px like Google's: the page's rem is
   smaller on small phones, so h-8 would be 28 px there) */
.scan-btn {
  margin: 2px 0;
  color: #fff;
  background: linear-gradient(135deg, #14b8a6, #0f766e);
  box-shadow: 0 8px 20px -14px rgb(15 118 110 / 0.8);
  transition: filter 0.15s ease, transform 0.15s ease;
}
.scan-btn:hover { filter: brightness(1.07); }
.scan-btn:active { transform: scale(0.98); }
.scan-btn:disabled { opacity: 0.5; pointer-events: none; }
</style>
