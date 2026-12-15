<script setup>
import { computed, ref } from 'vue'
import { KeyRound, House, ScanLine, LogOut } from '@lucide/vue'
import { useAuthStore } from '@/stores/auth'
import { useRentalStore } from '@/stores/rental'
import { useSignOut } from '@/composables/useSignOut'
import RoomScanner from '@/components/RoomScanner.vue'
import { loadPendingRoom, clearPendingRoom, roomTitle, claimProblem, isRoomCode, formatRoomCode } from '@/lib/roomCode'

// Tenant: shown until their account is connected to a house or room. Either the landlord's 6-character connection code,
// or the 8-digit room code on the room's QR code (scan it, or type it here). The only other way out is Sign out, under
// the code (no settings until they are connected).
const auth = useAuthStore()
const rental = useRentalStore()
const signOut = useSignOut()
const leaving = ref(false)
async function leave() {
  if (leaving.value) return
  leaving.value = true
  try {
    await signOut()
  } catch {
    leaving.value = false
  }
}

const code = ref('')
const busy = ref(false)
const error = ref('')
const scanOpen = ref(false)
// The room they scanned before signing in (saved on this device by the room's welcome page)
const pending = ref(loadPendingRoom())

const isRoom = computed(() => /^\d{8}$/.test(code.value))
const ready = computed(() => code.value.length === 6 || isRoom.value)

function onInput(e) {
  error.value = ''
  code.value = e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 8)
}

async function joinRoom(roomCode) {
  const res = await rental.claimRoom(roomCode)
  if (res.status !== 'locked') clearPendingRoom()
  pending.value = null
  if (res.status !== 'ok') throw new Error(claimProblem(res))
}

async function run(work) {
  busy.value = true
  error.value = ''
  try {
    await work()
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}

const submit = () =>
  run(() => {
    if (isRoom.value) {
      if (!isRoomCode(code.value)) throw new Error('That is not a room code. Check the 8 digits.')
      return joinRoom(code.value)
    }
    return rental.redeemConnectCode(code.value)
  })
const joinPending = () => run(() => joinRoom(pending.value.code))
const onScanned = (c) => run(() => joinRoom(c))
function forgetPending() {
  clearPendingRoom()
  pending.value = null
}
</script>

<template>
  <div class="mx-auto max-w-md py-12">
    <div class="mx-auto mb-5 flex size-12 items-center justify-center rounded-full bg-brand-50">
      <KeyRound class="size-6 text-brand-600" />
    </div>
    <h1 class="text-center text-2xl font-semibold tracking-tight text-slate-900">Connect to your landlord</h1>
    <p class="mt-2 text-center text-sm text-slate-500">
      Hi {{ auth.user?.name?.split(' ')[0] }}, scan the QR code in your house or room, or enter the code your landlord gave you.
    </p>

    <!-- The room they scanned before signing in -->
    <div v-if="pending" class="card mt-8 p-5">
      <div class="flex items-center gap-3">
        <span class="icon-disc disc-solid size-11 shrink-0 rounded-xl"><House class="size-5" /></span>
        <div class="min-w-0">
          <p class="text-xs text-slate-500">Room you scanned</p>
          <p class="truncate font-semibold text-slate-900">{{ roomTitle(pending) || `Room code ${formatRoomCode(pending.code)}` }}</p>
        </div>
      </div>
      <button type="button" class="btn-primary mt-4 h-11 w-full" :disabled="busy" :data-busy="busy" @click="joinPending">Move into this room</button>
      <button type="button" class="mt-2 w-full py-1 text-xs font-medium text-slate-500 hover:text-slate-800" @click="forgetPending">Not my room</button>
    </div>

    <button type="button" class="btn-secondary h-12 w-full" :class="pending ? 'mt-4' : 'mt-8'" :disabled="busy" @click="scanOpen = true">
      <ScanLine class="size-5" /> Scan the room's QR code
    </button>

    <form class="card mt-4 p-6" @submit.prevent="submit">
      <label class="label" for="code">Connection code or room code</label>
      <input
        id="code"
        data-tour="connect-code"
        :value="code"
        class="input text-center font-mono text-2xl tracking-[0.3em] uppercase"
        placeholder="ABC123"
        autocomplete="one-time-code"
        inputmode="text"
        maxlength="8"
        required
        @input="onInput"
      />
      <p class="mt-1.5 text-xs text-slate-500">6 characters from your landlord (they expire after 20 minutes), or the 8 digits under your room's QR code.</p>
      <p v-if="error" class="form-error mt-3" role="alert">{{ error }}</p>
      <button :data-busy="Boolean(busy)" type="submit" class="btn-primary mt-5 w-full" :disabled="busy || !ready">
        {{ busy ? 'Connecting…' : isRoom ? 'Join this room' : 'Connect' }}
      </button>
    </form>

    <button type="button" class="btn-secondary mt-4 h-12 w-full rounded-2xl" :disabled="leaving || busy" :data-busy="leaving" data-connect-sign-out @click="leave">
      <LogOut class="size-4" /> {{ leaving ? 'Signing out…' : 'Sign out' }}
    </button>
    <p v-if="auth.user?.email" class="mt-3 text-center text-xs text-slate-400">Signed in as {{ auth.user.email }}</p>
    <RoomScanner v-model="scanOpen" @code="onScanned" />
  </div>
</template>
