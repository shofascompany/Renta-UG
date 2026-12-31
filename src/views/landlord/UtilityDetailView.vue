<script setup>
import { computed, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ArrowLeft, EllipsisVertical, Pencil, Pause, Play, Trash2, HandCoins, Receipt, CheckCircle2, X } from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { askConfirm } from '@/composables/useConfirm'
import { takeFlash } from '@/lib/flash'
import { perText } from '@/lib/utilities'
import { formatUGX } from '@/utils/format'
import DropMenu from '@/components/admin/DropMenu.vue'
import EmptyState from '@/components/EmptyState.vue'
import UtilityDetail from '@/components/utilities/UtilityDetail.vue'

// One utility (landlord): the three-dot menu at the top right edits it (its own page, UtilityFormView.vue), pauses or
// deletes it; the page itself (components/utilities/UtilityDetail.vue) shows where each tenant stands today, every
// payment with its receipt, and its settings. Record a payment (under the first card) opens the Record payment page;
// once the payment is recorded it comes back here and says so.
const props = defineProps({ id: { type: String, required: true } })
const rental = useRentalStore()
const route = useRoute()
const router = useRouter()
const utility = computed(() => rental.utilityById(props.id) ?? null)

function back() {
  if (window.history.state?.back) router.back()
  else router.push('/landlord/utilities')
}
const edit = () => router.push(`/landlord/utilities/${props.id}/edit`)

const flash = ref('')
function say(text) {
  flash.value = text
  setTimeout(() => flash.value === text && (flash.value = ''), 6000)
}
// Just added or changed on its own page: say so here
const saved = takeFlash(route.path)
if (saved) say(saved)

// Pause / turn on again: the same save, only "active" changes (tenants are told when it comes back on)
async function toggle() {
  const u = utility.value
  const on = !u.active
  await askConfirm({
    title: on ? `Turn ${u.name} on again?` : `Pause ${u.name}?`,
    text: on
      ? `Tenants pay it again from today (${formatUGX(u.amount)} ${perText(u)}). They are told now. The days it was paused are not owed.`
      : 'Nobody is asked to pay it while it is paused. Payments already made stay in your records.',
    confirm: on ? 'Turn on' : 'Pause it',
    tone: on ? 'brand' : 'danger',
    action: async () => {
      await rental.saveUtility({ ...u, active: on })
      say(on ? `${u.name} is on again. Tenants have been told.` : `${u.name} is paused.`)
    },
  })
}

async function remove() {
  const u = utility.value
  const paid = rental.utilityPaymentsFor(u.id).some((p) => p.status === 'pending' || p.status === 'confirmed')
  if (paid) {
    await askConfirm({
      title: `${u.name} has payments`,
      text: 'Tenants have paid for it, so it is kept for your records and their receipts. Pause it instead: nobody is asked to pay it while it is paused.',
      confirm: u.active ? 'Pause it' : 'OK',
      cancel: 'Close',
      tone: 'brand',
      action: u.active ? () => rental.saveUtility({ ...u, active: false }).then(() => say(`${u.name} is paused.`)) : undefined,
    })
    return
  }
  const yes = await askConfirm({
    title: `Delete ${u.name}?`,
    text: 'It goes from your utilities and from your tenants’ pages. Nobody has paid it, so no record is lost.',
    confirm: 'Delete',
    tone: 'danger',
    action: () => rental.deleteUtility(u.id),
  })
  if (yes) router.replace('/landlord/utilities')
}
</script>

<template>
  <div class="mx-auto max-w-3xl">
    <!-- Back, and the three-dot menu at the top right -->
    <div class="mb-4 flex items-center justify-between gap-3">
      <button type="button" class="inline-flex items-center gap-1.5 py-1 text-sm font-medium text-slate-500 hover:text-slate-900" @click="back">
        <ArrowLeft class="size-4" /> Utilities
      </button>
      <DropMenu v-if="utility" label="Utility options" width="w-64" trigger-class="dots-btn">
        <template #trigger><EllipsisVertical class="size-5" /></template>
        <template #default="{ close }">
          <button type="button" class="menu-item" data-edit-utility @click="close(); edit()">
            <span class="menu-ico bg-brand-50 text-brand-700"><Pencil class="size-4" /></span>
            <span class="flex-1 text-left">Edit utility<span class="menu-sub">Name, amount, ways to pay, who pays</span></span>
          </button>
          <button type="button" class="menu-item" @click="close(); toggle()">
            <span class="menu-ico" :class="utility.active ? 'bg-amber-50 text-amber-700' : 'bg-emerald-50 text-emerald-700'"><component :is="utility.active ? Pause : Play" class="size-4" /></span>
            <span class="flex-1 text-left">{{ utility.active ? 'Pause' : 'Turn on again' }}<span class="menu-sub">{{ utility.active ? 'Nobody pays it for now' : 'Tenants pay it from today' }}</span></span>
          </button>
          <RouterLink :to="{ path: '/landlord/utilities', query: { tab: 'records', u: utility.id } }" class="menu-item" @click="close()">
            <span class="menu-ico bg-sky-50 text-sky-700"><Receipt class="size-4" /></span>
            <span class="flex-1 text-left">Records<span class="menu-sub">Its payments and receipts</span></span>
          </RouterLink>
          <button type="button" class="menu-item menu-item-danger" @click="close(); remove()">
            <span class="menu-ico bg-red-50 text-red-700"><Trash2 class="size-4" /></span>
            <span class="flex-1 text-left">Delete</span>
          </button>
        </template>
      </DropMenu>
    </div>

    <div v-if="flash" class="mb-4 flex items-center gap-3 rounded-2xl border border-emerald-200 bg-emerald-50 p-3.5" role="status">
      <CheckCircle2 class="size-5 shrink-0 text-emerald-600" />
      <p class="flex-1 text-sm text-emerald-800">{{ flash }}</p>
      <button class="rounded-lg p-1 text-emerald-700 hover:bg-emerald-100" aria-label="Dismiss" @click="flash = ''"><X class="size-4" /></button>
    </div>

    <template v-if="utility">
      <UtilityDetail :utility="utility">
        <!-- Under the first card. After the payment is recorded, the landlord comes back here (from=utility) -->
        <template #actions>
          <RouterLink
            v-if="utility.active"
            :to="{ path: '/landlord/utilities', query: { tab: 'record', utility: utility.id, from: 'utility' } }"
            class="btn-primary h-12 w-full rounded-2xl"
            data-record-utility
          >
            <HandCoins class="size-4" /> Record a payment for {{ utility.name }}
          </RouterLink>
        </template>
      </UtilityDetail>
    </template>

    <div v-else class="sheet">
      <EmptyState kind="missing" :title="rental.loaded ? 'This utility is no longer here' : 'Loading…'" :text="rental.loaded ? 'It may have been deleted.' : ''" to="/landlord/utilities" :action="rental.loaded ? 'Back to utilities' : ''" />
    </div>
  </div>
</template>

<style scoped>
:deep(.dots-btn) { display: flex; width: 2.75rem; height: 2.75rem; align-items: center; justify-content: center; border-radius: 9999px; color: var(--color-slate-700); background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200), 0 1px 2px rgb(15 23 42 / 0.05); transition: background-color 0.15s ease; }
:deep(.dots-btn:hover) { background: var(--color-slate-50); }
:deep(.dots-btn[aria-expanded='true']) { color: var(--color-brand-700); background: var(--color-brand-50); box-shadow: inset 0 0 0 1px var(--color-brand-200); }
</style>
