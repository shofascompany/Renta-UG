<script setup>
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { Inbox, Wallet, Banknote, Bug, Crown, DoorOpen, ShieldCheck, UserPlus, Megaphone, ChevronRight, Check, Copy, Trash2, EllipsisVertical, CheckCheck, X, FileDown, Zap } from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { useAuthStore } from '@/stores/auth'
import { timeAgo } from '@/utils/format'
import AdminHeader from '@/components/admin/AdminHeader.vue'
import DropMenu from '@/components/admin/DropMenu.vue'
import EmptyState from '@/components/EmptyState.vue'
import NotificationCard from '@/components/NotificationCard.vue'
import NotificationPane from '@/components/NotificationPane.vue'
import { useSelect } from '@/composables/useSelect'
import { useMedia } from '@/composables/useMedia'
import { askConfirm } from '@/composables/useConfirm'
import { copyText } from '@/lib/clipboard'

// Inbox for landlords and the main admin: payments received, cash to confirm, tenants connecting,
// sign-in alerts, grouped by day. Tap → its details card (and marked read).
// Press and hold (or right-click) → selected; then taps select more, and the ⋮ menu deletes them.
const rental = useRentalStore()
const auth = useAuthStore()
const router = useRouter()
const route = useRoute()

const items = computed(() => [...rental.staff_notifications].sort((a, b) => b.createdAt.localeCompare(a.createdAt)))
const unread = computed(() => items.value.filter((n) => !n.read).length)
const pick = useSelect(() => items.value.map((n) => n.id))
const plural = (n) => `${n} notification${n === 1 ? '' : 's'}`

// ⋮ menu at the top right → Mark all as read, Delete all (or Delete selected while some are selected)
const marking = ref(false)
const markError = ref('')
async function markAll(close) {
  close()
  marking.value = true
  markError.value = ''
  try {
    await rental.markAllStaffRead()
  } catch (e) {
    markError.value = e?.message || 'Could not mark them as read. Check your connection and try again.'
  } finally {
    marking.value = false
  }
}

// go = the text of the button that opens the page it is about
const kinds = {
  payment: { label: 'Payment', icon: Wallet, cls: 'disc-emerald', tone: 'emerald', go: 'See the payment' },
  cash: { label: 'Payment to confirm', icon: Banknote, cls: 'disc-amber', tone: 'amber', go: 'Check the payment' },
  security: { label: 'Security', icon: ShieldCheck, cls: 'disc-slate', tone: 'slate', go: 'Open' },
  tenant: { label: 'Tenant', icon: UserPlus, cls: 'disc-brand', tone: 'brand', go: 'See the tenant' },
  move_out: { label: 'Request to leave', icon: DoorOpen, cls: 'disc-amber', tone: 'amber', go: 'See the request' },
  subscription: { label: 'Subscription', icon: Crown, cls: 'disc-amber', tone: 'amber', go: 'Open subscription' },
  report: { label: 'Records to download', icon: FileDown, cls: 'disc-brand', tone: 'brand', go: 'Open to download' }, // database/78
  error: { label: 'App error', icon: Bug, cls: 'disc-red', tone: 'red', go: 'Open' },
  utility: { label: 'Utility payment', icon: Zap, cls: 'disc-amber', tone: 'amber', go: 'Open' }, // database/79: the payment's own page
}
const kind = (n) => kinds[n?.type] ?? { label: 'Message', icon: Megaphone, cls: 'disc-sky', tone: 'sky', go: 'Open' }
const sender = (n) => (n?.title ?? '').replace(/^[\p{Extended_Pictographic}️\s]+/u, '') || 'Renta UG'
const shortTime = (iso) => {
  const d = new Date(iso)
  return new Date().toDateString() === d.toDateString()
    ? d.toLocaleTimeString('en-GB', { hour: 'numeric', minute: '2-digit', hour12: true })
    : timeAgo(iso)
}

// Wide screens: list on the left, the open message in a reading pane on the right (smaller: a card).
// From 1280px: below that the side menu leaves too little room for two columns.
const wide = useMedia('(min-width: 1280px)')
// All / Unread. The one being read stays listed under Unread until another is opened.
const show = ref('all')
const shown = computed(() => (show.value === 'unread' ? items.value.filter((n) => !n.read || n.id === viewing.value?.id) : items.value))
const copied = ref(false)
async function copy(n) {
  const when = new Date(n.createdAt).toLocaleString('en-GB', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric', hour: 'numeric', minute: '2-digit', hour12: true })
  if (!(await copyText(`${sender(n)}\n\n${n.body}\n\n${when}`))) return
  copied.value = true
  setTimeout(() => (copied.value = false), 2000)
}

const groups = computed(() => {
  const startOf = (d) => new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
  const today = startOf(new Date())
  const label = (iso) => {
    const d = new Date(iso)
    const days = Math.round((today - startOf(d)) / 86400000)
    if (days <= 0) return 'Today'
    if (days === 1) return 'Yesterday'
    if (days < 7) return 'This week'
    return d.toLocaleDateString('en-GB', { month: 'long', year: 'numeric' })
  }
  const out = []
  for (const n of shown.value) {
    const l = label(n.createdAt)
    if (out.at(-1)?.label !== l) out.push({ label: l, items: [] })
    out.at(-1).items.push(n)
  }
  return out
})

// Its page, unless that is this inbox
const goesTo = (n) => (n?.url && n.url.split('?')[0] !== route.path ? n.url : '')
function go(n) {
  const to = goesTo(n)
  if (to) router.push(to)
}

const viewing = ref(null)
function view(n) {
  viewing.value = n
  if (!n.read) rental.markStaffRead(n.id).catch(() => {})
}
function closeCard() {
  viewing.value = null
  if (route.query.open) router.replace({ query: {} })
}
// Opened from the pop-up at the top of the screen (?open=<id>)
watch(
  () => [route.query.open, items.value.length],
  ([id]) => {
    const n = id && items.value.find((x) => x.id === id)
    if (n && viewing.value?.id !== n.id) view(n)
  },
  { immediate: true },
)
async function remove(n) {
  const yes = await askConfirm({
    title: 'Delete this notification?',
    text: 'It is removed from your inbox for good. Payments and tenants are not affected.',
    note: n.body.length > 140 ? `${n.body.slice(0, 140)}…` : n.body,
    confirm: 'Delete', working: 'Deleting…', icon: Trash2,
    action: () => rental.deleteStaff(n.id),
  })
  if (yes && viewing.value?.id === n.id) closeCard()
}
async function removePicked(close) {
  close()
  const ids = pick.ids()
  const yes = await askConfirm({
    title: ids.length === 1 ? 'Delete this notification?' : `Delete ${ids.length} notifications?`,
    text: `${ids.length === 1 ? 'It is' : 'They are'} removed from your inbox for good. Payments and tenants are not affected.`,
    confirm: 'Delete', working: 'Deleting…', icon: Trash2,
    action: () => rental.deleteStaffMany(ids),
  })
  if (yes) pick.clear()
}
async function removeAll(close) {
  close()
  await askConfirm({
    title: 'Delete all notifications?',
    text: `All ${plural(items.value.length)} are removed from your inbox for good. Payments and tenants are not affected.`,
    confirm: 'Delete all', working: 'Deleting…', icon: Trash2,
    action: () => rental.deleteAllStaff(),
  })
}
</script>

<template>
  <div class="mx-auto max-w-3xl xl:max-w-none">
    <AdminHeader
      eyebrow="Messages"
      title="Inbox"
      :subtitle="pick.active.value ? `${pick.count.value} selected` : unread ? `${unread} new` : auth.isSuperadmin ? 'Payments and alerts across all landlords' : 'Payments, cash to confirm, tenant connections and security alerts'"
    >
      <template v-if="items.length" #corner>
        <DropMenu label="Inbox options" width="w-64" trigger-class="inbox-more">
          <template #trigger><EllipsisVertical class="size-5" /></template>
          <template #default="{ close }">
            <button type="button" class="menu-item" role="menuitem" :disabled="!unread || marking" @click="markAll(close)">
              <span class="menu-ico bg-brand-50 text-brand-700"><CheckCheck class="size-4" /></span>
              <span class="flex-1 text-left">
                Mark all as read
                <span class="menu-sub">{{ unread ? `${unread} unread` : 'Nothing unread' }}</span>
              </span>
            </button>
            <template v-if="pick.active.value">
              <button type="button" class="menu-item menu-item-danger" role="menuitem" @click="removePicked(close)">
                <span class="menu-ico"><Trash2 class="size-4" /></span>
                <span class="flex-1 text-left">
                  Delete selected
                  <span class="menu-sub">{{ plural(pick.count.value) }}</span>
                </span>
              </button>
              <button type="button" class="menu-item" role="menuitem" @click="close(); pick.clear()">
                <span class="menu-ico"><X class="size-4" /></span>
                <span class="flex-1 text-left">Clear selection</span>
              </button>
            </template>
            <button v-else type="button" class="menu-item menu-item-danger" role="menuitem" @click="removeAll(close)">
              <span class="menu-ico"><Trash2 class="size-4" /></span>
              <span class="flex-1 text-left">
                Delete all notifications
                <span class="menu-sub">{{ plural(items.length) }}</span>
              </span>
            </button>
          </template>
        </DropMenu>
      </template>
    </AdminHeader>
    <p v-if="markError" class="form-error mb-4" role="alert">{{ markError }}</p>

    <!-- Wide screens: the list on the left, the open message on the right -->
    <div v-if="items.length" class="xl:grid xl:grid-cols-[minmax(0,27rem)_minmax(0,1fr)] xl:items-start xl:gap-6">
    <div class="min-w-0">
      <!-- All / Unread (level with the top of the reading pane) -->
      <div class="hidden gap-2 xl:flex" role="tablist" aria-label="Show">
        <button
          v-for="f in [['all', 'All', items.length], ['unread', 'Unread', unread]]"
          :key="f[0]"
          type="button"
          role="tab"
          :aria-selected="show === f[0]"
          class="flex h-9 shrink-0 items-center gap-1.5 rounded-full px-4 text-sm font-medium transition"
          :class="show === f[0] ? 'bg-slate-900 text-white' : 'bg-white text-slate-600 ring-1 ring-slate-200 hover:bg-slate-50'"
          @click="show = f[0]"
        >{{ f[1] }} <span class="text-xs tabular-nums opacity-60">{{ f[2] }}</span></button>
      </div>
      <p v-if="!shown.length" class="sheet mt-5 px-6 py-10 text-center text-sm text-slate-500">Nothing unread. You're all caught up.</p>

      <section v-for="(g, i) in groups" :key="g.label">
        <h2 class="section-title mt-6" :class="i === 0 && 'xl:mt-5'">{{ g.label }}</h2>
        <ul class="sheet nt-list">
          <li v-for="n in g.items" :key="n.id">
            <button
              type="button"
              class="nt-row w-full text-left"
              :class="[!n.read && 'nt-unread', wide && viewing?.id === n.id && 'nt-current', pick.has(n.id) && 'nt-picked']"
              :aria-current="wide && viewing?.id === n.id ? 'true' : undefined"
              :aria-pressed="pick.active.value ? pick.has(n.id) : undefined"
              v-bind="pick.row(n.id)"
              @click="pick.tap(n.id) || view(n)"
            >
              <span v-if="pick.has(n.id)" class="nt-tick"><Check class="size-5" stroke-width="3" /></span>
              <span v-else class="icon-disc rounded-full" :class="kind(n).cls"><component :is="kind(n).icon" class="size-[1.15rem]" /></span>
              <span class="min-w-0 flex-1">
                <span class="flex items-baseline justify-between gap-3">
                  <span class="truncate text-[15px]" :class="n.read ? 'font-medium text-slate-700' : 'font-semibold text-slate-900'">{{ sender(n) }}</span>
                  <span class="nt-time shrink-0" :class="!n.read && 'nt-time-new'">{{ shortTime(n.createdAt) }}</span>
                </span>
                <span class="mt-0.5 flex items-start gap-3">
                  <span class="line-clamp-3 flex-1 text-sm leading-relaxed xl:line-clamp-2" :class="n.read ? 'text-slate-500' : 'text-slate-700'">{{ n.body }}</span>
                  <span v-if="!n.read" class="nt-dot mt-1.5" aria-label="Unread" />
                  <ChevronRight v-else-if="!wide" class="mt-0.5 size-4 shrink-0 text-slate-300" />
                </span>
              </span>
            </button>
          </li>
        </ul>
      </section>

      <p class="mt-4 text-center text-xs text-slate-400">
        {{
          pick.active.value
            ? `${wide ? 'Click' : 'Tap'} messages to select more, then use ⋮ at the top to delete them`
            : 'Press and hold a message (or right-click it) to select it'
        }}
      </p>
    </div>

    <!-- Reading pane -->
    <NotificationPane
      v-if="wide"
      class="flex xl:sticky xl:top-8 xl:max-h-[calc(100vh-4rem)]"
      :item="viewing"
      :look="kind(viewing)"
      :from="sender(viewing)"
      :empty="unread ? `${unread} new. Click a message on the left to read it here.` : 'Click a message on the left to read it here.'"
      @close="closeCard"
    >
      <template v-if="viewing" #actions>
        <button v-if="goesTo(viewing)" type="button" class="btn-primary h-11 px-5" @click="go(viewing)">{{ kind(viewing).go }} <ChevronRight class="size-4" /></button>
        <button type="button" class="btn-secondary h-11 px-4" @click="copy(viewing)">
          <Check v-if="copied" class="size-4 text-emerald-600" /><Copy v-else class="size-4" /> {{ copied ? 'Copied' : 'Copy' }}
        </button>
        <button type="button" class="btn-secondary h-11 border-red-200 px-4 text-red-600! hover:bg-red-50" @click="remove(viewing)"><Trash2 class="size-4" /> Delete</button>
      </template>
    </NotificationPane>
    </div>

    <!-- Smaller screens: the message opens in a card -->
    <NotificationCard
      :item="wide ? null : viewing"
      :look="kind(viewing)"
      :from="sender(viewing)"
      :open-label="goesTo(viewing) ? kind(viewing).go : ''"
      can-delete
      @close="closeCard"
      @open="go(viewing)"
      @delete="remove(viewing)"
    />

    <div v-if="!items.length" class="sheet"><EmptyState :icon="Inbox" title="No messages yet" text="Payments received, cash to confirm, tenant connections and security alerts appear here." /></div>
  </div>
</template>

<style scoped>
/* The ⋮ button: on phones it sits on the teal header card, on computers beside the title */
:deep(.inbox-more) {
  display: flex;
  width: 2.75rem;
  height: 2.75rem;
  align-items: center;
  justify-content: center;
  border-radius: 0.95rem;
  cursor: pointer;
  color: #fff;
  background: rgb(var(--glass) / 0.14);
  box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.25);
  transition: background-color 0.15s ease;
}
:deep(.inbox-more:hover),
:deep(.inbox-more[aria-expanded='true']) { background: rgb(var(--glass) / 0.26); }
@media (min-width: 1024px) {
  :deep(.inbox-more) { color: var(--color-slate-700); background: var(--color-white); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
  :deep(.inbox-more:hover),
  :deep(.inbox-more[aria-expanded='true']) { color: var(--color-brand-700); background: var(--color-brand-50); box-shadow: inset 0 0 0 1px var(--color-brand-200); }
}
</style>
