<script setup>
import { ref } from 'vue'
import { Download, Printer, QrCode, Stamp } from '@lucide/vue'
import EmailCodeModal from '@/components/super/EmailCodeModal.vue'
import { api } from '@/lib/api'

// Main admin: 200 new blank QR stickers. Each time, the 10-digit code emailed to the owner is needed
// (server/roomStickers.js). As soon as it is right, the PDF of the stickers downloads by itself.
const open = defineModel({ type: Boolean, default: false })
const emit = defineEmits(['made'])
const COUNT = 200

const again = ref(false)
const lastBatch = ref(null)

const request = () => api('/api/admin/room-codes/stickers-request')
async function confirm(code) {
  const res = await api('/api/admin/room-codes/stickers-confirm', { code })
  lastBatch.value = res
  emit('made', res)
  try {
    const { downloadBatch } = await import('@/lib/stickers')
    await downloadBatch(res.batch, res.codes)
  } catch {
    /* made, but the file couldn't be saved: "Download again" below */
  }
  return res
}
async function downloadAgain() {
  again.value = true
  try {
    const { downloadBatch } = await import('@/lib/stickers')
    await downloadBatch(lastBatch.value.batch, lastBatch.value.codes)
  } finally {
    again.value = false
  }
}
</script>

<template>
  <EmailCodeModal v-model="open" :title="`Make ${COUNT} QR stickers`" done-title="Stickers ready" :digits="10" :request="request" :confirm="confirm" :confirm-label="`Make ${COUNT} stickers`" busy-text="Making the stickers…" :icon="Stamp">
    <template #intro>
      <p class="mt-4 text-lg font-semibold text-slate-900">{{ COUNT }} new blank stickers</p>
      <p class="mt-3 text-sm leading-relaxed text-slate-600">
        Each sticker is a QR code, “Scan to connect to this room” and its own 8-digit code. They do nothing until you
        register one here and give it a room. A <b>10-digit code</b> is emailed to the owner first; the PDF downloads as
        soon as it is entered.
      </p>
    </template>
    <template #done="{ result, close }">
      <div class="text-center">
        <span class="icon-disc disc-solid mx-auto size-14 rounded-2xl"><QrCode class="size-7" /></span>
        <p class="mt-4 text-lg font-semibold text-slate-900">Batch {{ result.batch }} · {{ result.codes.length }} stickers</p>
        <p class="mt-2 text-sm leading-relaxed text-slate-600">
          The PDF is in your downloads: {{ Math.ceil(result.codes.length / 12) }} A4 pages, 12 stickers a page. Print them,
          cut them out, stick one on a door, then tap Register sticker and scan it to give it its room.
        </p>
        <p class="mt-3 inline-flex items-center gap-1.5 rounded-full bg-slate-100 px-3 py-1 text-xs font-medium text-slate-600">
          <Printer class="size-3.5" /> Print at 100% (actual size)
        </p>
        <button type="button" class="btn-secondary mt-5 h-11 w-full" :disabled="again" :data-busy="again" @click="downloadAgain"><Download class="size-4" /> Download again</button>
        <button type="button" class="btn-primary mt-2 h-12 w-full" @click="close">Done</button>
      </div>
    </template>
  </EmailCodeModal>
</template>
