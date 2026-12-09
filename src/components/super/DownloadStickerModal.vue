<script setup>
import { ref } from 'vue'
import { Download, FileDown, Printer } from '@lucide/vue'
import EmailCodeModal from '@/components/super/EmailCodeModal.vue'
import { api } from '@/lib/api'
import { formatRoomCode } from '@/lib/roomCode'

// Main admin: download one registered sticker (a PDF of its own size). Each time, the 10-digit code emailed to the
// owner is needed first (server/roomStickers.js); the PDF downloads as soon as it is right.
const open = defineModel({ type: Boolean, default: false })
const props = defineProps({
  sticker: { type: String, required: true }, // its 8-digit code
  place: { type: String, default: '' }, // "Room 3 · Kira Rentals"
})

const again = ref(false)
const saveError = ref('')

async function save() {
  const { downloadSticker } = await import('@/lib/stickers')
  await downloadSticker(props.sticker, props.place)
}

const request = () => api('/api/admin/room-codes/download-request', { sticker: props.sticker })
async function confirm(code) {
  const res = await api('/api/admin/room-codes/download-confirm', { sticker: props.sticker, code })
  saveError.value = ''
  try {
    await save()
  } catch (e) {
    saveError.value = e.message || 'The file could not be saved. Try "Download again".'
  }
  return res
}
async function downloadAgain() {
  again.value = true
  saveError.value = ''
  try {
    await save()
  } catch (e) {
    saveError.value = e.message
  } finally {
    again.value = false
  }
}
</script>

<template>
  <EmailCodeModal
    v-model="open"
    title="Download sticker"
    done-title="Sticker downloaded"
    :digits="10"
    :request="request"
    :confirm="confirm"
    confirm-label="Download the sticker"
    busy-text="Checking the code…"
    :icon="FileDown"
  >
    <template #intro>
      <p class="mt-4 text-lg font-semibold text-slate-900">{{ place || 'This sticker' }}</p>
      <p class="mt-0.5 font-mono text-sm tracking-wider text-slate-500 tabular-nums">Sticker {{ formatRoomCode(sticker) }}</p>
      <p class="mt-3 text-sm leading-relaxed text-slate-600">
        Anyone with a print of this sticker can join the room, so a <b>10-digit code</b> is emailed to the owner first.
        The PDF downloads as soon as it is entered.
      </p>
    </template>
    <template #done="{ close }">
      <div class="text-center">
        <span class="icon-disc disc-solid mx-auto size-14 rounded-2xl"><Download class="size-7" /></span>
        <p class="mt-4 text-lg font-semibold text-slate-900">{{ place || 'The sticker' }}</p>
        <p class="mt-2 text-sm leading-relaxed text-slate-600">The PDF is in your downloads: one sticker, 62 × 68 mm.</p>
        <p class="mt-3 inline-flex items-center gap-1.5 rounded-full bg-slate-100 px-3 py-1 text-xs font-medium text-slate-600">
          <Printer class="size-3.5" /> Print at 100% (actual size)
        </p>
        <p v-if="saveError" class="form-error mt-4 text-left" role="alert">{{ saveError }}</p>
        <button type="button" class="btn-secondary mt-5 h-11 w-full" :disabled="again" :data-busy="again" @click="downloadAgain"><Download class="size-4" /> Download again</button>
        <button type="button" class="btn-primary mt-2 h-12 w-full" @click="close">Done</button>
      </div>
    </template>
  </EmailCodeModal>
</template>
