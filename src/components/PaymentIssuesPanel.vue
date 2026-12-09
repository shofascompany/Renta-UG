<script setup>
// Landlord: payment problems reported by tenants (database/65). Open ones first; answer one to close it, and the
// tenant is told the answer.
import { computed, ref } from 'vue'
import { Flag, CheckCircle2 } from '@lucide/vue'
import BaseModal from '@/components/BaseModal.vue'
import { useRentalStore } from '@/stores/rental'
import { formatDate } from '@/utils/format'

const rental = useRentalStore()
const showClosed = ref(false)
const open = computed(() => rental.payment_issues.filter((i) => i.status === 'open'))
const closed = computed(() => rental.payment_issues.filter((i) => i.status === 'resolved').slice(0, 20))
const shown = computed(() => (showClosed.value ? [...open.value, ...closed.value] : open.value))
const nameOf = (id) => rental.tenantById(id)?.name ?? 'A tenant'

const answering = ref(null)
const reply = ref('')
const busy = ref(false)
const error = ref('')
const start = (i) => ((answering.value = i), (reply.value = ''), (error.value = ''))
async function send() {
  error.value = ''
  if (reply.value.trim().length < 2) return (error.value = 'Write a short answer for your tenant.')
  busy.value = true
  try {
    await rental.resolvePaymentIssue(answering.value.id, reply.value.trim())
    answering.value = null
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <section v-if="rental.payment_issues.length" id="payment-issues" class="rise" style="--d: 50ms">
    <h2 class="section-title flex items-center justify-between">
      <span>Payment problems</span>
      <button v-if="closed.length" type="button" class="text-xs font-semibold text-brand-700" @click="showClosed = !showClosed">{{ showClosed ? 'Hide answered' : 'Show answered' }}</button>
    </h2>
    <div class="sheet" :class="open.length && 'border-amber-200'">
      <p v-if="!shown.length" class="px-4 py-4 text-sm text-slate-500 sm:px-5">No open problems. Every report has been answered.</p>
      <ul v-else class="divide-y divide-slate-100">
        <li v-for="i in shown" :key="i.id" class="flex items-start gap-3 px-4 py-3.5 sm:px-5">
          <span class="icon-tile size-10" :class="i.status === 'open' ? 'tile-amber' : 'tile-teal'"><Flag v-if="i.status === 'open'" class="size-5" /><CheckCircle2 v-else class="size-5" /></span>
          <div class="min-w-0 flex-1 text-sm">
            <p class="font-semibold text-slate-900">{{ nameOf(i.tenantId) }} <span class="font-normal text-slate-500">· {{ formatDate(i.createdAt) }}</span></p>
            <p class="text-xs text-slate-500">{{ i.about }}</p>
            <p class="mt-1 text-slate-700">"{{ i.message }}"</p>
            <p v-if="i.reply" class="mt-1.5 rounded-lg bg-emerald-50 px-2.5 py-1.5 text-emerald-900"><strong>You answered:</strong> {{ i.reply }}</p>
          </div>
          <button v-if="i.status === 'open'" type="button" class="btn-primary h-9 shrink-0 rounded-xl px-3 text-sm" @click="start(i)">Answer</button>
        </li>
      </ul>
    </div>

    <BaseModal :model-value="Boolean(answering)" title="Answer your tenant" width="max-w-md" @update:model-value="(v) => !v && (answering = null)">
      <form v-if="answering" class="space-y-4" @submit.prevent="send">
        <div class="rounded-xl bg-slate-50 px-3 py-2.5 text-sm">
          <p class="font-medium text-slate-900">{{ nameOf(answering.tenantId) }} · {{ answering.about }}</p>
          <p class="mt-1 text-slate-600">"{{ answering.message }}"</p>
        </div>
        <div>
          <label class="label" for="issue-reply">Your answer</label>
          <textarea id="issue-reply" v-model="reply" class="input min-h-28 py-2.5" maxlength="1000" placeholder="e.g. Checked my MTN messages: you're right, I've corrected it." />
          <p class="mt-1.5 text-xs text-slate-500">If the record was wrong, correct it first (edit or reverse the payment), then answer. Answering closes the report.</p>
        </div>
        <p v-if="error" class="form-error" role="alert">{{ error }}</p>
        <button type="submit" class="btn-primary h-12 w-full rounded-2xl" :data-busy="busy" :disabled="busy">{{ busy ? 'Sending…' : 'Send answer and close' }}</button>
      </form>
    </BaseModal>
  </section>
</template>
