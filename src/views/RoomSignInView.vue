<script setup>
import { computed, nextTick, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ArrowLeft, House, Mail, Loader2, LogIn, Phone } from '@lucide/vue'
import { api } from '@/lib/api'
import { useAuthStore } from '@/stores/auth'
import { isRoomCode, formatRoomCode, roomTitle, clearPendingRoom } from '@/lib/roomCode'
import { googleButtonShown } from '@/lib/googleSignIn'
import Logo from '@/components/Logo.vue'
import AuthBackground from '@/components/AuthBackground.vue'
import PasswordInput from '@/components/PasswordInput.vue'
import GoogleSignInButton from '@/components/GoogleSignInButton.vue'

// /r/<code>/sign-in: "Sign in" on the welcome page of a room that already has a tenant with an account
// (RoomWelcomeView). It shows whose account it is (its email, partly hidden: anyone can scan the sticker) and asks only
// for that account's password (server/room.js, /api/room/enter), or the tenant's own Google account
// (server/googleAuth.js, step 'room'). Right: signed in, straight to their dashboard. Wrong: refused, nobody is signed
// in. Their Google account not linked yet: they type the password once here, then Google is linked (next time Google
// alone is enough). A tenant with no email yet signs in with their phone number on the Log in page instead.
const route = useRoute()
const router = useRouter()
const auth = useAuthStore()

const code = computed(() => String(route.params.code ?? ''))
const fromWelcome = window.history.state?.room ? window.history.state : null // what the welcome page passed along
const room = ref(fromWelcome?.room ?? null)
const tenantEmail = ref(fromWelcome?.email ?? null) // partly hidden, e.g. am•••••@gmail.com
const known = ref(Boolean(fromWelcome)) // we know the account (false only when looking it up failed)
const checking = ref(false)
const title = computed(() => roomTitle(room.value) || `Room code ${formatRoomCode(code.value)}`)
const tenantIn = computed(() => auth.isAuthenticated && auth.isTenant)
const noEmail = computed(() => known.value && !tenantEmail.value) // they sign in with their phone number

const toWelcome = () => router.replace({ name: 'room', params: { code: code.value } })
const focusPassword = () => nextTick(() => document.getElementById('room-sign-in-password')?.focus())

// Landlords and the main admin have nothing to sign in to here: the welcome page tells them so
if (!isRoomCode(code.value) || (auth.isAuthenticated && (auth.isLandlord || auth.isSuperadmin))) toWelcome()
else if (fromWelcome) focusPassword()
else lookUp()

// Opened directly (not from the welcome page): this page is only for a room whose tenant has an account
async function lookUp() {
  checking.value = true
  try {
    const res = await api('/api/room/open', { code: code.value })
    if (res.status !== 'taken' || res.mine === true) return toWelcome() // the welcome page shows what to do instead
    room.value = res.room ?? null
    tenantEmail.value = res.email ?? null
    known.value = true
  } catch {
    /* offline or the server is down: the password box still shows; signing in says what went wrong */
  } finally {
    checking.value = false
  }
  focusPassword()
}

const password = ref('')
const busy = ref(false)
const error = ref('')

async function signIn() {
  error.value = ''
  if (!password.value) return (error.value = 'Enter your password.')
  busy.value = true
  try {
    const res = await auth.roomSignIn(code.value, password.value)
    if (res !== 'ok') return toWelcome() // nobody with an account lives here any more: show the room as it is now
    clearPendingRoom()
    router.replace(auth.home)
  } catch (e) {
    error.value = e.message
    password.value = ''
  } finally {
    busy.value = false
  }
}

// ── Or: Continue with Google (only the tenant's own Google account) ──
const googleOk = googleButtonShown() // a placeholder until Google sign-in is switched on; none in the store app
const googleBusy = ref(false)
const linking = ref(false) // their Google account isn't linked yet: the password once, then it is
function afterGoogle(res) {
  if (res?.status !== 'signed_in') return toWelcome() // nobody with an account lives here any more
  clearPendingRoom()
  router.replace(auth.home)
}
function googleLink() {
  linking.value = true
  password.value = ''
  error.value = ''
  focusPassword()
}
</script>

<template>
  <div class="relative flex min-h-dvh items-center justify-center px-4 py-10">
    <AuthBackground />
    <div class="relative z-10 w-full max-w-sm">
      <div class="mb-7 flex justify-center"><Logo :link="false" /></div>

      <div v-if="checking" class="text-center" role="status">
        <Loader2 class="mx-auto size-8 animate-spin text-brand-600" />
        <p class="mt-4 font-medium text-slate-900">Opening your room…</p>
      </div>

      <div v-else class="card overflow-hidden rounded-3xl border border-slate-200/80 bg-white shadow-xl shadow-slate-900/5">
        <!-- The room they are signing in to -->
        <div class="head relative flex items-center gap-3 px-4 py-3.5">
          <RouterLink :to="{ name: 'room', params: { code } }" class="back" aria-label="Back to the room"><ArrowLeft class="size-4.5" /></RouterLink>
          <div class="min-w-0 flex-1">
            <p class="text-xs font-medium text-white/75">Your room</p>
            <p class="truncate font-semibold">{{ title }}</p>
          </div>
          <span class="flex size-10 shrink-0 items-center justify-center rounded-xl bg-white/15 ring-1 ring-white/25"><House class="size-5" /></span>
        </div>

        <div class="px-6 pt-5 pb-6">
          <p class="text-xs font-semibold tracking-wide text-brand-700 uppercase">The tenant who lives here</p>
          <h1 class="mt-1 text-2xl font-bold tracking-tight text-slate-900">Sign in</h1>

          <!-- No email on their account yet: they sign in with their phone number -->
          <template v-if="noEmail">
            <div class="mt-4 flex gap-3 rounded-2xl bg-amber-50 p-4 text-sm text-amber-800" data-room-no-email>
              <Phone class="mt-0.5 size-4.5 shrink-0" />
              <p>The tenant who lives here has no email on their account yet, so they sign in with their phone number on the Log in page.</p>
            </div>
            <RouterLink to="/login" class="btn-primary mt-5 h-12 w-full">Go to Log in</RouterLink>
          </template>

          <template v-else>
            <!-- Whose account: its email (partly hidden), then only its password -->
            <div v-if="tenantEmail" class="account mt-4" data-room-account>
              <span class="account-icon"><Mail class="size-4.5" /></span>
              <div class="min-w-0">
                <p class="text-xs text-slate-500">Signing in to</p>
                <p class="truncate font-semibold text-slate-900">{{ tenantEmail }}</p>
              </div>
            </div>
            <p class="mt-3 text-sm leading-relaxed text-slate-500">
              Enter the password of this account{{ googleOk ? ', or use its Google account' : '' }}. Only the tenant who lives in this room can sign in here.
            </p>
            <p v-if="tenantIn" class="mt-3 rounded-2xl bg-slate-50 p-3 text-xs leading-relaxed text-slate-600">
              This phone is signed in as <strong class="text-slate-800">{{ auth.user?.name }}</strong>. Signing in here switches it to the account of the tenant who lives here.
            </p>
            <p v-if="linking" class="mt-3 rounded-2xl bg-sky-50 p-3 text-sm text-sky-800" data-room-google-link>
              Your Google account isn't linked to this account yet. Enter its password once: Google is then linked, so next time Continue with Google works too.
            </p>

            <form class="mt-5" novalidate data-room-sign-in @submit.prevent="signIn">
              <div class="flex items-center justify-between">
                <label class="label" for="room-sign-in-password">Password</label>
                <RouterLink :to="{ name: 'forgot-password' }" class="mb-1.5 text-xs font-medium text-brand-600 hover:text-brand-700">Forgot password?</RouterLink>
              </div>
              <PasswordInput id="room-sign-in-password" v-model="password" placeholder="••••••••" autocomplete="current-password" />

              <p v-if="error" class="form-error mt-4" role="alert">{{ error }}</p>
              <button type="submit" class="btn-primary mt-5 h-12 w-full" :disabled="busy || googleBusy" :data-busy="busy">
                <template v-if="busy"><Loader2 class="size-4.5 animate-spin" /> Checking…</template>
                <template v-else><LogIn class="size-4.5" /> Sign in</template>
              </button>
            </form>

            <!-- Or: their own Google account -->
            <template v-if="googleOk">
              <div class="mt-5 flex items-center gap-3 text-xs font-medium text-slate-400" aria-hidden="true">
                <span class="h-px flex-1 bg-slate-200" /> or <span class="h-px flex-1 bg-slate-200" />
              </div>
              <GoogleSignInButton
                class="mt-4"
                mode="room"
                :room="code"
                :terms="false"
                :disabled="busy"
                @busy="googleBusy = $event"
                @done="afterGoogle"
                @link-required="googleLink"
              />
            </template>
          </template>
        </div>
        <p class="border-t border-slate-100 py-3 text-center font-mono text-xs tracking-wider text-slate-400">Room code {{ formatRoomCode(code) }}</p>
      </div>
    </div>
  </div>
</template>

<style scoped>
.card { animation: card-in 0.45s cubic-bezier(0.22, 1, 0.36, 1) backwards; }
@keyframes card-in { from { opacity: 0; transform: translateY(12px); } }
@media (prefers-reduced-motion: reduce) { .card { animation: none; } }

/* The room: literal colours, the same in light and dark mode */
.head { color: #fff; background: linear-gradient(135deg, #14918a 0%, #0f766e 55%, #0a3b38 100%); }
.back { display: grid; place-items: center; width: 2.25rem; height: 2.25rem; flex-shrink: 0; border-radius: 0.75rem; color: #fff; background: rgb(255 255 255 / 0.12); transition: background-color 0.15s ease; }
.back:hover { background: rgb(255 255 255 / 0.22); }

/* Whose account it is */
.account { display: flex; align-items: center; gap: 0.75rem; border-radius: 1rem; padding: 0.75rem; background: var(--color-slate-50); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
.account-icon { display: grid; place-items: center; width: 2.25rem; height: 2.25rem; flex-shrink: 0; border-radius: 0.75rem; color: var(--color-brand-700); background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
</style>
