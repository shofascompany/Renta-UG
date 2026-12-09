<script>
// Kept while the app is open, so going back a step still knows the email
let lastEmail = ''
</script>

<script setup>
import { computed, nextTick, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ArrowLeft, ArrowRight, House, Mail, LogIn, Loader2, UserRound, UserPlus, Sparkles, KeyRound, CircleAlert, Check } from '@lucide/vue'
import { useAuthStore } from '@/stores/auth'
import { useRentalStore } from '@/stores/rental'
import { loadPendingRoom, clearPendingRoom, roomTitle, formatRoomCode, claimProblem, isRoomCode } from '@/lib/roomCode'
import { passwordProblem, isPermanentEmail } from '@/lib/password'
import Logo from '@/components/Logo.vue'
import AuthBackground from '@/components/AuthBackground.vue'
import PasswordInput from '@/components/PasswordInput.vue'
import GoogleSignInButton from '@/components/GoogleSignInButton.vue'
import { googleButtonShown, pendingLink } from '@/lib/googleSignIn'

// /r/<code>/join: "Log in" on a room's welcome page (RoomWelcomeView). One thing at a time:
//   email     → we check it
//   password  → it has a tenant account: log in, then join the room straight away
//   new       → no account yet: choose a password (typed twice). The account is made at once (no emailed code),
//               it joins the room and goes to the dashboard, where the welcome tour starts
//   first     → their landlord already gave them app access: continue to create their password
// The step is in the address (?step=) so the phone's back button goes back one step.
const route = useRoute()
const router = useRouter()
const auth = useAuthStore()
const rental = useRentalStore()

const code = computed(() => String(route.params.code ?? ''))
const saved = loadPendingRoom()
const room = ref(saved && saved.code === code.value ? saved : null)
const title = computed(() => roomTitle(room.value) || `Room code ${formatRoomCode(code.value)}`)

// The welcome page checks the code first (and offers a signed-in tenant "Move into this room")
if (!isRoomCode(code.value) || !room.value || auth.isAuthenticated) router.replace({ name: 'room', params: { code: code.value } })

const STEPS = ['email', 'password', 'new', 'first']
const email = ref(lastEmail)
const error = ref('')
const busy = ref('')
const joinProblem = ref('') // logged in, but this room can't be joined: why
const step = computed(() => {
  const s = STEPS.includes(route.query.step) ? route.query.step : 'email'
  return s !== 'email' && !email.value ? 'email' : s
})
const go = (s) => router.push({ query: { step: s } })
const back = () => (window.history.state?.back ? router.back() : router.replace({ query: {} }))
watch(
  step,
  (s) => {
    error.value = ''
    nextTick(() => document.getElementById({ email: 'join-email', password: 'join-password', new: 'join-new-password' }[s])?.focus())
  },
  { flush: 'post' },
)

// ── 1. Email ──
const looksLikeEmail = (v) => /^[^\s@]+@[^\s@]+\.[a-z]{2,}$/i.test(v)
async function checkEmail() {
  const addr = email.value.trim().toLowerCase()
  error.value = ''
  if (!looksLikeEmail(addr)) return (error.value = 'Enter your full email address, like you@gmail.com.')
  busy.value = 'email'
  try {
    const status = await auth.emailStatus(addr)
    email.value = lastEmail = addr
    if (status === 'tenant') go('password')
    else if (status === 'not_found') go('new')
    else if (status === 'tenant_first_login') go('first')
    else if (status === 'landlord' || status === 'first_login') error.value = 'This email belongs to a landlord account. To join a room, use your own tenant email.'
    else if (status === 'suspended') error.value = 'This account has been suspended. Please contact Renta UG.'
    else error.value = "We couldn't check your email. Check your internet connection and try again."
  } finally {
    busy.value = ''
  }
}

// Logged in (or just signed up): into the room, then their dashboard
async function joinRoom() {
  busy.value = 'join'
  try {
    const res = await rental.claimRoom(code.value)
    if (['ok', 'already_renting', 'not_tenant'].includes(res.status)) clearPendingRoom()
    if (res.status !== 'ok') {
      joinProblem.value = claimProblem(res)
      return
    }
    lastEmail = ''
    router.replace(auth.home)
  } catch {
    router.replace(auth.home) // their dashboard offers the room again
  } finally {
    busy.value = ''
  }
}

// ── 1b. Or: Continue with Google, then into the room ──
const googleOk = googleButtonShown() // a placeholder until Google sign-in is switched on
// The Google email already has an account: its password (step 2a) first; Google is linked to it right after
const googleLinking = computed(() => step.value === 'password' && Boolean(pendingLink(email.value)))
function googleLink({ email: addr }) {
  email.value = lastEmail = addr
  password.value = ''
  go('password')
}

// ── 2a. Registered: password, then into the room ──
const password = ref('')
async function logIn() {
  if (!password.value) return (error.value = 'Enter your password.')
  error.value = ''
  busy.value = 'signin'
  try {
    await auth.signIn(email.value, password.value)
  } catch (e) {
    error.value = /invalid login/i.test(e.message) ? 'Incorrect password. Please try again.' : e.message
    busy.value = ''
    return
  }
  await joinRoom()
}

// ── 2b. New: a password, typed twice. The account is made at once, then into the room ──
const newPassword = ref('')
const confirmPassword = ref('')
const match = computed(() => {
  if (!confirmPassword.value) return ''
  if (confirmPassword.value === newPassword.value) return 'same'
  return confirmPassword.value.length >= newPassword.value.length ? 'different' : ''
})
async function signUp() {
  error.value = ''
  const weak = passwordProblem(newPassword.value, email.value)
  if (weak) return (error.value = weak)
  if (newPassword.value !== confirmPassword.value) return (error.value = "The two passwords don't match. Type the same password in both boxes.")
  busy.value = 'signup'
  try {
    await auth.signUp(email.value, newPassword.value)
  } catch (e) {
    error.value = e.message
    busy.value = ''
    return
  }
  await joinRoom()
}

// ── 2c. Their landlord gave them app access: create their password first (the dashboard then offers the room) ──
async function firstSignIn() {
  error.value = ''
  busy.value = 'first'
  try {
    await auth.firstLoginSignIn(email.value)
    router.push(auth.home) // the router sends them to "Create your password"
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = ''
  }
}

const heading = computed(() =>
  joinProblem.value
    ? { kicker: "You're logged in", title: "You couldn't join this room" }
    : {
        email: { kicker: 'Log in to join', title: title.value },
        password: { kicker: 'Welcome back', title: 'Enter your password' },
        new: { kicker: 'New here', title: 'Create a password' },
        first: { kicker: 'Welcome to Renta', title: 'Your account is ready' },
      }[step.value],
)
</script>

<template>
  <div class="relative flex min-h-dvh items-center justify-center px-4 py-10">
    <AuthBackground />
    <div v-if="room" class="relative z-10 w-full max-w-sm">
      <div class="mb-7 flex justify-center"><Logo :link="false" /></div>

      <div class="card overflow-hidden rounded-3xl border border-slate-200/80 bg-white shadow-xl shadow-slate-900/5">
        <!-- The room they are joining -->
        <div class="join relative flex items-center gap-3 px-4 py-3.5">
          <template v-if="!joinProblem">
            <button v-if="step !== 'email'" type="button" class="back" aria-label="Back" @click="back"><ArrowLeft class="size-4.5" /></button>
            <RouterLink v-else :to="{ name: 'room', params: { code } }" class="back" aria-label="Back to the room"><ArrowLeft class="size-4.5" /></RouterLink>
          </template>
          <div class="min-w-0 flex-1">
            <p class="text-xs font-medium text-white/75">You are joining</p>
            <p class="truncate font-semibold">{{ title }}</p>
          </div>
          <span class="flex size-10 shrink-0 items-center justify-center rounded-xl bg-white/15 ring-1 ring-white/25"><House class="size-5" /></span>
        </div>

        <div class="stage">
          <Transition :name="step === 'email' ? 'step-back' : 'step'" mode="out-in">
            <div :key="joinProblem ? 'problem' : step" class="px-6 pt-5 pb-6">
              <p class="text-xs font-semibold tracking-wide text-brand-700 uppercase">{{ heading.kicker }}</p>
              <h1 class="mt-1 text-2xl font-bold tracking-tight text-slate-900" :class="step === 'email' && !joinProblem && 'truncate'">{{ heading.title }}</h1>

              <!-- Logged in, but this room can't be joined -->
              <div v-if="joinProblem" class="mt-5">
                <div class="flex gap-3 rounded-2xl bg-amber-50 p-4 text-sm text-amber-800" role="alert">
                  <CircleAlert class="mt-0.5 size-4.5 shrink-0" />
                  <p>{{ joinProblem }}</p>
                </div>
                <RouterLink :to="auth.home" class="btn-primary mt-4 h-12 w-full">Go to my dashboard</RouterLink>
              </div>

              <!-- 1. Email (or Google) -->
              <div v-else-if="step === 'email'">
                <form class="mt-5" novalidate @submit.prevent="checkEmail">
                  <p v-if="room.reserved" class="mb-4 flex gap-2.5 rounded-2xl bg-sky-50 p-3 text-sm text-sky-800">
                    <UserRound class="mt-0.5 size-4 shrink-0" />
                    <span>Your landlord has added the tenant of this room. If that is you, use the <strong>same email</strong> you gave your landlord.</span>
                  </p>
                  <label class="label" for="join-email">Your email</label>
                  <div class="relative">
                    <Mail class="pointer-events-none absolute top-1/2 left-3.5 size-4.5 -translate-y-1/2 text-slate-400" />
                    <input
                      id="join-email"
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
                  <p class="mt-2 text-xs text-slate-500">New or already registered, start with your email.</p>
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
                  <GoogleSignInButton class="mt-4" :disabled="Boolean(busy)" @busy="busy = $event ? 'google' : ''" @done="joinRoom" @link-required="googleLink" />
                </template>
              </div>

              <!-- 2a. Registered: password -->
              <form v-else-if="step === 'password'" class="mt-3" novalidate @submit.prevent="logIn">
                <button type="button" class="who" @click="back"><Mail class="size-3.5 shrink-0" /><span class="truncate">{{ email }}</span><span class="who-change">Change</span></button>
                <p v-if="googleLinking" class="mt-3 rounded-2xl bg-sky-50 p-3 text-sm text-sky-800">
                  You already have a Renta account with this email. Enter its password: your Google account is then linked to it, so next time Continue with Google works too.
                </p>
                <div class="mt-5 flex items-center justify-between">
                  <label class="label" for="join-password">Password</label>
                  <RouterLink :to="{ name: 'forgot-password', query: { email } }" class="mb-1.5 text-xs font-medium text-brand-600 hover:text-brand-700">Forgot password?</RouterLink>
                </div>
                <PasswordInput id="join-password" v-model="password" placeholder="••••••••" autocomplete="current-password" />
                <input type="email" class="sr-only" :value="email" autocomplete="username" tabindex="-1" aria-hidden="true" readonly />
                <p v-if="error" class="form-error mt-4" role="alert">{{ error }}</p>
                <button type="submit" class="btn-primary mt-5 h-12 w-full" :disabled="Boolean(busy)" :data-busy="Boolean(busy)">
                  <template v-if="busy === 'signin'"><Loader2 class="size-4.5 animate-spin" /> Logging in…</template>
                  <template v-else-if="busy === 'join'"><Loader2 class="size-4.5 animate-spin" /> Opening your room…</template>
                  <template v-else><LogIn class="size-4.5" /> Log in and join</template>
                </button>
              </form>

              <!-- 2b. New: a password, typed twice -->
              <form v-else-if="step === 'new'" class="mt-3" novalidate @submit.prevent="signUp">
                <button type="button" class="who" @click="back"><Mail class="size-3.5 shrink-0" /><span class="truncate">{{ email }}</span><span class="who-change">Change</span></button>
                <p class="mt-3 flex gap-2 text-sm text-slate-600"><Sparkles class="mt-0.5 size-4 shrink-0 text-brand-600" /> No account uses this email yet. Choose a password and you join this room straight away.</p>
                <input type="email" class="sr-only" :value="email" autocomplete="username" tabindex="-1" aria-hidden="true" readonly />
                <div class="mt-5 space-y-4">
                  <div>
                    <label class="label" for="join-new-password">Password</label>
                    <PasswordInput id="join-new-password" v-model="newPassword" autocomplete="new-password" :rules="!isPermanentEmail(email)" />
                  </div>
                  <div>
                    <label class="label" for="join-confirm-password">Confirm password</label>
                    <PasswordInput id="join-confirm-password" v-model="confirmPassword" autocomplete="new-password" />
                    <p v-if="match === 'same'" class="mt-1.5 flex items-center gap-1.5 text-xs font-medium text-emerald-700"><Check class="size-3.5" /> The passwords match</p>
                    <p v-else-if="match === 'different'" class="mt-1.5 text-xs font-medium text-red-600">The passwords don't match</p>
                  </div>
                </div>
                <p v-if="error" class="form-error mt-4" role="alert">
                  {{ error }}
                  <RouterLink v-if="/already exists/i.test(error)" :to="{ name: 'login', query: { room: code } }" class="font-semibold underline">Log in</RouterLink>
                </p>
                <button type="submit" class="btn-primary mt-5 h-12 w-full" :disabled="Boolean(busy)" :data-busy="Boolean(busy)">
                  <template v-if="busy === 'signup'"><Loader2 class="size-4.5 animate-spin" /> Creating your account…</template>
                  <template v-else-if="busy === 'join'"><Loader2 class="size-4.5 animate-spin" /> Opening your room…</template>
                  <template v-else><UserPlus class="size-4.5" /> Create account and join</template>
                </button>
                <p class="mt-3 text-center text-xs leading-relaxed text-slate-500">
                  By creating your account you agree to the
                  <RouterLink to="/terms?for=tenant&only=1" target="_blank" class="font-medium text-brand-700">Terms</RouterLink> and
                  <RouterLink to="/privacy?for=tenant&only=1" target="_blank" class="font-medium text-brand-700">Privacy policy</RouterLink>.
                </p>
              </form>

              <!-- 2c. Their landlord gave them app access -->
              <div v-else-if="step === 'first'" class="mt-3">
                <button type="button" class="who" @click="back"><Mail class="size-3.5 shrink-0" /><span class="truncate">{{ email }}</span><span class="who-change">Change</span></button>
                <p class="mt-4 text-sm leading-relaxed text-slate-600">
                  Your landlord has already set up your account. Create your password next; your dashboard then lets you join this room.
                </p>
                <p v-if="error" class="form-error mt-4" role="alert">{{ error }}</p>
                <button type="button" class="btn-primary mt-5 h-12 w-full" :disabled="Boolean(busy)" :data-busy="busy === 'first'" @click="firstSignIn">
                  <template v-if="busy === 'first'"><Loader2 class="size-4.5 animate-spin" /> One moment…</template>
                  <template v-else><KeyRound class="size-4.5" /> Create my password</template>
                </button>
              </div>
            </div>
          </Transition>
        </div>
        <p class="border-t border-slate-100 py-3 text-center font-mono text-xs tracking-wider text-slate-400">Room code {{ formatRoomCode(code) }}</p>
      </div>
    </div>
  </div>
</template>

<style scoped>
.card { animation: card-in 0.45s cubic-bezier(0.22, 1, 0.36, 1) backwards; }
@keyframes card-in { from { opacity: 0; transform: translateY(12px); } }

/* The room: literal colours, the same in light and dark mode */
.join { color: #fff; background: linear-gradient(135deg, #14918a 0%, #0f766e 55%, #0a3b38 100%); }
.back { display: grid; place-items: center; width: 2.25rem; height: 2.25rem; flex-shrink: 0; border-radius: 0.75rem; color: #fff; background: rgb(255 255 255 / 0.12); transition: background-color 0.15s ease; }
.back:hover { background: rgb(255 255 255 / 0.22); }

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
