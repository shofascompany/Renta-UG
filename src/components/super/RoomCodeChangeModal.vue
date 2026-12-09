<script setup>
import { computed } from 'vue'
import { KeyRound, ScanLine, ShieldCheck } from '@lucide/vue'
import EmailCodeModal from '@/components/super/EmailCodeModal.vue'
import { api } from '@/lib/api'
import { useRentalStore } from '@/stores/rental'

// Main admin: take a room's QR sticker off so it can be given a new one. A sticker is locked to its room; this needs the
// 20-digit code that the server emails to the owner (server/roomCodes.js). The old sticker stops working for good.
const props = defineProps({ place: { type: Object, default: null } }) // { id, title }
const emit = defineEmits(['close', 'scan'])
const rental = useRentalStore()

const open = computed({ get: () => Boolean(props.place), set: (v) => !v && emit('close') })
const request = () => api('/api/admin/room-codes/request', { propertyId: props.place.id })
async function confirm(code) {
  const res = await api('/api/admin/room-codes/confirm', { propertyId: props.place.id, code })
  rental.setRoomCode(props.place.id, res.roomCode, res.roomCodeAt)
  return res
}
function scanNew() {
  emit('scan')
  emit('close')
}
</script>

<template>
  <EmailCodeModal v-model="open" title="Replace QR sticker" done-title="Sticker taken off" :digits="20" :request="request" :confirm="confirm" confirm-label="Take the sticker off" busy-text="Taking it off…" :icon="KeyRound">
    <template #intro>
      <p class="mt-4 text-lg font-semibold text-slate-900">{{ place?.title }}</p>
      <p class="mt-3 text-sm leading-relaxed text-slate-600">
        Its QR sticker is locked to this place. To give it a new one, a <b>20-digit code</b> is emailed to the owner. The
        sticker on the wall stops working for good as soon as the code is entered.
      </p>
    </template>
    <template #done="{ close }">
      <div class="text-center">
        <span class="icon-disc mx-auto size-14 rounded-2xl bg-emerald-50 text-emerald-600"><ShieldCheck class="size-7" /></span>
        <p class="mt-4 text-lg font-semibold text-slate-900">{{ place?.title }}</p>
        <p class="mt-2 text-sm leading-relaxed text-slate-600">The old sticker no longer works. Take it off, then register a blank sticker to give this place a new one.</p>
        <button type="button" class="btn-primary mt-5 h-12 w-full" @click="scanNew"><ScanLine class="size-4.5" /> Register a blank sticker</button>
        <button type="button" class="btn-secondary mt-2 h-11 w-full" @click="close">Done</button>
      </div>
    </template>
  </EmailCodeModal>
</template>
