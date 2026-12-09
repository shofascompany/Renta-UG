<script>
// Kept while the app is open, so going back a step still knows the email
let lastEmail = ''
</script>

<script setup>
import { computed, nextTick, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ArrowLeft, ArrowRight, House, Mail, Loader2, Sparkles, UserPlus, Check } from '@lucide/vue'
import { useAuthStore } from '@/stores/auth'
import { useRentalStore } from '@/stores/rental'
import { loadPendingRoom, savePendingRoom, clearPendingRoom, isRoomCode, formatRoomCode, roomTitle } from '@/lib/roomCode'
import { passwordProblem, isPermanentEmail } from '@/lib/password'
import Logo from '@/components/Logo.vue'
import AuthBackground from '@/components/AuthBackground.vue'
import AuthCornerLink from '@/components/AuthCornerLink.vue'
import PasswordInput from '@/components/PasswordInput.vue'
import GoogleSignInButton from '@/components/GoogleSignInButton.vue'
import { googleButtonShown } from '@/lib/googleSignIn'

// /signup ("Get started"). One thing at a time, like a room's Log in (RoomJoinView):
//   email → we check it. Already has an account → the Log in page, with the email filled in.
//   new   → a password, typed twice. The account is made at once (no emailed code) and they go straight to their
//           dashboard, where the welcome tour starts.
// The step is in the address (?step=) so the phone's back button goes back one step.
const auth = useAuthStore()
const rental = useRentalStore()
const router = useRouter()
const route = useRoute()

// Came from a room's QR code (the Log in page with a new email): the new account joins that room straight away
const joining = ref(
  (() => {
    const q = String(route.query.room ?? '')
    const saved = loadPendingRoom()
    if (saved && (!q || saved.code === q)) return saved
    if (!isRoomCode(q)) return null
    savePendingRoom({ code: q, name: '', house: '' })
    return loadPendingRoom() ?? { code: q, name: '', house: '' }
  })(),
)
function notJoining() {
  clearPendingRoom()
  joining.value = null
  router.replace({ query: { ...route.query, room: undefined } })
}

const looksLikeEmail = (v) => /^[^\s@]+@[^\s@]+\.[a-z]{2,}$/i.test(v)
// The email typed on the Log in page (a new email goes on to here)
if (typeof route.query.email === 'string' && looksLikeEmail(route.query.email)) lastEmail = route.query.email.trim().toLowerCase()
const email = ref(lastEmail)
const error = ref('')
const busy = ref('')
const step = computed(() => (route.query.step === 'new' && email.value ? 'new' : 'email'))
const back = () => (window.history.state?.back ? router.back() : router.replace({ query: { ...route.query, step: undefined } }))
// "Change" on their email: back to the email step (from the Log in page there is none before this one)
const changeEmail = () => (route.query.email ? router.replace({ query: { ...route.query, email: undefined, step: undefined } }) : back())
watch(
  step,
  (s) => {
    error.value = ''
    nextTick(() => document.getElementById(s === 'new' ? 'signup-password' : 'signup-email')?.focus())
  },
  { flush: 'post' },
)

// ── 1. Email ──
async function checkEmail() {
  const addr = email.value.trim().toLowerCase()
  error.value = ''
  if (!looksLikeEmail(addr)) return (error.value = 'Enter your full email address, like you@gmail.com.')
  busy.value = 'email'
  try {
    const status = await auth.emailStatus(addr)
    email.value = lastEmail = addr
    if (status === 'not_found') router.push({ query: { ...route.query, email: undefined, step: 'new' } })
    else if (['tenant', 'landlord', 'first_login', 'tenant_first_login'].includes(status)) {
      // Already registered: log in instead, with this email filled in
      router.push({ name: 'login', query: { email: addr, known: '1', ...(joining.value ? { room: joining.value.code } : {}) } })
    } else if (status === 'suspended') error.value = 'This account has been suspended. Please contact Renta UG.'
    else error.value = "We couldn't check your email. Check your internet connection and try again."
  } finally {
    busy.value = ''
  }
}

// ── 2. New: a password, typed twice ──
const password = ref('')
const confirmPassword = ref('')
const match = computed(() => {
  if (!confirmPassword.value) return ''
  if (confirmPassword.value === password.value) return 'same'
  return confirmPassword.value.length >= password.value.length ? 'different' : ''
})
async function create() {
  error.value = ''
  const weak = passwordProblem(password.value, email.value)
  if (weak) return (error.value = weak)
  if (password.value !== confirmPassword.value) return (error.value = "The two passwords don't match. Type the same password in both boxes.")
  busy.value = 'create'
  try {
    await auth.signUp(email.value, password.value)
  } catch (e) {
    error.value = e.message
    busy.value = ''
    return
  }
  if (joining.value) await joinRoom()
  lastEmail = ''
  router.replace(auth.home)
}

// ── Or: Continue with Google (a new Google account is made and signed in at once) ──
const googleOk = googleButtonShown() // a placeholder until Google sign-in is switched on
async function afterGoogle() {
  if (joining.value) await joinRoom()
  lastEmail = ''
  router.replace(auth.home)
}
// The Google email already has an account: the Log in page, where its password links Google to it
function googleLink({ email: addr }) {
  router.push({ name: 'login', query: { email: addr, link: 'google', ...(joining.value ? { room: joining.value.code } : {}) } })
}

// The new account goes into the room from the QR code. Anything that goes wrong stays on this device: their
// dashboard offers the room again and says why.
async function joinRoom() {
  try {
    const res = await rental.claimRoom(joining.value.code)
    if (['ok', 'already_renting', 'not_tenant'].includes(res.status)) clearPendingRoom()
  } catch {
    /* their dashboard offers the room again */
  }
}
</script>

<template>
  <div class="relative flex min-h-dvh items-center justify-center px-4 py-10">
    <AuthBackground />
    <AuthCornerLink to="/"><House class="size-4" aria-hidden="true" /> Home</AuthCornerLink>
    <div class="relative z-10 w-full max-w-sm">
      <div class="mb-7 flex justify-center"><Logo /></div>

      <div class="card overflow-hidden rounded-3xl border border-slate-200/80 bg-white shadow-xl shadow-slate-900/5">
        <!-- Joining a room from its QR code -->
        <div v-if="joining" class="join flex items-center gap-3 px-4 py-3.5">
          <span class="flex size-10 shrink-0 items-center justify-center rounded-xl bg-white/15 ring-1 ring-white/25"><House class="size-5" /></span>
          <div class="min-w-0 flex-1">
            <p class="text-xs font-medium text-white/75">You are joining</p>
            <p class="truncate font-semibold">{{ roomTitle(joining) || `Room code ${formatRoomCode(joining.code)}` }}</p>
          </div>
          <button type="button" class="shrink-0 rounded-full bg-white/15 px-2.5 py-1 text-xs font-medium hover:bg-white/25" @click="notJoining">Not me</button>
        </div>

        <div class="stage">
          <Transition :name="step === 'email' ? 'step-back' : 'step'" mode="out-in">
            <div :key="step" class="px-6 pt-6 pb-6">
              <!-- 1. Email (or Google) -->
              <div v-if="step === 'email'">
                <form novalidate @submit.prevent="checkEmail">
                  <p class="text-xs font-semibold tracking-wide text-brand-700 uppercase">Get started</p>
                  <h1 class="mt-1 text-2xl font-bold tracking-tight text-slate-900">What's your email?</h1>
                  <p class="mt-1.5 text-sm text-slate-500">New here or already registered, it starts with your email.</p>
                  <label class="label mt-5" for="signup-email">Your email</label>
                  <div class="relative">
                    <Mail class="pointer-events-none absolute top-1/2 left-3.5 size-4.5 -translate-y-1/2 text-slate-400" />
                    <input
                      id="signup-email"
                      v-model="email"
                      type="email"
                      inputmode="email"
                      class="input pl-10"
                      placeholder="you@gmail.com"
                      autocomplete="email"
                      autocapitalize="off"
                      spellcheck="false"
                      :disabled="busy === 'email'"
                      autofocus
                    />
                  </div>
                  <p v-if="error" class="form-error mt-4" role="alert">{{ error }}</p>
                  <button type="submit" class="btn-primary mt-5 h-12 w-full" :disabled="Boolean(busy)" :data-busy="busy === 'email'">
                    <template v-if="busy === 'email'"><Loader2 class="size-4.5 animate-spin" /> Checking…</template>
                    <template v-else>Continue <ArrowRight class="size-4.5" /></template>
                  </button>
                </form>
                <template v-if="googleOk">
                  <div class="mt-5 flex items-center gap-3 text-xs font-medium text-slate-400" aria-hidden="true">
                    <span class="h-px flex-1 bg-slate-200" /> or <span class="h-px flex-1 bg-slate-200" />
                  </div>
                  <GoogleSignInButton class="mt-4" context="signup" :disabled="Boolean(busy)" @busy="busy = $event ? 'google' : ''" @done="afterGoogle" @link-required="googleLink" />
                </template>
              </div>

              <!-- 2. New: a password, typed twice -->
              <form v-else novalidate @submit.prevent="create">
                <p class="text-xs font-semibold tracking-wide text-brand-700 uppercase">New here</p>
                <h1 class="mt-1 text-2xl font-bold tracking-tight text-slate-900">Create a password</h1>
                <button type="button" class="who mt-3" @click="changeEmail"><Mail class="size-3.5 shrink-0" /><span class="truncate">{{ email }}</span><span class="who-change">Change</span></button>
                <p class="mt-3 flex gap-2 text-sm text-slate-600">
                  <Sparkles class="mt-0.5 size-4 shrink-0 text-brand-600" />
                  <span>No account uses this email yet. Choose a password and you're in{{ joining ? ', in this room' : '' }}.</span>
                </p>
                <input type="email" class="sr-only" :value="email" autocomplete="username" tabindex="-1" aria-hidden="true" readonly />
                <div class="mt-5 space-y-4">
                  <div>
                    <label class="label" for="signup-password">Password</label>
                    <PasswordInput id="signup-password" v-model="password" autocomplete="new-password" :rules="!isPermanentEmail(email)" />
                  </div>
                  <div>
                    <label class="label" for="signup-confirm">Confirm password</label>
                    <PasswordInput id="signup-confirm" v-model="confirmPassword" autocomplete="new-password" />
                    <p v-if="match === 'same'" class="mt-1.5 flex items-center gap-1.5 text-xs font-medium text-emerald-700"><Check class="size-3.5" /> The passwords match</p>
                    <p v-else-if="match === 'different'" class="mt-1.5 text-xs font-medium text-red-600">The passwords don't match</p>
                  </div>
                </div>
                <p v-if="error" class="form-error mt-4" role="alert">
                  {{ error }}
                  <RouterLink v-if="/already exists/i.test(error)" :to="{ name: 'login', query: { email, known: '1' } }" class="font-semibold underline">Log in</RouterLink>
                </p>
                <button type="submit" class="btn-primary mt-5 h-12 w-full" :disabled="Boolean(busy)" :data-busy="busy === 'create'">
                  <template v-if="busy === 'create'"><Loader2 class="size-4.5 animate-spin" /> Creating your account…</template>
                  <template v-else><UserPlus class="size-4.5" /> Create my account</template>
                </button>
                <p class="mt-3 text-center text-xs leading-relaxed text-slate-500">
                  By creating your account you agree to the
                  <RouterLink to="/terms?for=tenant&only=1" target="_blank" class="font-medium text-brand-700">Terms</RouterLink> and
                  <RouterLink to="/privacy?for=tenant&only=1" target="_blank" class="font-medium text-brand-700">Privacy policy</RouterLink>.
                </p>
              </form>
            </div>
          </Transition>
        </div>
      </div>

      <p class="mt-6 text-center text-sm text-slate-500">
        Already have an account?
        <RouterLink :to="{ name: 'login', query: joining ? { room: joining.code } : {} }" class="font-medium text-brand-600 hover:text-brand-700">Log in</RouterLink>
      </p>
    </div>
  </div>
</template>

<style scoped>
.card { animation: card-in 0.45s cubic-bezier(0.22, 1, 0.36, 1) backwards; }
@keyframes card-in { from { opacity: 0; transform: translateY(12px); } }

/* A room from its QR code: literal colours, the same in light and dark mode */
.join { color: #fff; background: linear-gradient(135deg, #14918a 0%, #0f766e 55%, #0a3b38 100%); }

/* Their email, with "Change" */
.who {
  display: inline-flex; max-width: 100%; align-items: center; gap: 0.4rem; border-radius: 999px; padding: 0.35rem 0.4rem 0.35rem 0.75rem;
  font-size: 0.8rem; font-weight: 500; color: var(--color-slate-700); background: var(--color-slate-100); transition: background-color 0.15s ease;
}
.who:hover { background: var(--color-slate-200); }
.who-change { flex-shrink: 0; border-radius: 999px; padding: 0.1rem 0.55rem; font-size: 0.72rem; font-weight: 600; color: var(--color-brand-700); background: var(--color-white); }

/* One step at a time: forward slides in from the right, back from the left */
.stage { overflow: hidden; }
.step-enter-active, .step-leave-active, .step-back-enter-active, .step-back-leave-active { transition: opacity 0.22s ease, transform 0.28s cubic-bezier(0.22, 1, 0.36, 1); }
.step-enter-from, .step-back-leave-to { opacity: 0; transform: translateX(24px); }
.step-leave-to, .step-back-enter-from { opacity: 0; transform: translateX(-24px); }

@media (prefers-reduced-motion: reduce) {
  .card { animation: none; }
  .step-enter-active, .step-leave-active, .step-back-enter-active, .step-back-leave-active { transition: opacity 0.15s ease; }
  .step-enter-from, .step-leave-to, .step-back-enter-from, .step-back-leave-to { transform: none; }
}
</style>
