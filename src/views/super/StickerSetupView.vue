<script setup>
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import {
  ArrowLeft, Lock, House, Building2, CheckCircle2, ScanLine, CircleAlert, Ban, Loader2, UserCheck, MapPin,
  UserRound, Phone, Wallet, Hash, CalendarClock, Layers, Download, KeyRound, ArrowLeftRight, ShieldCheck, Unlink, Trash2,
} from '@lucide/vue'
import QrCodeArt from '@/components/QrCode.vue'
import RoomScanner from '@/components/RoomScanner.vue'
import RoomPicker from '@/components/super/RoomPicker.vue'
import RoomCodeChangeModal from '@/components/super/RoomCodeChangeModal.vue'
import DownloadStickerModal from '@/components/super/DownloadStickerModal.vue'
import MoveStickerModal from '@/components/super/MoveStickerModal.vue'
import UnassignStickerModal from '@/components/super/UnassignStickerModal.vue'
import { useRentalStore } from '@/stores/rental'
import { usePlatformStats } from '@/composables/usePlatformStats'
import { askConfirm } from '@/composables/useConfirm'
import { roomLink, isRoomCode, formatRoomCode } from '@/lib/roomCode'
import { formatUGX } from '@/utils/format'
import { STICKER_TITLE, CODE_LABEL } from '@/lib/stickers'

// Main admin: one QR sticker (it was just scanned, or tapped on the QR stickers page).
//   blank       type the room's name, pick it, save: from then on the sticker is locked to that room
//   registered  everything about it and its room, and four things that each need a code emailed to the owner:
//               download it (10 digits) · change its room (8 digits) · replace it (20 digits)
//               · remove the room (6 digits, then why and whether the sticker can still be used: kept blank, or
//                 deleted for good; the room itself is not deleted)
const props = defineProps({ code: { type: String, required: true } })
const rental = useRentalStore()
const p = usePlatformStats()
const router = useRouter()

const loading = ref(true)
const loadError = ref('')
const sticker = ref(null) // from room_stickers, or null when the code isn't a sticker
const chosen = ref(null)
const scanOpen = ref(false)
const justSaved = ref(false)
const replacing = ref(null)
const downloadOpen = ref(false)
const moveOpen = ref(false)
const unassignOpen = ref(false)
const deleted = ref(false) // its room was removed and the sticker deleted, just now

async function load() {
  loading.value = true
  loadError.value = ''
  sticker.value = null
  chosen.value = null
  try {
    sticker.value = isRoomCode(props.code) ? await rental.stickerByCode(props.code) : null
  } catch (e) {
    loadError.value = e.message
  } finally {
    loading.value = false
  }
}
watch(
  () => props.code,
  () => {
    justSaved.value = false
    deleted.value = false
    load()
  },
  { immediate: true },
)

// The room this code belongs to
const room = computed(() => rental.properties.find((x) => x.roomCode === props.code) ?? (sticker.value?.propertyId && rental.propertyById(sticker.value.propertyId)) ?? null)
const state = computed(() => {
  if (loading.value) return 'loading'
  if (deleted.value && !sticker.value) return 'deleted'
  if (room.value || sticker.value?.propertyId) return 'locked'
  if (!sticker.value) return 'unknown'
  return sticker.value.retiredAt ? 'retired' : 'blank'
})

// ── Everything about a registered sticker and its room ──
const details = computed(() => {
  const x = room.value
  if (!x) return null
  const house = x.rentalId ? rental.rentalById(x.rentalId) : null
  const landlord = rental.landlords.find((l) => l.id === x.landlordId)
  const tenant = rental.tenantForProperty(x.id)
  return {
    id: x.id,
    name: x.name,
    title: rental.placeName(x.id),
    house: house?.name ?? null,
    location: x.location || house?.location || '',
    rent: x.rent,
    landlord: landlord?.name || p.landlordName(x.landlordId),
    landlordPhone: landlord?.phone || '',
    landlordId: x.landlordId,
    tenant,
    registeredAt: sticker.value?.assignedAt ?? x.roomCodeAt,
  }
})
const tenantLine = (t) =>
  !t ? 'Free: a new tenant can scan it now' : t.userId ? `${t.name} lives here (has an account)` : `${t.name} (added by the landlord, no account yet)`
const when = (iso) =>
  iso ? new Date(iso).toLocaleString('en-GB', { day: 'numeric', month: 'short', year: 'numeric', hour: 'numeric', minute: '2-digit', hour12: true }) : '—'

async function save() {
  const x = chosen.value
  if (!x) return
  const ok = await askConfirm({
    title: `Lock this sticker to ${x.title}?`,
    text: 'From now on it only works for this room. Moving it to another room needs the 8-digit code emailed to the owner.',
    confirm: 'Save and lock',
    cancel: 'Not yet',
    working: 'Saving…',
    tone: 'brand',
    icon: Lock,
    action: () => rental.setSticker(props.code, x.id),
  })
  if (ok) {
    justSaved.value = true
    sticker.value = await rental.stickerByCode(props.code).catch(() => sticker.value)
  }
}

// Moved to another room (the page now shows the new room) or the room was removed (the sticker is blank again)
async function moved() {
  justSaved.value = false
  sticker.value = await rental.stickerByCode(props.code).catch(() => sticker.value)
}
// The room was removed: the sticker is blank again, or it was deleted for good
function removed(res) {
  if (res && res.kept === false) {
    deleted.value = true
    sticker.value = null
    return
  }
  moved()
}

function scanned(code) {
  router.replace(`/admin2026/room-codes/sticker/${code}`)
}
function replaced() {
  replacing.value = null
  load()
}
</script>

<template>
  <div class="mx-auto max-w-5xl">
    <RouterLink to="/admin2026/room-codes" class="mb-4 inline-flex items-center gap-1.5 rounded-lg py-1 text-sm font-medium text-slate-500 hover:text-slate-900">
      <ArrowLeft class="size-4" /> QR stickers
    </RouterLink>

    <div class="grid items-start gap-5 lg:grid-cols-[minmax(0,21rem)_minmax(0,1fr)]">
      <!-- The sticker, as it is printed, and its download -->
      <aside class="stage rise rounded-[1.75rem] p-6 sm:p-7 lg:sticky lg:top-6">
        <div class="grid-bg" aria-hidden="true" />
        <div class="relative">
          <div class="sticker mx-auto max-w-[14.5rem] rounded-[1.4rem] p-4 pb-3">
            <QrCodeArt :value="roomLink(code)" label="The QR sticker" />
            <p class="sticker-title mt-2 truncate rounded-full px-3 py-1.5 text-center text-[11px] font-bold">{{ STICKER_TITLE }}</p>
            <p class="sticker-code mt-1.5 text-center font-bold tabular-nums"><span class="sticker-or">{{ CODE_LABEL }}</span> {{ formatRoomCode(code) }}</p>
          </div>
          <div class="mt-5 flex flex-wrap items-center justify-center gap-2">
            <span v-if="sticker" class="chip">Sticker {{ sticker.seq }} · batch {{ sticker.batch }}</span>
            <span v-if="state === 'blank'" class="chip chip-blank">Blank</span>
            <span v-else-if="state === 'locked'" class="chip chip-locked"><Lock class="size-3" /> Registered</span>
            <span v-else-if="state === 'retired'" class="chip chip-retired"><Ban class="size-3" /> Replaced</span>
            <span v-else-if="state === 'deleted'" class="chip chip-retired"><Trash2 class="size-3" /> Deleted</span>
          </div>

          <!-- Download this one sticker (registered only): the 10-digit emailed code first -->
          <div v-if="state === 'locked'" class="mt-6">
            <button type="button" class="dl-main" @click="downloadOpen = true">
              <span class="dl-ico"><Download class="size-5" /></span>
              <span class="min-w-0 flex-1 text-left">
                <span class="block font-semibold">Download sticker</span>
                <span class="block text-xs opacity-70">PDF · print at 100% · 62 × 68 mm</span>
              </span>
            </button>
            <p class="guard mt-2.5 flex items-center justify-center gap-1.5 text-[11px] font-medium">
              <ShieldCheck class="size-3.5" /> Needs the 10-digit code emailed to the owner
            </p>
          </div>
        </div>
      </aside>

      <section class="sheet rise p-5 sm:p-7" style="--d: 80ms">
        <div v-if="state === 'loading'" class="flex flex-col items-center py-16 text-center" role="status">
          <Loader2 class="size-8 animate-spin text-brand-600" />
          <p class="mt-3 text-sm text-slate-500">Reading the sticker…</p>
        </div>

        <div v-else-if="loadError" class="py-10 text-center">
          <CircleAlert class="mx-auto size-9 text-amber-500" />
          <p class="mt-3 font-semibold text-slate-900">The sticker couldn't be read</p>
          <p class="mt-1 text-sm text-slate-500">{{ loadError }}</p>
          <button type="button" class="btn-secondary mt-5" @click="load">Try again</button>
        </div>

        <!-- Not one of ours -->
        <div v-else-if="state === 'unknown'" class="py-10 text-center">
          <span class="icon-disc disc-amber mx-auto size-14 rounded-2xl"><CircleAlert class="size-7" /></span>
          <p class="mt-4 text-lg font-semibold text-slate-900">Not a Renta sticker</p>
          <p class="mx-auto mt-1 max-w-sm text-sm text-slate-500">This code wasn't made on the QR stickers page, or its sticker was deleted. Use a sticker from a new batch.</p>
          <button type="button" class="btn-primary mt-6" @click="scanOpen = true"><ScanLine class="size-4.5" /> Register another sticker</button>
        </div>

        <!-- Deleted just now (Remove room → "No, delete the sticker"): never works again -->
        <div v-else-if="state === 'deleted'" class="py-10 text-center">
          <span class="icon-disc disc-slate mx-auto size-14 rounded-2xl"><Trash2 class="size-7" /></span>
          <p class="mt-4 text-lg font-semibold text-slate-900">This sticker was deleted</p>
          <p class="mx-auto mt-1 max-w-sm text-sm text-slate-500">It no longer works and can't be used again. Throw it away and register a blank one for the room.</p>
          <button type="button" class="btn-primary mt-6" @click="scanOpen = true"><ScanLine class="size-4.5" /> Register a sticker</button>
        </div>

        <!-- Replaced: never works again -->
        <div v-else-if="state === 'retired'" class="py-10 text-center">
          <span class="icon-disc disc-slate mx-auto size-14 rounded-2xl"><Ban class="size-7" /></span>
          <p class="mt-4 text-lg font-semibold text-slate-900">This sticker was replaced</p>
          <p class="mx-auto mt-1 max-w-sm text-sm text-slate-500">It no longer works and can't be used again. Throw it away and register a blank one.</p>
          <button type="button" class="btn-primary mt-6" @click="scanOpen = true"><ScanLine class="size-4.5" /> Register sticker</button>
        </div>

        <!-- Registered: everything about it -->
        <div v-else-if="state === 'locked' && details">
          <div class="flex items-start gap-3.5">
            <span class="icon-disc size-12 shrink-0 rounded-2xl" :class="justSaved ? 'disc-emerald' : 'disc-solid'">
              <CheckCircle2 v-if="justSaved" class="size-6" /><Lock v-else class="size-6" />
            </span>
            <div class="min-w-0">
              <p class="text-xs font-semibold tracking-wide text-slate-500 uppercase">{{ justSaved ? 'Registered and locked to' : 'Locked to' }}</p>
              <h1 class="mt-0.5 text-2xl font-bold tracking-tight text-slate-900">{{ details.title }}</h1>
              <RouterLink :to="`/admin2026/landlords/${details.landlordId}`" class="mt-0.5 inline-block text-sm font-medium text-brand-700 hover:underline">{{ details.landlord }}</RouterLink>
            </div>
          </div>

          <dl class="facts mt-6 grid gap-px overflow-hidden rounded-2xl sm:grid-cols-2">
            <div class="fact"><dt><House class="size-4" /> Room</dt><dd>{{ details.name }}</dd></div>
            <div class="fact"><dt><Building2 class="size-4" /> House</dt><dd>{{ details.house || 'A house on its own' }}</dd></div>
            <div class="fact"><dt><MapPin class="size-4" /> Location</dt><dd>{{ details.location || '—' }}</dd></div>
            <div class="fact"><dt><Wallet class="size-4" /> Rent</dt><dd>{{ formatUGX(details.rent) }} a month</dd></div>
            <div class="fact"><dt><UserRound class="size-4" /> Landlord</dt><dd>{{ details.landlord }}</dd></div>
            <div class="fact">
              <dt><Phone class="size-4" /> Landlord's phone</dt>
              <dd><a v-if="details.landlordPhone" :href="`tel:${details.landlordPhone}`" class="hover:text-brand-700">{{ details.landlordPhone }}</a><template v-else>—</template></dd>
            </div>
            <div class="fact sm:col-span-2"><dt><UserCheck class="size-4" /> Tenant</dt><dd>{{ tenantLine(details.tenant) }}</dd></div>
            <div class="fact"><dt><Hash class="size-4" /> Room code</dt><dd class="font-mono tracking-wider tabular-nums">{{ formatRoomCode(code) }}</dd></div>
            <div class="fact"><dt><Layers class="size-4" /> Sticker</dt><dd>{{ sticker ? `No. ${sticker.seq} of batch ${sticker.batch}` : 'Room code' }}</dd></div>
            <div class="fact sm:col-span-2"><dt><CalendarClock class="size-4" /> Registered</dt><dd>{{ when(details.registeredAt) }}</dd></div>
          </dl>

          <p class="mt-4 text-xs leading-relaxed text-slate-500">
            The landlord sees these details on the room's page and can change the name, location and rent. The sticker stays
            locked to this room: moving it needs the 8-digit code emailed to the owner.
          </p>

          <div class="mt-6 grid gap-2 sm:grid-cols-2">
            <button type="button" class="btn-primary h-12 sm:col-span-2" @click="scanOpen = true"><ScanLine class="size-4.5" /> Register next sticker</button>
            <button type="button" class="act" @click="moveOpen = true">
              <span class="act-ico"><ArrowLeftRight class="size-4.5" /></span>
              <span class="min-w-0 text-left"><span class="block font-semibold text-slate-900">Change room</span><span class="block text-xs text-slate-500">8-digit code by email</span></span>
            </button>
            <button type="button" class="act" @click="replacing = { id: details.id, title: details.title }">
              <span class="act-ico"><KeyRound class="size-4.5" /></span>
              <span class="min-w-0 text-left"><span class="block font-semibold text-slate-900">Replace sticker</span><span class="block text-xs text-slate-500">20-digit code by email</span></span>
            </button>
            <button type="button" class="act act-danger sm:col-span-2" @click="unassignOpen = true">
              <span class="act-ico"><Unlink class="size-4.5" /></span>
              <span class="min-w-0 text-left"><span class="block font-semibold text-slate-900">Remove room</span><span class="block text-xs text-slate-500">Say why, then keep the sticker blank or delete it · 6-digit code by email</span></span>
            </button>
          </div>
        </div>

        <!-- Blank: choose its room -->
        <div v-else-if="state === 'blank'">
          <p class="text-xs font-semibold tracking-wide text-brand-700 uppercase">Register this sticker</p>
          <h1 class="mt-1 text-2xl font-bold tracking-tight text-slate-900">Which room is it for?</h1>
          <p class="mt-1 text-sm text-slate-500">Type the room's name and pick it. Once saved, the sticker only works for that room.</p>

          <RoomPicker v-model="chosen" class="mt-6" autofocus />

          <button type="button" class="btn-primary mt-6 h-12 w-full" :disabled="!chosen" @click="save">
            <Lock class="size-4.5" /> {{ chosen ? `Save and lock to ${chosen.title}` : 'Choose a room' }}
          </button>
        </div>
      </section>
    </div>

    <RoomScanner v-model="scanOpen" title="Register sticker" submit-label="Open this sticker" @code="scanned" />
    <RoomCodeChangeModal :place="replacing" @close="replaced" @scan="scanOpen = true" />
    <DownloadStickerModal v-model="downloadOpen" :sticker="code" :place="details?.title" />
    <MoveStickerModal v-model="moveOpen" :sticker="code" :from="details && { id: details.id, title: details.title }" @moved="moved" />
    <UnassignStickerModal v-model="unassignOpen" :sticker="code" :room="details && { id: details.id, title: details.title }" @removed="removed" />
  </div>
</template>

<style scoped>
.stage {
  position: relative;
  overflow: hidden;
  background: linear-gradient(150deg, #0b1324 0%, #0a3b38 50%, #0f766e 100%);
  box-shadow: 0 24px 50px -28px rgb(2 6 23 / 0.75);
}
.grid-bg {
  position: absolute;
  inset: 0;
  background-image: linear-gradient(rgb(255 255 255 / 0.05) 1px, transparent 1px), linear-gradient(90deg, rgb(255 255 255 / 0.05) 1px, transparent 1px);
  background-size: 26px 26px;
  mask-image: radial-gradient(circle at 50% 40%, #000, transparent 75%);
}
.sticker {
  background: #fff;
  box-shadow: 0 0 0 1px rgb(167 227 218 / 0.9), 0 24px 40px -18px rgb(0 0 0 / 0.55);
  transform: rotate(-1.5deg);
}
.sticker-title { color: #fff; background: #0f766e; }
.sticker-code { color: #0a3b38; font-family: Helvetica, Arial, sans-serif; font-size: 0.95rem; letter-spacing: 0.02em; white-space: nowrap; }
.sticker-or { color: #5b6b7a; font-size: 0.6rem; letter-spacing: 0; }
.chip { display: inline-flex; align-items: center; gap: 0.3rem; border-radius: 999px; padding: 0.3rem 0.75rem; font-size: 0.75rem; font-weight: 600; color: #fff; background: rgb(255 255 255 / 0.12); box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.18); }
.chip-blank { color: #fde68a; }
.chip-locked { color: #99f6e4; }
.chip-retired { color: #fecaca; }

/* Download (on the dark card: literal colours, the same in light and dark mode) */
.dl-main {
  display: flex; width: 100%; align-items: center; gap: 0.8rem; border-radius: 1.1rem; padding: 0.7rem 0.9rem 0.7rem 0.7rem;
  color: #0a3b38; background: #fff; box-shadow: 0 14px 28px -16px rgb(0 0 0 / 0.6); transition: transform 0.15s ease;
}
.dl-main:hover { transform: translateY(-1px); }
.dl-ico { display: grid; place-items: center; width: 2.6rem; height: 2.6rem; flex-shrink: 0; border-radius: 0.8rem; color: #fff; background: linear-gradient(135deg, #14b8a6, #0f766e); }
.guard { color: rgb(255 255 255 / 0.62); }

/* Change room / Replace sticker */
.act {
  display: flex; min-height: 3.5rem; align-items: center; gap: 0.75rem; border-radius: 1rem; padding: 0.6rem 0.85rem;
  background: var(--color-white); box-shadow: inset 0 0 0 1.5px var(--color-slate-200);
  transition: box-shadow 0.15s ease, transform 0.15s ease;
}
.act:hover { box-shadow: inset 0 0 0 1.5px #5eead4; }
.act:active { transform: scale(0.99); }
.act-ico { display: grid; place-items: center; width: 2.25rem; height: 2.25rem; flex-shrink: 0; border-radius: 0.7rem; color: #0f766e; background: rgb(20 184 166 / 0.12); }
.act-danger:hover { box-shadow: inset 0 0 0 1.5px #fda4af; }
.act-danger .act-ico { color: #e11d48; background: rgb(244 63 94 / 0.12); }

/* Details */
.facts { background: var(--color-slate-100); box-shadow: 0 0 0 1px var(--color-slate-100); }
.fact { padding: 0.8rem 1rem; background: var(--color-white); }
.fact dt { display: flex; align-items: center; gap: 0.4rem; font-size: 0.72rem; font-weight: 600; color: var(--color-slate-500); }
.fact dt :deep(svg) { color: var(--color-slate-400); }
.fact dd { margin-top: 0.2rem; font-size: 0.92rem; font-weight: 600; color: var(--color-slate-900); overflow-wrap: anywhere; }

.rise { animation: rise 0.45s cubic-bezier(0.22, 1, 0.36, 1) backwards; animation-delay: var(--d, 0ms); }
@keyframes rise { from { opacity: 0; transform: translateY(10px); } }
@media (prefers-reduced-motion: reduce) {
  .rise { animation: none; }
  .sticker { transform: none; }
}
</style>
