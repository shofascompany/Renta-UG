<script setup>
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { House, MapPin, Wallet, UserRound, Lock, CircleAlert, Loader2, ScanLine, Eye, Sparkles, LogIn } from '@lucide/vue'
import { api } from '@/lib/api'
import { useAuthStore } from '@/stores/auth'
import { useRentalStore } from '@/stores/rental'
import { formatUGX } from '@/utils/format'
import { isRoomCode, formatRoomCode, savePendingRoom, clearPendingRoom, claimProblem } from '@/lib/roomCode'
import Logo from '@/components/Logo.vue'
import AuthBackground from '@/components/AuthBackground.vue'
import RoomScanner from '@/components/RoomScanner.vue'

// /r/<8-digit code>: what the QR code on a house or room opens. A welcome to that room, with Cancel and "Log in" side
// by side (RoomJoinView: email → password, or a new password for a new email). A new account joins the room as soon as
// it is made. A room that already has a tenant with an account opens only for that tenant: Cancel and "Sign in"
// (RoomSignInView: it shows whose account it is and asks only for its password, or their Google account), then their
// dashboard; anyone else is refused. /r on its own: scan or type a room code.
const route = useRoute()
const router = useRouter()
const auth = useAuthStore()
const rental = useRentalStore()

const code = computed(() => String(route.params.code ?? ''))
const state = ref('checking') // enter | checking | ok | reserved | taken | invalid | locked | blank | retired | error
const room = ref(null)
const mine = ref(false) // taken, and the one signed in on this phone is the tenant who lives there
const tenantEmail = ref(null) // taken: the email of the tenant's account, partly hidden (null: they have none yet)
const minutes = ref(15)
const problem = ref('') // e.g. the database update hasn't been run yet
const scanOpen = ref(false)
const joinBusy = ref(false)
const joinError = ref('')

const staff = computed(() => auth.isAuthenticated && (auth.isLandlord || auth.isSuperadmin))
const tenantIn = computed(() => auth.isAuthenticated && auth.isTenant)
const open = computed(() => state.value === 'ok' || state.value === 'reserved')
const houseLine = computed(() => (room.value?.house && room.value.house !== room.value.name ? room.value.house : ''))

async function look() {
  joinError.value = ''
  room.value = null
  mine.value = false
  tenantEmail.value = null
  if (!code.value) return (state.value = 'enter')
  if (!isRoomCode(code.value)) return (state.value = 'invalid')
  state.value = 'checking'
  try {
    const res = await api('/api/room/open', { code: code.value })
    room.value = res.room ?? null
    mine.value = res.status === 'taken' && res.mine === true
    tenantEmail.value = res.status === 'taken' ? (res.email ?? null) : null
    minutes.value = res.minutes ?? 15
    state.value = ['ok', 'reserved', 'taken', 'invalid', 'locked', 'blank', 'retired'].includes(res.status) ? res.status : 'error'
  } catch (e) {
    problem.value = /database/i.test(e?.message ?? '') ? e.message : ''
    state.value = 'error'
  }
}
watch(code, look, { immediate: true })

// The main admin scanning a sticker with the phone's own camera: straight to setting it up (or seeing its room)
watch(
  [code, () => auth.isSuperadmin],
  ([c, admin]) => admin && isRoomCode(c) && router.replace(`/admin2026/room-codes/sticker/${c}`),
  { immediate: true },
)

const remember = () =>
  savePendingRoom({ code: code.value, name: room.value?.name ?? '', house: houseLine.value, reserved: state.value === 'reserved' })

// Log in: their email first (RoomJoinView), then a password or the first-time sign-up
function logIn() {
  remember()
  router.push({ name: 'room-join', params: { code: code.value } })
}

// Already signed in as a tenant (moved out of their last place): join this room now
async function joinNow() {
  joinBusy.value = true
  joinError.value = ''
  try {
    const res = await rental.claimRoom(code.value)
    if (res.status !== 'ok') throw new Error(claimProblem(res))
    clearPendingRoom()
    router.replace(auth.home)
  } catch (e) {
    joinError.value = e.message
  } finally {
    joinBusy.value = false
  }
}

// The room already has a tenant with an account: "Sign in" opens its own page for the password of their account.
// The room's name and the account's (partly hidden) email go along, so that page shows them at once.
function signIn() {
  const r = room.value ?? {}
  router.push({
    name: 'room-sign-in',
    params: { code: code.value },
    state: { room: { name: r.name ?? '', house: r.house ?? '' }, email: tenantEmail.value },
  })
}

// Cancel: not this room. Signed in: back to their dashboard; otherwise the start page (in the app: Log in).
function cancel() {
  clearPendingRoom()
  router.replace(auth.isAuthenticated ? auth.home : '/')
}

const onScanned = (c) => router.replace({ name: 'room', params: { code: c } })
</script>

<template>
  <div class="relative flex min-h-dvh items-center justify-center px-4 py-10">
    <AuthBackground />
    <div class="relative z-10 w-full max-w-sm">
      <div class="mb-8 flex justify-center"><Logo :link="false" /></div>

      <!-- /r: no code yet -->
      <div v-if="state === 'enter'" class="text-center">
        <span class="mx-auto flex size-14 items-center justify-center rounded-2xl bg-brand-50 text-brand-600"><ScanLine class="size-7" /></span>
        <h1 class="mt-4 text-2xl font-semibold tracking-tight text-slate-900">Join your new home</h1>
        <p class="mt-2 text-sm text-slate-500">Scan the QR code in the house or room, or type its 8-digit room code.</p>
        <button type="button" class="btn-primary mt-6 h-12 w-full" @click="scanOpen = true"><ScanLine class="size-5" /> Scan or type the room code</button>
        <RouterLink to="/login" class="mt-4 inline-flex items-center gap-1.5 text-sm font-medium text-slate-500 hover:text-slate-800"><LogIn class="size-4" /> Log in</RouterLink>
      </div>

      <div v-else-if="state === 'checking'" class="text-center" role="status">
        <Loader2 class="mx-auto size-8 animate-spin text-brand-600" />
        <p class="mt-4 font-medium text-slate-900">Opening your room…</p>
      </div>

      <!-- The room -->
      <div v-else-if="room && (open || state === 'taken')" class="card-in overflow-hidden rounded-3xl border border-slate-200/80 bg-white shadow-xl shadow-slate-900/5">
        <div class="welcome relative px-6 pt-8 pb-7 text-center text-white">
          <span class="mx-auto flex size-14 items-center justify-center rounded-2xl bg-white/15 ring-1 ring-white/25"><House class="size-7" /></span>
          <p class="mt-4 text-sm font-medium text-white/80">{{ mine ? 'Your room' : state === 'taken' ? 'This is' : 'Welcome to' }}</p>
          <h1 class="mt-0.5 text-3xl font-bold tracking-tight">{{ room.name }}</h1>
          <p v-if="houseLine" class="mt-1 text-base font-medium text-white/90">{{ houseLine }}</p>
        </div>

        <dl class="divide-y divide-slate-100 text-sm">
          <div v-if="room.location" class="flex items-center gap-3 px-5 py-3"><MapPin class="size-4 shrink-0 text-slate-400" /><dt class="sr-only">Location</dt><dd class="text-slate-700">{{ room.location }}</dd></div>
          <div v-if="room.rent" class="flex items-center gap-3 px-5 py-3"><Wallet class="size-4 shrink-0 text-slate-400" /><dt class="sr-only">Rent</dt><dd class="text-slate-700"><strong class="text-slate-900">{{ formatUGX(room.rent) }}</strong> a month</dd></div>
          <div v-if="room.landlord" class="flex items-center gap-3 px-5 py-3"><UserRound class="size-4 shrink-0 text-slate-400" /><dt class="sr-only">Landlord</dt><dd class="text-slate-700">Your landlord: <strong class="text-slate-900">{{ room.landlord }}</strong></dd></div>
        </dl>

        <div class="border-t border-slate-100 p-5">
          <!-- Somebody with an account lives here -->
          <template v-if="state === 'taken'">
            <!-- …and it is the account signed in on this phone -->
            <template v-if="mine">
              <div class="flex gap-3 rounded-2xl bg-emerald-50 p-4 text-sm text-emerald-800" data-room-mine>
                <House class="mt-0.5 size-4.5 shrink-0" />
                <p>This is your room. You are signed in as <strong>{{ auth.user?.name }}</strong>.</p>
              </div>
              <RouterLink :to="auth.home" class="btn-primary mt-4 h-12 w-full">Go to my dashboard</RouterLink>
            </template>

            <!-- A landlord who scanned it: nothing to do here -->
            <template v-else-if="staff">
              <div class="flex gap-3 rounded-2xl bg-amber-50 p-4 text-sm text-amber-800">
                <Lock class="mt-0.5 size-4.5 shrink-0" />
                <p>This room already has a registered tenant. Only they can sign in here, with their own email and password.</p>
              </div>
              <RouterLink :to="auth.home" class="btn-secondary mt-4 w-full">Back to my dashboard</RouterLink>
            </template>

            <!-- Anyone else: Cancel, or "Sign in" → the password of the tenant's account on the next page (only the tenant gets in) -->
            <template v-else>
              <div class="flex gap-3 rounded-2xl bg-amber-50 p-4 text-sm text-amber-800" data-room-taken>
                <Lock class="mt-0.5 size-4.5 shrink-0" />
                <p>This room already has a registered tenant. If you live here, sign in with your own account.</p>
              </div>
              <div class="mt-4 grid grid-cols-2 gap-3">
                <button type="button" class="btn-secondary h-12" data-room-cancel @click="cancel">Cancel</button>
                <button type="button" class="btn-primary h-12" data-room-sign-in-button @click="signIn">Sign in</button>
              </div>
              <p class="mt-3 text-center text-xs leading-relaxed text-slate-500">Moving in here? The room opens for a new tenant once the one living here moves out. Talk to your landlord.</p>
            </template>
          </template>

          <!-- The main admin checking a QR code (or a landlord who scanned one) -->
          <template v-else-if="staff">
            <div class="flex gap-3 rounded-2xl bg-brand-50 p-4 text-sm text-brand-800">
              <Eye class="mt-0.5 size-4.5 shrink-0" />
              <p>This is what a new tenant sees after scanning. You are signed in as {{ auth.isSuperadmin ? 'the main admin' : 'a landlord' }}, so nothing happens here.</p>
            </div>
            <RouterLink :to="auth.isSuperadmin ? '/admin2026/room-codes' : auth.home" class="btn-secondary mt-4 w-full">{{ auth.isSuperadmin ? 'Back to room QR codes' : 'Back to my dashboard' }}</RouterLink>
          </template>

          <!-- A tenant who is already signed in -->
          <template v-else-if="tenantIn">
            <p class="text-sm text-slate-600">You are signed in as <strong>{{ auth.user?.name }}</strong>. Join this room with your account.</p>
            <p v-if="joinError" class="form-error mt-3" role="alert">{{ joinError }}</p>
            <button type="button" class="btn-primary mt-4 h-12 w-full" :disabled="joinBusy" :data-busy="joinBusy" @click="joinNow">
              {{ joinBusy ? 'Joining…' : 'Move into this room' }}
            </button>
          </template>

          <!-- Not signed in: one "Log in" → email → password (registered) or the first-time sign-up (new) -->
          <template v-else>
            <p v-if="state === 'reserved'" class="mb-4 flex gap-2.5 rounded-2xl bg-sky-50 p-3.5 text-sm text-sky-800">
              <UserRound class="mt-0.5 size-4 shrink-0" />
              <span>Your landlord has already added the tenant of this room. If that is you, log in with the <strong>same email</strong> you gave your landlord.</span>
            </p>
            <p v-else class="mb-4 flex items-center gap-2 text-sm text-slate-600"><Sparkles class="size-4 shrink-0 text-brand-600" /> Log in with your email and you join this room straight away.</p>
            <div class="grid grid-cols-2 gap-3">
              <button type="button" class="btn-secondary h-12" data-room-cancel @click="cancel">Cancel</button>
              <button type="button" class="btn-primary h-12" data-room-log-in @click="logIn">Log in</button>
            </div>
            <p class="mt-3 text-center text-xs text-slate-500">New here or already registered: it starts with your email.</p>
          </template>
        </div>
        <p class="border-t border-slate-100 py-3 text-center font-mono text-xs tracking-wider text-slate-400">Room code {{ formatRoomCode(code) }}</p>
      </div>

      <!-- Problems -->
      <div v-else class="text-center">
        <span class="mx-auto flex size-12 items-center justify-center rounded-full bg-amber-50"><CircleAlert class="size-6 text-amber-600" /></span>
        <template v-if="state === 'locked'">
          <h1 class="mt-4 text-2xl font-semibold tracking-tight text-slate-900">Too many wrong codes</h1>
          <p class="mt-2 text-sm text-slate-500">Please wait {{ minutes }} minutes, then try again.</p>
        </template>
        <template v-else-if="state === 'blank'">
          <h1 class="mt-4 text-2xl font-semibold tracking-tight text-slate-900">This sticker isn't set up yet</h1>
          <p class="mt-2 text-sm text-slate-500">It hasn't been given its room yet. Ask your landlord, then scan it again later.</p>
        </template>
        <template v-else-if="state === 'retired'">
          <h1 class="mt-4 text-2xl font-semibold tracking-tight text-slate-900">This sticker no longer works</h1>
          <p class="mt-2 text-sm text-slate-500">It was switched off. Ask your landlord for the room's new sticker.</p>
        </template>
        <template v-else-if="state === 'invalid'">
          <h1 class="mt-4 text-2xl font-semibold tracking-tight text-slate-900">This room code isn't valid</h1>
          <p class="mt-2 text-sm text-slate-500">Check the 8 digits under the QR code. If it still doesn't work, the code may have been replaced: ask your landlord for the new one.</p>
        </template>
        <template v-else>
          <h1 class="mt-4 text-2xl font-semibold tracking-tight text-slate-900">The room couldn't be opened</h1>
          <p class="mt-2 text-sm text-slate-500">{{ problem || 'Check your internet connection and try again.' }}</p>
          <button type="button" class="btn-primary mt-6 w-full" @click="look">Try again</button>
        </template>
        <button v-if="state !== 'error'" type="button" class="btn-primary mt-6 w-full" @click="scanOpen = true"><ScanLine class="size-5" /> Scan or type the code again</button>
        <RouterLink to="/login" class="mt-4 inline-flex items-center gap-1.5 text-sm font-medium text-slate-500 hover:text-slate-800"><LogIn class="size-4" /> Log in</RouterLink>
      </div>
    </div>

    <RoomScanner v-model="scanOpen" @code="onScanned" />
  </div>
</template>

<style scoped>
.welcome {
  --color-white: #fff;
  background: linear-gradient(135deg, #14918a 0%, #0f766e 50%, #0a3b38 100%);
}
.welcome::after {
  content: '';
  position: absolute;
  inset: 0;
  background: radial-gradient(circle at 85% -10%, rgb(255 255 255 / 0.22), transparent 55%);
  pointer-events: none;
}
.card-in { animation: card-in 0.5s cubic-bezier(0.22, 1, 0.36, 1) backwards; }
@keyframes card-in { from { opacity: 0; transform: translateY(12px); } }
@media (prefers-reduced-motion: reduce) { .card-in { animation: none; } }
</style>
