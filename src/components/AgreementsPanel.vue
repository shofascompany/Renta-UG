<script setup>
// Signed tenancy agreement of one tenant (database/65, 77): a photo, chosen from the phone or taken with the camera.
// No dates are typed: the agreement runs for the tenant's stay, from the day they moved into the room (the same
// "Tenant since" day as on their page) until they are removed from it.
// Landlord (editable): upload, delete, for any of their tenants (with or without a smartphone). Tenant: open their own.
// Nobody else can open it (private storage, database/65). A tenant without the app can open it once they use the app.
// inline: a page of its own (tenant: Settings → Tenancy agreement): shown even when there is none yet, without its
// own title, and each photo shows right in the page (tap it to open it full size).
import { computed, onBeforeUnmount, reactive, ref, watch } from 'vue'
import { FileText, ImageIcon, Upload, ExternalLink, Trash2, Loader2, Camera, Images, CalendarRange, Lock, RefreshCw } from '@lucide/vue'
import BaseModal from '@/components/BaseModal.vue'
import CameraCapture from '@/components/CameraCapture.vue'
import { useRentalStore } from '@/stores/rental'
import { useAuthStore } from '@/stores/auth'
import { askConfirm } from '@/composables/useConfirm'
import { formatDate } from '@/utils/format'
import { shrinkPhoto } from '@/lib/photo'

const props = defineProps({
  tenantId: { type: String, required: true },
  editable: { type: Boolean, default: false },
  inline: { type: Boolean, default: false },
})
const rental = useRentalStore()
const auth = useAuthStore()
const list = computed(() =>
  rental.tenant_agreements.filter((a) => a.tenantId === props.tenantId).sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt))),
)
const isPhoto = (a) => /\.(jpe?g|png|webp)$/i.test(a.filePath ?? a.fileName ?? '')

// ── The stay the agreement covers ──
const tenant = computed(() => rental.tenantById(props.tenantId) ?? null)
const firstName = computed(() => tenant.value?.name?.split(' ')[0] ?? 'the tenant')
const movedIn = computed(() => tenant.value?.leaseStart ?? tenant.value?.createdAt ?? null)
const inRoom = computed(() => Boolean(tenant.value?.propertyId))
const removedOn = computed(() => (inRoom.value ? null : tenant.value?.endedAt ?? null))
const mine = computed(() => !props.editable && auth.isTenant) // the tenant reading their own
const fromText = computed(() => (movedIn.value ? formatDate(movedIn.value) : 'the day they move in'))
const toText = computed(() => {
  if (inRoom.value) return mine.value ? 'Until you leave the room' : `Until ${firstName.value} is removed from the room`
  return removedOn.value ? `${formatDate(removedOn.value)} (removed from the room)` : 'Removed from the room'
})

// Who can open it. A tenant without the app (or not registered yet) has no login to open it with until they do.
const onApp = computed(() => Boolean(tenant.value?.usesApp))
const lockText = computed(() => {
  if (!props.editable) return 'Only you and your landlord can open it.'
  return onApp.value ? `Only you and ${firstName.value} can open it.` : `Only you can open it. ${firstName.value} can too once they use the app.`
})
const emptyText = computed(() =>
  props.editable
    ? 'No agreement yet. Take a photo of the signed agreement, or choose one from your phone.'
    : 'Your landlord has not added your signed agreement yet. It shows here as soon as they do.',
)

// ── inline: each photo right in the page (a private link that works for an hour) ──
const photoUrls = reactive({}) // file path → url | '' (could not load) ; missing while loading
async function loadPhoto(path) {
  delete photoUrls[path]
  photoUrls[path] = (await rental.fileUrl('agreements', path)) || ''
}
watch(
  () => (props.inline ? list.value.filter(isPhoto).map((a) => a.filePath) : []),
  (paths) => paths.filter((p) => !(p in photoUrls)).forEach(loadPhoto),
  { immediate: true },
)

// ── Open (landlord and this tenant only) ──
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

// ── Upload (landlord): a photo from the phone, or one taken now with the camera ──
// "Take a photo" opens the device's camera inside Renta (CameraCapture), on phones and computers alike. The phone's
// own camera app (cameraInput) is only the way out when that camera can't be used.
const cameraOpen = ref(false)
const cameraInput = ref(null)
const galleryInput = ref(null)
const form = reactive({ open: false, file: null, preview: '', busy: false, error: '' })
const clearPreview = () => {
  if (form.preview) URL.revokeObjectURL(form.preview)
  form.preview = ''
}
function startUpload() {
  clearPreview()
  Object.assign(form, { open: true, file: null, busy: false, error: '' })
}
function picked(e) {
  const raw = e.target.files?.[0] ?? null
  e.target.value = '' // the same photo can be picked again
  if (raw) usePhoto(raw)
}
async function usePhoto(raw) {
  form.error = ''
  if (!/^image\//.test(raw.type)) return (form.error = 'Choose a photo of the agreement (JPG or PNG).')
  form.busy = true
  try {
    const file = await shrinkPhoto(raw)
    clearPreview()
    form.file = file
    form.preview = URL.createObjectURL(file)
  } finally {
    form.busy = false
  }
}
const fileName = () => {
  const day = new Date().toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' })
  const name = tenant.value?.name ? ` · ${tenant.value.name}` : ''
  return `Tenancy agreement${name} · ${day}.jpg`.replace(/[\\/]/g, '-')
}
async function save() {
  if (!form.file || form.busy) return
  form.error = ''
  form.busy = true
  try {
    const ext = form.file.type === 'image/png' ? 'png' : form.file.type === 'image/webp' ? 'webp' : 'jpg'
    const named = new File([form.file], fileName().replace(/\.jpg$/, `.${ext}`), { type: form.file.type })
    await rental.uploadAgreement({ tenantId: props.tenantId, file: named })
    form.open = false
    clearPreview()
    form.file = null
  } catch (e) {
    form.error = e.message
  } finally {
    form.busy = false
  }
}
onBeforeUnmount(clearPreview)

const remove = (a) =>
  askConfirm({
    title: 'Delete this agreement?',
    text: `${a.fileName} is removed for good, for you and your tenant.`,
    confirm: 'Delete',
    action: () => rental.deleteAgreement(a),
  })
</script>

<template>
  <section v-if="editable || inline || list.length">
    <h2 v-if="!inline" class="section-title flex items-center justify-between">
      <span>Tenancy agreement</span>
      <button v-if="editable" type="button" class="inline-flex items-center gap-1 text-xs font-semibold text-brand-700" data-agreement-upload @click="startUpload"><Upload class="size-3.5" /> Upload</button>
    </h2>
    <div class="sheet">
      <!-- The time it covers: the whole stay -->
      <div class="flex items-start gap-3 border-b border-slate-100 px-4 py-3.5 sm:px-5" data-agreement-period>
        <span class="icon-disc disc-sky"><CalendarRange class="size-5" /></span>
        <div class="min-w-0 flex-1 text-sm">
          <p class="text-xs font-semibold tracking-[0.1em] text-slate-400 uppercase">Runs for the whole stay</p>
          <p class="mt-1 text-slate-700"><span class="text-slate-500">From</span> <strong class="font-semibold text-slate-900">{{ fromText }}</strong><span v-if="movedIn" class="text-slate-500"> (moved in)</span></p>
          <p class="mt-0.5 text-slate-700"><span class="text-slate-500">To</span> <strong class="font-semibold" :class="inRoom ? 'text-emerald-700' : 'text-slate-900'">{{ toText }}</strong></p>
        </div>
      </div>

      <p v-if="!list.length" class="px-4 py-4 text-sm text-slate-500 sm:px-5" data-agreement-empty>{{ emptyText }}</p>
      <ul v-else class="divide-y divide-slate-100">
        <li v-for="a in list" :key="a.id" class="px-4 py-3.5 sm:px-5">
          <div class="flex items-center gap-3">
            <span class="icon-disc disc-brand"><ImageIcon v-if="isPhoto(a)" class="size-5" /><FileText v-else class="size-5" /></span>
            <div class="min-w-0 flex-1">
              <p class="truncate text-sm font-medium text-slate-900">{{ a.fileName }}</p>
              <p class="truncate text-xs text-slate-500">Uploaded {{ formatDate(a.createdAt) }}</p>
            </div>
            <button type="button" class="grid size-9 shrink-0 place-items-center rounded-lg text-brand-700 hover:bg-brand-50" :aria-label="`Open ${a.fileName}`" title="Open" @click="view(a)">
              <Loader2 v-if="opening === a.id" class="size-4 animate-spin" /><ExternalLink v-else class="size-4" />
            </button>
            <button v-if="editable" type="button" class="grid size-9 shrink-0 place-items-center rounded-lg text-red-500 hover:bg-red-50" aria-label="Delete" title="Delete" @click="remove(a)"><Trash2 class="size-4" /></button>
          </div>
          <!-- inline: the photo itself, right here (tap it to open it full size) -->
          <template v-if="inline && isPhoto(a)">
            <button v-if="photoUrls[a.filePath]" type="button" class="mt-3 block w-full overflow-hidden rounded-2xl border border-slate-200 bg-slate-50" :aria-label="`Open ${a.fileName} full size`" @click="view(a)">
              <img :src="photoUrls[a.filePath]" :alt="`Photo of ${a.fileName}`" class="max-h-[75dvh] w-full object-contain" @error="photoUrls[a.filePath] = ''" />
            </button>
            <div v-else-if="photoUrls[a.filePath] === ''" class="mt-3 flex flex-col items-center gap-2 rounded-2xl border border-slate-200 bg-slate-50 px-4 py-6 text-center" role="alert">
              <p class="text-sm text-slate-600">The photo couldn't load. Check your internet connection.</p>
              <button type="button" class="inline-flex items-center gap-1.5 text-sm font-semibold text-brand-700" @click="loadPhoto(a.filePath)"><RefreshCw class="size-4" /> Try again</button>
            </div>
            <div v-else class="skeleton mt-3 h-72 w-full rounded-2xl" aria-label="Loading the photo" />
            <p v-if="photoUrls[a.filePath]" class="mt-2 text-center text-xs text-slate-500">Tap the photo to open it full size.</p>
          </template>
        </li>
      </ul>
      <p class="flex items-center gap-1.5 border-t border-slate-100 px-4 py-2.5 text-xs text-slate-500 sm:px-5">
        <Lock class="size-3.5 shrink-0" />
        {{ lockText }}
      </p>
    </div>
    <p v-if="error" class="form-error mt-2" role="alert">{{ error }}</p>

    <BaseModal v-if="editable" v-model="form.open" title="Upload agreement" width="max-w-md">
      <div class="space-y-4">
        <!-- Hidden pickers: the phone's own camera app (only when Renta can't use the camera), or the phone's photos -->
        <input ref="cameraInput" type="file" accept="image/*" capture="environment" class="hidden" @change="picked" />
        <input ref="galleryInput" type="file" accept="image/*" class="hidden" @change="picked" />

        <template v-if="!form.file">
          <p class="text-sm text-slate-600">A clear photo of the signed agreement, every word readable.</p>
          <div class="grid grid-cols-2 gap-2.5">
            <button type="button" class="pick-btn" :disabled="form.busy" data-agreement-camera @click="cameraOpen = true">
              <span class="pick-ico pick-cam"><Camera class="size-6" /></span>
              <span class="text-sm font-semibold text-slate-900">Take a photo</span>
              <span class="text-[11px] text-slate-500">Opens the camera</span>
            </button>
            <button type="button" class="pick-btn" :disabled="form.busy" data-agreement-gallery @click="galleryInput?.click()">
              <span class="pick-ico pick-gal"><Images class="size-6" /></span>
              <span class="text-sm font-semibold text-slate-900">From the phone</span>
              <span class="text-[11px] text-slate-500">Choose a saved photo</span>
            </button>
          </div>
          <p v-if="form.busy" class="flex items-center gap-2 text-xs text-slate-500"><Loader2 class="size-3.5 animate-spin" /> Getting the photo ready…</p>
        </template>

        <template v-else>
          <div class="overflow-hidden rounded-2xl border border-slate-200 bg-slate-50">
            <img :src="form.preview" alt="The agreement photo to upload" class="max-h-[50dvh] w-full object-contain" />
          </div>
          <button type="button" class="inline-flex items-center gap-1.5 text-sm font-semibold text-brand-700" :disabled="form.busy" @click="(form.file = null), clearPreview()">
            <RefreshCw class="size-4" /> Use another photo
          </button>
        </template>

        <p class="flex items-start gap-1.5 text-xs text-slate-500"><Lock class="mt-0.5 size-3.5 shrink-0" /> {{ lockText }} It covers the whole stay: from moving in until {{ firstName }} is removed from the room.</p>
        <p v-if="form.error" class="form-error" role="alert">{{ form.error }}</p>
        <button v-if="form.file" type="button" class="btn-primary h-12 w-full rounded-2xl" :data-busy="form.busy" :disabled="form.busy" @click="save">
          <Loader2 v-if="form.busy" class="size-4 animate-spin" /><Upload v-else class="size-4" /> {{ form.busy ? 'Uploading…' : 'Upload' }}
        </button>
      </div>
    </BaseModal>

    <!-- Take a photo: the device's camera, live -->
    <CameraCapture
      v-if="editable"
      v-model="cameraOpen"
      title="Photo of the agreement"
      hint="Fit the whole page inside the frame, then tap the round button."
      @photo="usePhoto"
      @camera-app="cameraInput?.click()"
      @gallery="galleryInput?.click()"
    />
  </section>
</template>

<style scoped>
.pick-btn {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 0.3rem;
  border-radius: 1.1rem;
  padding: 1rem 0.75rem;
  text-align: center;
  background: var(--color-white);
  box-shadow: inset 0 0 0 1.5px var(--color-slate-200);
  transition: box-shadow 0.15s ease, transform 0.12s ease;
}
.pick-btn:hover { box-shadow: inset 0 0 0 1.5px var(--color-brand-300); }
.pick-btn:active { transform: scale(0.97); }
.pick-btn:disabled { opacity: 0.6; }
.pick-ico { display: flex; width: 3rem; height: 3rem; align-items: center; justify-content: center; border-radius: 1rem; margin-bottom: 0.25rem; color: #fff; }
.pick-cam { background: linear-gradient(140deg, #2dd4bf, #0f766e); box-shadow: 0 8px 18px -10px rgb(15 118 110 / 0.8); }
.pick-gal { background: linear-gradient(140deg, #38bdf8, #0369a1); box-shadow: 0 8px 18px -10px rgb(3 105 161 / 0.8); }
</style>
