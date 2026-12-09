<script setup>
// Tenant: "Report a problem" with one payment (a receipt, or a payment sent to the landlord). database/65.
// The landlord gets it in their inbox, answers it, and the tenant is told.
import { computed, ref, watch } from 'vue'
import { CheckCircle2, Flag } from '@lucide/vue'
import BaseModal from '@/components/BaseModal.vue'
import { useRentalStore } from '@/stores/rental'

const open = defineModel({ type: Boolean, default: false })
const props = defineProps({
  receiptId: { type: String, default: null },
  cashPaymentId: { type: String, default: null },
  about: { type: String, default: '' }, // "USh 300,000 · 4 Dec 2026 · MTN"
})
const rental = useRentalStore()

const existing = computed(() =>
  rental.payment_issues.find((i) => (props.receiptId && i.receiptId === props.receiptId) || (props.cashPaymentId && i.cashPaymentId === props.cashPaymentId)) ?? null,
)
const message = ref('')
const busy = ref(false)
const error = ref('')
const sent = ref(false)
watch(open, (v) => v && ((message.value = ''), (error.value = ''), (sent.value = false)))

const REASONS = ['The amount is wrong', 'The date is wrong', 'I paid but it is not showing', 'It was counted twice', 'It is not my payment']

async function send() {
  error.value = ''
  if (message.value.trim().length < 5) return (error.value = 'Say what is wrong (at least a few words).')
  busy.value = true
  try {
    await rental.reportPaymentIssue({ receiptId: props.receiptId, cashPaymentId: props.cashPaymentId, message: message.value.trim() })
    sent.value = true
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <BaseModal v-model="open" title="Report a problem" width="max-w-md">
    <div v-if="sent" class="py-2 text-center">
      <CheckCircle2 class="mx-auto size-10 text-emerald-600" />
      <p class="mt-3 font-medium text-slate-900">Sent to your landlord</p>
      <p class="mt-1 text-sm text-slate-600">You'll get a notification when they answer.</p>
      <button type="button" class="btn-primary mt-6 w-full" @click="open = false">Done</button>
    </div>

    <!-- Already reported: show where it stands -->
    <div v-else-if="existing" class="space-y-3 text-sm">
      <p class="rounded-xl bg-slate-50 px-3 py-2.5 text-slate-600">{{ existing.about }}</p>
      <div>
        <p class="text-xs font-semibold text-slate-500 uppercase">You wrote</p>
        <p class="mt-1 text-slate-800">{{ existing.message }}</p>
      </div>
      <div v-if="existing.status === 'resolved'" class="rounded-xl bg-emerald-50 px-3 py-2.5">
        <p class="text-xs font-semibold text-emerald-800 uppercase">Your landlord answered</p>
        <p class="mt-1 text-emerald-900">{{ existing.reply }}</p>
      </div>
      <p v-else class="rounded-xl bg-amber-50 px-3 py-2.5 text-amber-800">Waiting for your landlord to answer.</p>
      <button type="button" class="btn-secondary mt-2 w-full" @click="open = false">Close</button>
    </div>

    <form v-else class="space-y-4" @submit.prevent="send">
      <p v-if="about" class="rounded-xl bg-slate-50 px-3 py-2.5 text-sm text-slate-600">{{ about }}</p>
      <div class="flex flex-wrap gap-2">
        <button v-for="r in REASONS" :key="r" type="button" class="rounded-full bg-brand-50 px-3 py-1.5 text-xs font-semibold text-brand-700" @click="message = r">{{ r }}</button>
      </div>
      <div>
        <label class="label" for="issue-msg">What is wrong?</label>
        <textarea id="issue-msg" v-model="message" class="input min-h-28 py-2.5" maxlength="1000" placeholder="e.g. I paid 300,000 but it shows 200,000" />
      </div>
      <p v-if="error" class="form-error" role="alert">{{ error }}</p>
      <button type="submit" class="btn-primary h-12 w-full rounded-2xl" :data-busy="busy" :disabled="busy"><Flag class="size-4" /> {{ busy ? 'Sending…' : 'Send to landlord' }}</button>
    </form>
  </BaseModal>
</template>
