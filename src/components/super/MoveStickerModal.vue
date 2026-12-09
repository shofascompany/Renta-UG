<script setup>
import { ref, watch } from 'vue'
import { ArrowLeftRight, ArrowDown, CheckCircle2 } from '@lucide/vue'
import EmailCodeModal from '@/components/super/EmailCodeModal.vue'
import RoomPicker from '@/components/super/RoomPicker.vue'
import { api } from '@/lib/api'
import { useRentalStore } from '@/stores/rental'

// Main admin: move a registered sticker to another room. Pick the room, then the 8-digit code emailed to the owner
// (for this sticker and that room only: server/roomStickers.js). The sticker keeps its code; the new room gets it and
// the old room no longer has a sticker.
const open = defineModel({ type: Boolean, default: false })
const props = defineProps({
  sticker: { type: String, required: true }, // its 8-digit code
  from: { type: Object, default: null }, // { id, title }: the room it is on now
})
const emit = defineEmits(['moved'])
const rental = useRentalStore()

const target = ref(null) // the room chosen
let asked = null // the room the code was sent for

watch(open, (v) => v && (target.value = null))

function request() {
  asked = target.value
  return api('/api/admin/room-codes/move-request', { sticker: props.sticker, propertyId: asked.id })
}
async function confirm(code) {
  const res = await api('/api/admin/room-codes/move-confirm', { sticker: props.sticker, propertyId: asked.id, code })
  rental.setRoomCode(res.fromId, null, null)
  rental.setRoomCode(res.propertyId, res.roomCode, res.roomCodeAt)
  const done = { ...res, to: asked, from: props.from }
  emit('moved', done)
  return done
}
</script>

<template>
  <EmailCodeModal
    v-model="open"
    title="Change room"
    done-title="Sticker moved"
    :digits="8"
    :request="request"
    :confirm="confirm"
    confirm-label="Move the sticker"
    busy-text="Moving the sticker…"
    :icon="ArrowLeftRight"
    :can-ask="Boolean(target)"
    ask-hint="Choose the new room first"
    wide
  >
    <template #intro>
      <p class="mt-4 text-lg font-semibold text-slate-900">Move this sticker to another room</p>
      <div class="route mt-4 rounded-2xl p-3 text-left">
        <p class="text-[11px] font-semibold tracking-wide text-slate-500 uppercase">Now on</p>
        <p class="truncate font-semibold text-slate-900">{{ from?.title }}</p>
        <ArrowDown class="my-1 size-4 text-slate-400" />
        <p class="text-[11px] font-semibold tracking-wide text-slate-500 uppercase">Moves to</p>
        <p class="truncate font-semibold" :class="target ? 'text-brand-700' : 'text-slate-400'">{{ target?.title || 'Choose the room below' }}</p>
      </div>
      <div class="mt-5">
        <RoomPicker v-model="target" :except="from?.id" input-id="move-room" />
      </div>
      <p class="mt-4 text-left text-xs leading-relaxed text-slate-500">
        The sticker keeps its code: it will open the new room, and {{ from?.title || 'the old room' }} will have no sticker. An
        <b>8-digit code</b> is emailed to the owner first, for this move only.
      </p>
    </template>
    <template #done="{ result, close }">
      <div class="text-center">
        <span class="icon-disc disc-emerald mx-auto size-14 rounded-2xl"><CheckCircle2 class="size-7" /></span>
        <p class="mt-4 text-lg font-semibold text-slate-900">Now on {{ result.to?.title }}</p>
        <p class="mt-2 text-sm leading-relaxed text-slate-600">
          Scanning the sticker opens {{ result.to?.title }}. {{ result.from?.title }} has no sticker now: register a blank one for it
          when it needs one.
        </p>
        <button type="button" class="btn-primary mt-5 h-12 w-full" @click="close">Done</button>
      </div>
    </template>
  </EmailCodeModal>
</template>

<style scoped>
.route { background: var(--color-slate-50); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
</style>
