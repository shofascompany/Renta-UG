<script setup>
// The tenancy agreement of one tenant (database/65, 77, 80): one PDF, made in the app from photos of its pages
// (agreements uploaded before may be photos, one per page: they show as they are).
// It shows as a document card, the document and its title only: tap it to open it, inside the app (DocViewer),
// never in the browser. Landlord (editable): in the open agreement, a ⋮ menu next to the zoom buttons has Change
// (AgreementUpload: straight to the camera, photos of the pages put together in one PDF) and Delete; pressing and
// holding the card (right-click on computers) gives View, Change and Delete too. With none yet, "Upload" by the
// title (straight to the camera as well).
// Only this landlord and this tenant can open it (private storage, database/65). A tenant without the app can open it
// once they use the app.
// inline: a page of its own (tenant: Settings → Tenancy agreement): shown even when there is none yet, without its
// own title.
import { computed, markRaw, nextTick, ref } from 'vue'
import { FileText, Images, Upload, Trash2, RefreshCw, Eye, ScrollText, CheckCircle2, X } from '@lucide/vue'
import AgreementUpload from '@/components/AgreementUpload.vue'
import DocViewer from '@/components/DocViewer.vue'
import PressMenu from '@/components/PressMenu.vue'
import { useRentalStore } from '@/stores/rental'
import { askConfirm } from '@/composables/useConfirm'
import { usePressMenu } from '@/composables/usePressMenu'
import { currentAgreement, isPdfFile, MAX_PAGES } from '@/lib/agreement'

const props = defineProps({
  tenantId: { type: String, required: true },
  editable: { type: Boolean, default: false },
  inline: { type: Boolean, default: false },
})
const rental = useRentalStore()
const ag = computed(() => currentAgreement(rental.tenant_agreements.filter((a) => a.tenantId === props.tenantId)))
const has = computed(() => ag.value.files.length > 0)
const tenant = computed(() => rental.tenantById(props.tenantId) ?? null)
const firstName = computed(() => tenant.value?.name?.split(' ')[0] ?? 'the tenant')
const emptyText = computed(() =>
  props.editable
    ? `No agreement yet. Take or choose photos of the agreement's pages (up to ${MAX_PAGES}): they are uploaded as one PDF.`
    : 'Your landlord has not added your tenancy agreement yet. It shows here as soon as they do.',
)

// ── Open it inside the app (a private link that works for an hour, asked for when it is opened) ──
const viewerOpen = ref(false)
const viewerStart = ref(0)
const photosOnly = computed(() => ag.value.kind === 'photos')
const viewItems = computed(() =>
  ag.value.files.map((a, i) => ({
    name: photosOnly.value && ag.value.files.length > 1 ? `Page ${i + 1}` : a.fileName,
    kind: isPdfFile(a) ? 'pdf' : 'image',
    load: () => rental.fileUrl('agreements', a.filePath),
  })),
)
function view(i = 0) {
  viewerStart.value = i
  viewerOpen.value = true
}

// ── Its options: press and hold the card (right-click on computers); in the open agreement, the ⋮ next to zoom ──
const menu = usePressMenu()
const viewerActions = computed(() =>
  props.editable
    ? [
        { key: 'change', label: 'Change agreement', icon: markRaw(RefreshCw), tone: 'bg-sky-50 text-sky-700', run: () => fromViewer(startUpload) },
        { key: 'delete', label: 'Delete', icon: markRaw(Trash2), danger: true, run: () => fromViewer(remove) },
      ]
    : [],
)
// The agreement closes first: the camera or the question then shows over the page, not under the viewer
function fromViewer(then) {
  viewerOpen.value = false
  then()
}

// ── Upload / change (landlord): straight to the camera ──
const uploadOpen = ref(false)
// Opened afresh every time (if it was somehow left open with nothing on screen, it starts again)
function startUpload() {
  if (!uploadOpen.value) {
    uploadOpen.value = true
    return
  }
  uploadOpen.value = false
  nextTick(() => (uploadOpen.value = true))
}
const flash = ref('')
let flashTimer = null
function onUploaded({ pages }) {
  flash.value = `The agreement was uploaded as one PDF (${pages} page${pages === 1 ? '' : 's'}).`
  clearTimeout(flashTimer)
  flashTimer = setTimeout(() => (flash.value = ''), 6000)
}
const remove = () =>
  askConfirm({
    title: 'Delete the tenancy agreement?',
    text: `${ag.value.files.length > 1 ? `All ${ag.value.files.length} pages are` : 'It is'} removed for good, for you and ${firstName.value}.`,
    confirm: 'Delete',
    tone: 'danger',
    action: () => rental.deleteTenantAgreement(props.tenantId),
  })
</script>

<template>
  <section v-if="editable || inline || has" data-agreement>
    <h2 v-if="!inline" class="section-title flex items-center justify-between">
      <span>Tenancy agreement</span>
      <button v-if="editable && !has" type="button" class="ag-head-btn" data-agreement-upload @click="startUpload"><Upload class="size-3.5" /> Upload</button>
    </h2>

    <div class="sheet">
      <!-- The agreement, as a document: the document and its title. Tap: open it. Press and hold: its options. -->
      <div v-if="has" data-agreement-doc>
        <button type="button" class="ag-open" v-bind="menu.row('agreement')" data-agreement-view @click="menu.consumed() || view(0)">
          <span class="ag-cover" :class="[ag.kind === 'pdf' && 'ag-cover-pdf', ag.files.length > 1 && 'ag-cover-stack']" aria-hidden="true">
            <FileText v-if="ag.kind === 'pdf'" class="size-6" /><Images v-else class="size-6" />
            <span class="ag-cover-tag">{{ ag.kind === 'pdf' ? 'PDF' : ag.files.length }}</span>
          </span>
          <span class="min-w-0 flex-1 truncate font-semibold text-slate-900" data-agreement-name>Tenancy agreement</span>
        </button>
      </div>
      <div v-else class="flex items-center gap-3 px-4 py-4 sm:px-5" data-agreement-empty>
        <span class="icon-disc disc-slate"><ScrollText class="size-5" /></span>
        <p class="min-w-0 flex-1 text-sm text-slate-500">{{ emptyText }}</p>
      </div>
    </div>

    <div v-if="flash" class="mt-2 flex items-center gap-2.5 rounded-2xl border border-emerald-200 bg-emerald-50 px-3.5 py-2.5" role="status">
      <CheckCircle2 class="size-4.5 shrink-0 text-emerald-600" />
      <p class="flex-1 text-sm text-emerald-800">{{ flash }}</p>
      <button type="button" class="rounded-lg p-1 text-emerald-700 hover:bg-emerald-100" aria-label="Dismiss" @click="flash = ''"><X class="size-4" /></button>
    </div>

    <PressMenu :menu="menu" label="Agreement options">
      <template #default="{ close }">
        <button type="button" class="menu-item" role="menuitem" data-menu-view @click="close(); view(0)">
          <span class="menu-ico bg-brand-50 text-brand-700"><Eye class="size-4" /></span>
          <span class="flex-1 text-left">View agreement</span>
        </button>
        <template v-if="editable">
          <button type="button" class="menu-item" role="menuitem" data-menu-change @click="close(); startUpload()">
            <span class="menu-ico bg-sky-50 text-sky-700"><RefreshCw class="size-4" /></span>
            <span class="flex-1 text-left">Change agreement</span>
          </button>
          <button type="button" class="menu-item menu-item-danger" role="menuitem" data-menu-delete @click="close(); remove()">
            <span class="menu-ico"><Trash2 class="size-4" /></span>
            <span class="flex-1 text-left">Delete</span>
          </button>
        </template>
      </template>
    </PressMenu>

    <AgreementUpload v-if="editable" v-model="uploadOpen" :tenant-id="tenantId" :tenant-name="tenant?.name ?? ''" :replacing="has" @done="onUploaded" />
    <DocViewer v-model="viewerOpen" :items="viewItems" :start="viewerStart" title="Tenancy agreement" :actions="viewerActions" />
  </section>
</template>

<style scoped>
.ag-head-btn { display: inline-flex; align-items: center; gap: 0.3rem; font-size: 0.75rem; font-weight: 600; letter-spacing: normal; text-transform: none; color: var(--color-brand-700); }
.ag-head-btn:hover { color: var(--color-brand-800); }

/* The card: the document and its title (tap to open it; press and hold for its options) */
.ag-open { display: flex; width: 100%; align-items: center; gap: 1rem; padding: 1rem; text-align: left; transition: background-color 0.15s ease; }
@media (min-width: 640px) { .ag-open { padding: 1rem 1.25rem; } }
.ag-open:hover { background: var(--color-slate-50); }
.ag-open .ag-cover { transition: transform 0.15s ease; }
.ag-open:active .ag-cover { transform: scale(0.95); }

/* The agreement as a sheet of paper: a stack when it has several pages */
.ag-cover { position: relative; display: grid; width: 3.4rem; height: 4.2rem; flex: none; place-items: center; border-radius: 0.55rem 1rem 0.55rem 0.55rem; color: #fff; background: linear-gradient(150deg, #2dd4bf, #0f766e); box-shadow: 0 10px 22px -12px rgb(15 118 110 / 0.8); }
.ag-cover::after { content: ''; position: absolute; top: 0; right: 0; width: 0.9rem; height: 0.9rem; border-radius: 0 1rem 0 0.35rem; background: rgb(255 255 255 / 0.35); }
.ag-cover-pdf { background: linear-gradient(150deg, #fb7185, #be123c); box-shadow: 0 10px 22px -12px rgb(190 18 60 / 0.8); }
.ag-cover-stack { box-shadow: 0.3rem 0.3rem 0 -0.05rem var(--color-white), 0.3rem 0.3rem 0 0.05rem var(--color-slate-200), 0 10px 22px -12px rgb(15 118 110 / 0.8); }
.ag-cover-pdf.ag-cover-stack { box-shadow: 0.3rem 0.3rem 0 -0.05rem var(--color-white), 0.3rem 0.3rem 0 0.05rem var(--color-slate-200), 0 10px 22px -12px rgb(190 18 60 / 0.8); }
.ag-cover-tag { position: absolute; bottom: 0.3rem; left: 50%; transform: translateX(-50%); border-radius: 999px; padding: 0.05rem 0.4rem; font-size: 0.6rem; font-weight: 800; letter-spacing: 0.04em; color: #0f172a; background: #fff; }
</style>
