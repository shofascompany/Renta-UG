<script setup>
// A tenancy agreement (database/65, 77, 80, 81): one PDF, made in the app from photos of its pages (agreements uploaded
// before may be photos, one per page: they show as they are). Whose:
//   tenantId    a tenant's agreement: their own when the landlord gave them one, otherwise the agreement of the property
//               they live in (their house's, or their rental's: every room in it). Landlord: "Change for <name>" gives
//               them their own, and deleting their own brings the property's back.
//   rentalId / propertyId   the agreement of a whole rental business (every room) or a house, on its page: every tenant
//               living there sees it, tenants added later too, unless they have their own.
// It shows as a document card, the document and its title only: tap it to open it, inside the app (DocViewer), never in
// the browser. Landlord (editable): in the open agreement, a download icon at the top, and a ⋮ menu next to the zoom
// buttons with Change (AgreementUpload: straight to the camera, photos of the pages put together in one PDF; its library
// icon starts from an agreement already in use) and Delete; pressing and holding the card
// (right-click on computers) gives View, Change and Delete too. With none yet, "Upload" by the title.
// Only the landlord and the tenants it is for can open it (private storage, database/65, 81). A tenant without the app
// can open it once they use the app.
// inline: a page of its own (tenant: Settings → Tenancy agreement): shown even when there is none yet, without its own
// title.
import { computed, markRaw, nextTick, ref } from 'vue'
import { FileText, Images, Upload, Trash2, RefreshCw, Eye, ScrollText, CheckCircle2, X } from '@lucide/vue'
import AgreementUpload from '@/components/AgreementUpload.vue'
import DocViewer from '@/components/DocViewer.vue'
import PressMenu from '@/components/PressMenu.vue'
import { useRentalStore } from '@/stores/rental'
import { askConfirm } from '@/composables/useConfirm'
import { usePressMenu } from '@/composables/usePressMenu'
import { agreementSaveName, currentAgreement, isPdfFile, MAX_PAGES } from '@/lib/agreement'

const props = defineProps({
  tenantId: { type: String, default: null },
  rentalId: { type: String, default: null },
  propertyId: { type: String, default: null },
  editable: { type: Boolean, default: false },
  inline: { type: Boolean, default: false },
})
const rental = useRentalStore()

// A property's own page (no tenant given) or a tenant's
const placeMode = computed(() => !props.tenantId && Boolean(props.rentalId || props.propertyId))
const tenant = computed(() => (props.tenantId ? (rental.tenantById(props.tenantId) ?? null) : null))
const firstName = computed(() => tenant.value?.name?.split(' ')[0] ?? 'this tenant')
// The property: the one given, or the one the tenant lives in now ({ rentalId } | { propertyId }, with its name)
const place = computed(() => {
  if (placeMode.value) {
    return props.rentalId
      ? { rentalId: props.rentalId, name: rental.rentalById(props.rentalId)?.name ?? 'this rental' }
      : { propertyId: props.propertyId, name: rental.propertyById(props.propertyId)?.name ?? 'this house' }
  }
  return props.tenantId ? rental.agreementPlaceOf(props.tenantId) : null
})
const own = computed(() => currentAgreement(props.tenantId ? rental.tenant_agreements.filter((a) => a.tenantId === props.tenantId) : []))
const placeAg = computed(() => currentAgreement(place.value ? rental.placeAgreementRows(place.value) : []))
const hasOwn = computed(() => own.value.files.length > 0)
const hasPlace = computed(() => placeAg.value.files.length > 0)
// What shows: a property's own agreement; for a tenant, their own, otherwise their property's
const fromPlace = computed(() => !placeMode.value && !hasOwn.value && hasPlace.value)
const ag = computed(() => (placeMode.value || fromPlace.value ? placeAg.value : own.value))
const has = computed(() => ag.value.files.length > 0)
const everyone = computed(() => (place.value?.rentalId ? 'every tenant in its rooms' : 'every tenant of this house'))

// One small line under the title, for the landlord: who it is for
const note = computed(() => {
  if (!props.editable || !has.value) return ''
  if (placeMode.value) return place.value?.rentalId ? 'For every room in this rental' : 'For every tenant of this house'
  if (fromPlace.value) return `The agreement of ${place.value?.name}`
  return hasPlace.value ? `Only for ${firstName.value}` : ''
})
const emptyText = computed(() => {
  if (!props.editable) return 'Your landlord has not added your tenancy agreement yet. It shows here as soon as they do.'
  if (placeMode.value) {
    return `No agreement yet. Upload one here and ${everyone.value} sees it, tenants added later too. A tenant can still be given their own.`
  }
  const also = place.value ? ` Or upload one on the page of ${place.value.name}, for every tenant there.` : ''
  return `No agreement yet. Take or choose photos of the agreement's pages (up to ${MAX_PAGES}): they are uploaded as one PDF.${also}`
})

// ── Open it inside the app (a private link that works for an hour, asked for when it is opened) ──
const viewerOpen = ref(false)
const viewerStart = ref(0)
const photosOnly = computed(() => ag.value.kind === 'photos')
// Landlord: a download icon at the top saves it as "Tenancy agreement.pdf"
const viewItems = computed(() =>
  ag.value.files.map((a, i, all) => ({
    name: photosOnly.value && all.length > 1 ? `Page ${i + 1}` : a.fileName,
    kind: isPdfFile(a) ? 'pdf' : 'image',
    saveAs: agreementSaveName(a, i, all.length),
    load: () => rental.fileUrl('agreements', a.filePath),
  })),
)
function view(i = 0) {
  viewerStart.value = i
  viewerOpen.value = true
}

// ── Its options: press and hold the card (right-click on computers); in the open agreement, the ⋮ next to zoom ──
// The property's agreement on a tenant's page: it can be changed for this tenant only (deleting it is on the
// property's page). A tenant's own, when the property has one: deleting it brings the property's back.
const changeLabel = computed(() => (fromPlace.value ? `Change for ${firstName.value}` : 'Change agreement'))
const canDelete = computed(() => props.editable && has.value && !fromPlace.value)
const deleteLabel = computed(() => (!placeMode.value && hasPlace.value ? `Delete ${firstName.value}'s own` : 'Delete'))
const menu = usePressMenu()
const viewerActions = computed(() =>
  props.editable
    ? [
        { key: 'change', label: changeLabel.value, icon: markRaw(RefreshCw), tone: 'bg-sky-50 text-sky-700', run: () => fromViewer(startUpload) },
        ...(canDelete.value ? [{ key: 'delete', label: deleteLabel.value, icon: markRaw(Trash2), danger: true, run: () => fromViewer(remove) }] : []),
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
// Who the upload is for: this property, or this tenant (their own)
const upload = computed(() =>
  placeMode.value
    ? { tenantId: null, rentalId: place.value?.rentalId ?? null, propertyId: place.value?.propertyId ?? null, name: place.value?.name ?? '', replacing: has.value, title: '' }
    : { tenantId: props.tenantId, rentalId: null, propertyId: null, name: tenant.value?.name ?? '', replacing: hasOwn.value, title: fromPlace.value ? `Agreement for ${firstName.value}` : '' },
)
const flash = ref('')
let flashTimer = null
function onUploaded({ pages }) {
  const who = placeMode.value ? ` ${everyone.value[0].toUpperCase()}${everyone.value.slice(1)} sees it.` : hasPlace.value ? ` Only ${firstName.value} sees this one.` : ''
  flash.value = `The agreement was uploaded as one PDF (${pages} page${pages === 1 ? '' : 's'}).${who}`
  clearTimeout(flashTimer)
  flashTimer = setTimeout(() => (flash.value = ''), 6000)
}
function remove() {
  const pagesText = ag.value.files.length > 1 ? `All ${ag.value.files.length} pages are` : 'It is'
  if (placeMode.value) {
    return askConfirm({
      title: `Delete the tenancy agreement of ${place.value?.name}?`,
      text: `${pagesText} removed for good. Tenants living there no longer see it (a tenant with their own keeps theirs).`,
      confirm: 'Delete',
      tone: 'danger',
      action: () => rental.deletePlaceAgreement(place.value),
    })
  }
  return askConfirm({
    title: hasPlace.value ? `Delete ${firstName.value}'s own agreement?` : 'Delete the tenancy agreement?',
    text: hasPlace.value
      ? `${pagesText} removed for good. ${firstName.value} then sees the agreement of ${place.value?.name} again.`
      : `${pagesText} removed for good, for you and ${firstName.value}.`,
    confirm: 'Delete',
    tone: 'danger',
    action: () => rental.deleteTenantAgreement(props.tenantId),
  })
}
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
          <span class="min-w-0 flex-1">
            <span class="block truncate font-semibold text-slate-900" data-agreement-name>Tenancy agreement</span>
            <span v-if="note" class="mt-0.5 block truncate text-xs text-slate-500" data-agreement-note>{{ note }}</span>
          </span>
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
            <span class="flex-1 text-left">{{ changeLabel }}</span>
          </button>
          <button v-if="canDelete" type="button" class="menu-item menu-item-danger" role="menuitem" data-menu-delete @click="close(); remove()">
            <span class="menu-ico"><Trash2 class="size-4" /></span>
            <span class="flex-1 text-left">{{ deleteLabel }}</span>
          </button>
        </template>
      </template>
    </PressMenu>

    <AgreementUpload
      v-if="editable"
      v-model="uploadOpen"
      :tenant-id="upload.tenantId"
      :rental-id="upload.rentalId"
      :property-id="upload.propertyId"
      :name="upload.name"
      :replacing="upload.replacing"
      :title="upload.title"
      @done="onUploaded"
    />
    <DocViewer v-model="viewerOpen" :items="viewItems" :start="viewerStart" title="Tenancy agreement" :actions="viewerActions" :downloadable="editable" />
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
