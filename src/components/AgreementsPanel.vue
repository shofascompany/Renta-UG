<script setup>
// Signed tenancy agreements of one tenant (database/65): a PDF or a photo, with the dates it runs.
// Landlord (editable): upload, change the dates, delete. Tenant: open their own.
// Reminders go out by themselves 30, 7 and 1 day(s) before the end date, and on the day (server/sms.js).
import { computed, reactive, ref } from 'vue'
import { FileText, Upload, ExternalLink, Trash2, CalendarClock, Loader2 } from '@lucide/vue'
import BaseModal from '@/components/BaseModal.vue'
import { useRentalStore } from '@/stores/rental'
import { askConfirm } from '@/composables/useConfirm'
import { formatDate } from '@/utils/format'

const props = defineProps({
  tenantId: { type: String, required: true },
  editable: { type: Boolean, default: false },
})
const rental = useRentalStore()
const list = computed(() =>
  rental.tenant_agreements.filter((a) => a.tenantId === props.tenantId).sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt))),
)
const todayIso = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Africa/Kampala' })
const daysLeft = (a) => (a.endsOn ? Math.round((new Date(a.endsOn) - new Date(todayIso())) / 86400000) : null)
const endText = (a) => {
  const d = daysLeft(a)
  if (d === null) return 'No end date'
  if (d < 0) return `Ended ${formatDate(a.endsOn)}`
  if (d === 0) return 'Ends today'
  return `Ends ${formatDate(a.endsOn)} · ${d} day${d === 1 ? '' : 's'} left`
}
const endClass = (a) => {
  const d = daysLeft(a)
  return d === null ? 'text-slate-500' : d < 0 ? 'text-red-600' : d <= 30 ? 'text-amber-700' : 'text-slate-500'
}

const opening = ref(null)
const error = ref('')
async function view(a) {
  error.value = ''
  opening.value = a.id
  // Open the tab first (phones block tabs opened after a wait), then send it to the file
  const tab = window.open('', '_blank')
  const url = await rental.fileUrl('agreements', a.filePath)
  opening.value = null
  if (!url) {
    tab?.close()
    error.value = 'Could not open the file. Check your internet and try again.'
    return
  }
  if (tab) tab.location.href = url
  else window.location.href = url
}

// ── Upload / change dates (landlord) ──
const form = reactive({ open: false, id: null, file: null, startsOn: '', endsOn: '', busy: false, error: '' })
const startUpload = () => Object.assign(form, { open: true, id: null, file: null, startsOn: '', endsOn: '', busy: false, error: '' })
const startDates = (a) => Object.assign(form, { open: true, id: a.id, file: null, startsOn: a.startsOn ?? '', endsOn: a.endsOn ?? '', busy: false, error: '' })
const pick = (e) => (form.file = e.target.files?.[0] ?? null)
async function save() {
  form.error = ''
  if (form.startsOn && form.endsOn && form.endsOn < form.startsOn) return (form.error = 'The end date must be after the start date.')
  form.busy = true
  try {
    if (form.id) await rental.updateAgreementDates(form.id, { startsOn: form.startsOn, endsOn: form.endsOn })
    else await rental.uploadAgreement({ tenantId: props.tenantId, file: form.file, startsOn: form.startsOn, endsOn: form.endsOn })
    form.open = false
  } catch (e) {
    form.error = e.message
  } finally {
    form.busy = false
  }
}
const remove = (a) =>
  askConfirm({
    title: 'Delete this agreement?',
    text: `${a.fileName} is removed for good, for you and your tenant.`,
    confirm: 'Delete',
    action: () => rental.deleteAgreement(a),
  })
</script>

<template>
  <section v-if="editable || list.length">
    <h2 class="section-title flex items-center justify-between">
      <span>Tenancy agreement</span>
      <button v-if="editable" type="button" class="inline-flex items-center gap-1 text-xs font-semibold text-brand-700" @click="startUpload"><Upload class="size-3.5" /> Upload</button>
    </h2>
    <div class="sheet">
      <p v-if="!list.length" class="px-4 py-4 text-sm text-slate-500 sm:px-5">
        No agreement yet. Upload the signed agreement (PDF or a photo) and its end date: you and your tenant get reminders before it ends.
      </p>
      <ul v-else class="divide-y divide-slate-100">
        <li v-for="a in list" :key="a.id" class="flex items-center gap-3 px-4 py-3.5 sm:px-5">
          <span class="icon-disc disc-brand"><FileText class="size-5" /></span>
          <div class="min-w-0 flex-1">
            <p class="truncate text-sm font-medium text-slate-900">{{ a.fileName }}</p>
            <p class="truncate text-xs" :class="endClass(a)">
              <template v-if="a.startsOn">From {{ formatDate(a.startsOn) }} · </template>{{ endText(a) }}
            </p>
          </div>
          <button type="button" class="grid size-9 shrink-0 place-items-center rounded-lg text-brand-700 hover:bg-brand-50" :aria-label="`Open ${a.fileName}`" title="Open" @click="view(a)">
            <Loader2 v-if="opening === a.id" class="size-4 animate-spin" /><ExternalLink v-else class="size-4" />
          </button>
          <template v-if="editable">
            <button type="button" class="grid size-9 shrink-0 place-items-center rounded-lg text-slate-500 hover:bg-slate-100" aria-label="Change the dates" title="Change the dates" @click="startDates(a)"><CalendarClock class="size-4" /></button>
            <button type="button" class="grid size-9 shrink-0 place-items-center rounded-lg text-red-500 hover:bg-red-50" aria-label="Delete" title="Delete" @click="remove(a)"><Trash2 class="size-4" /></button>
          </template>
        </li>
      </ul>
    </div>
    <p v-if="error" class="form-error mt-2" role="alert">{{ error }}</p>

    <BaseModal v-if="editable" v-model="form.open" :title="form.id ? 'Agreement dates' : 'Upload agreement'" width="max-w-md">
      <form class="space-y-4" @submit.prevent="save">
        <div v-if="!form.id">
          <label class="label" for="ag-file">Signed agreement</label>
          <input id="ag-file" type="file" accept="application/pdf,image/jpeg,image/png,image/webp" class="input py-2" @change="pick" />
          <p class="mt-1.5 text-xs text-slate-500">PDF or a clear photo, up to 10 MB. Only you and this tenant can open it.</p>
        </div>
        <div class="grid grid-cols-2 gap-3">
          <div><label class="label" for="ag-start">Starts</label><input id="ag-start" v-model="form.startsOn" type="date" class="input" /></div>
          <div><label class="label" for="ag-end">Ends</label><input id="ag-end" v-model="form.endsOn" type="date" class="input" /></div>
        </div>
        <p class="text-xs text-slate-500">With an end date, you and your tenant are reminded 30, 7 and 1 day(s) before it ends, and on the day.</p>
        <p v-if="form.error" class="form-error" role="alert">{{ form.error }}</p>
        <button type="submit" class="btn-primary h-12 w-full rounded-2xl" :data-busy="form.busy" :disabled="form.busy || (!form.id && !form.file)">
          {{ form.busy ? 'Saving…' : form.id ? 'Save dates' : 'Upload' }}
        </button>
      </form>
    </BaseModal>
  </section>
</template>
