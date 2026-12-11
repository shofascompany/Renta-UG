<script setup>
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import {
  Bell, BellOff, Copy, Share2, Trash2, X, MessageCircle, MessageSquare, Mail, Check, Clock, ArrowLeft, AlertCircle,
  Wallet, ShieldCheck, Sparkles, Info, Wrench, Megaphone, CalendarClock, EllipsisVertical, CheckCheck, Zap,
} from '@lucide/vue'
import { useTenant } from '@/composables/useTenant'
import { useSelect } from '@/composables/useSelect'
import { useMedia } from '@/composables/useMedia'
import { askConfirm } from '@/composables/useConfirm'
import { timeAgo } from '@/utils/format'
import { holdPage } from '@/lib/pageScroll'
import AppLink from '@/components/AppLink.vue'
import DropMenu from '@/components/admin/DropMenu.vue'
import EmptyState from '@/components/EmptyState.vue'
import InstallNotice from '@/components/InstallNotice.vue'
import NotificationPane from '@/components/NotificationPane.vue'

// Tenant inbox, grouped by day. Tap → detail sheet with Copy / Share / Delete.
// Press and hold (or right-click) → selected; then taps select more, and the ⋮ menu deletes them.
const { rental, id: tenantId, notifications, unread } = useTenant()
const list = notifications
const pick = useSelect(() => list.value.map((n) => n.id))
const plural = (n) => `${n} notification${n === 1 ? '' : 's'}`

// ── ⋮ menu: Mark all as read, Delete all (or Delete selected while some are selected) ──
const marking = ref(false)
const menuError = ref('')
async function markAll(closeMenu) {
  closeMenu()
  marking.value = true
  menuError.value = ''
  try {
    await rental.markAllRead(tenantId.value)
  } catch (e) {
    menuError.value = e?.message || 'Could not mark them as read. Check your connection and try again.'
  } finally {
    marking.value = false
  }
}
async function removePicked(closeMenu) {
  closeMenu()
  const ids = pick.ids()
  const yes = await askConfirm({
    title: ids.length === 1 ? 'Delete this notification?' : `Delete ${ids.length} notifications?`,
    text: `${ids.length === 1 ? 'It' : 'They'} will be removed from your notifications.`,
    confirm: 'Delete', working: 'Deleting…', icon: Trash2,
    action: () => rental.hideNotifications(ids),
  })
  if (!yes) return
  pick.clear()
  showToast(ids.length === 1 ? 'Notification deleted' : `${ids.length} notifications deleted`)
}
async function removeAll(closeMenu) {
  closeMenu()
  const yes = await askConfirm({
    title: 'Delete all notifications?',
    text: `All ${plural(list.value.length)} will be removed from your notifications.`,
    confirm: 'Delete all', working: 'Deleting…', icon: Trash2,
    action: () => rental.hideAllNotifications(tenantId.value),
  })
  if (yes) showToast('All notifications deleted')
}

const sender = (n) => (n?.title ?? '').replace(/^[\p{Extended_Pictographic}️\s]+/u, '') || 'Renta UG'
const fullDate = (iso) =>
  new Date(iso).toLocaleString('en-GB', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric', hour: 'numeric', minute: '2-digit', hour12: true })
const shortTime = (iso) => {
  const d = new Date(iso)
  const today = new Date().toDateString() === d.toDateString()
  return today ? d.toLocaleTimeString('en-GB', { hour: 'numeric', minute: '2-digit', hour12: true }) : timeAgo(iso)
}

// One icon + colour per kind of notification (tone = the reading pane's colour on laptops)
const kinds = {
  payment: { label: 'Payment', icon: Wallet, cls: 'k-emerald', tone: 'emerald' },
  reminder: { label: 'Reminder', icon: CalendarClock, cls: 'k-amber', tone: 'amber' },
  rent_due: { label: 'Rent due', icon: AlertCircle, cls: 'k-red', tone: 'red' },
  status: { label: 'Rent status', icon: Info, cls: 'k-sky', tone: 'sky' },
  security: { label: 'Security', icon: ShieldCheck, cls: 'k-slate', tone: 'slate' },
  welcome: { label: 'Welcome', icon: Sparkles, cls: 'k-brand', tone: 'brand' },
  maintenance: { label: 'Maintenance', icon: Wrench, cls: 'k-amber', tone: 'amber' },
  general: { label: 'Notice', icon: Megaphone, cls: 'k-brand', tone: 'brand' },
  utility: { label: 'Utility', icon: Zap, cls: 'k-sky', tone: 'sky' },
}
// Utilities (water, electricity…): green once a payment counts, red when it was turned down
const UTILITY_PAID = { label: 'Utility payment', icon: Zap, cls: 'k-emerald', tone: 'emerald' }
const UTILITY_REFUSED = { label: 'Utility payment', icon: Zap, cls: 'k-red', tone: 'red' }
function kind(n) {
  if (n?.type === 'utility') {
    const title = String(n.title ?? '').toLowerCase()
    if (title.includes('not confirmed')) return UTILITY_REFUSED
    if (title.includes('confirmed') || title.includes('recorded')) return UTILITY_PAID
  }
  return kinds[n?.type] ?? kinds.general
}
// A utility notice opens the Utilities page: its Payments tab when it is about a payment
const utilityLink = (n) => (/payment/i.test(n?.title ?? '') ? { path: '/tenant/utilities', query: { tab: 'payments' } } : '/tenant/utilities')
const asText = (n) => `Renta UG · ${sender(n)}\n\n${n.body}\n\n${fullDate(n.createdAt)}`

// Laptops: list on the left, the open notification in a reading pane on the right (phones: a sheet)
const wide = useMedia('(min-width: 1024px)')
// All / Unread. The one being read stays listed under Unread until another is opened.
const show = ref('all')
const shown = computed(() => (show.value === 'unread' ? list.value.filter((n) => !n.read || n.id === viewing.value?.id) : list.value))

// Grouped by day: Today, Yesterday, This week, then by month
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

// ── Detail sheet ──
const viewing = ref(null)
const mode = ref('view') // view | share | delete
const busy = ref(false)
const error = ref('')

function open(n) {
  viewing.value = n
  mode.value = 'view'
  error.value = ''
  if (!n.read) rental.markNotificationRead(n.id).catch(() => {})
}
function close() {
  viewing.value = null
  if (route.query.open) router.replace({ query: {} })
}
// Opened from the pop-up at the top of the screen (?open=<id>)
const route = useRoute()
const router = useRouter()
watch(
  () => [route.query.open, list.value.length],
  ([id]) => {
    const n = id && list.value.find((x) => x.id === id)
    if (n && viewing.value?.id !== n.id) open(n)
  },
  { immediate: true },
)
const aboutRent = (n) => ['payment', 'status', 'rent_due', 'reminder'].includes(n?.type)

// ── Toast ──
const toast = ref('')
let toastTimer = null
function showToast(text) {
  toast.value = text
  clearTimeout(toastTimer)
  toastTimer = setTimeout(() => (toast.value = ''), 2200)
}

// ── Copy ──
function copyFallback(text) {
  // Works on plain http too (e.g. the app opened over Wi-Fi at 192.168…)
  const el = document.createElement('textarea')
  el.value = text
  el.setAttribute('readonly', '')
  el.style.cssText = 'position:fixed;top:0;left:0;width:1px;height:1px;opacity:0'
  document.body.appendChild(el)
  el.focus()
  el.select()
  el.setSelectionRange(0, text.length)
  let ok = false
  try {
    ok = document.execCommand('copy')
  } catch {
    ok = false
  }
  el.remove()
  return ok
}
async function copy() {
  const text = asText(viewing.value)
  let ok = false
  if (navigator.clipboard && window.isSecureContext) {
    try {
      await navigator.clipboard.writeText(text)
      ok = true
    } catch {
      ok = false
    }
  }
  if (!ok) ok = copyFallback(text)
  showToast(ok ? 'Copied to clipboard' : 'Copying is not supported on this device')
}

// ── Share ──
async function share() {
  const n = viewing.value
  if (navigator.share && window.isSecureContext) {
    try {
      await navigator.share({ title: 'Renta UG', text: asText(n) })
      return
    } catch (e) {
      if (e?.name === 'AbortError') return
    }
  }
  mode.value = 'share' // no system share menu: pick an app
}
const shareLinks = computed(() => {
  if (!viewing.value) return []
  const text = encodeURIComponent(asText(viewing.value))
  return [
    { label: 'WhatsApp', icon: MessageCircle, cls: 'text-emerald-600', wa: true, text: asText(viewing.value) }, // opens the WhatsApp app
    { label: 'SMS', icon: MessageSquare, cls: 'text-sky-600', href: `sms:?&body=${text}` },
    { label: 'Email', icon: Mail, cls: 'text-brand-700', href: `mailto:?subject=${encodeURIComponent('Renta UG notification')}&body=${text}` },
  ]
})

// ── Delete ──
async function remove() {
  busy.value = true
  error.value = ''
  try {
    await rental.hideNotification(viewing.value.id)
    close()
    showToast('Notification deleted')
  } catch (e) {
    error.value = e.message
  } finally {
    busy.value = false
  }
}

// Laptops: Delete under the reading pane asks in the app's own "Are you sure?" card
async function removeFromPane() {
  const n = viewing.value
  const yes = await askConfirm({
    title: 'Delete this notification?',
    text: 'It will be removed from your notifications.',
    note: n.body.length > 140 ? `${n.body.slice(0, 140)}…` : n.body,
    confirm: 'Delete', working: 'Deleting…', icon: Trash2,
    action: () => rental.hideNotification(n.id),
  })
  if (!yes) return
  if (viewing.value?.id === n.id) close()
  showToast('Notification deleted')
}

function onKey(e) {
  if (e.key === 'Escape') close()
}
// Phones: the sheet covers the page, so the page behind it must not scroll
const sheetOpen = computed(() => Boolean(viewing.value) && !wide.value)
let giveBack = null
watch(
  sheetOpen,
  (v) => {
    if (v) giveBack ??= holdPage()
    else (giveBack?.(), (giveBack = null))
  },
  { immediate: true },
)
watch(viewing, (v) => window[v ? 'addEventListener' : 'removeEventListener']('keydown', onKey), { immediate: true })
onBeforeUnmount(() => {
  giveBack?.()
  window.removeEventListener('keydown', onKey)
  clearTimeout(toastTimer)
})
</script>

<template>
  <!-- Phones: one column, a notification opens in a sheet. Laptops: the header across the top, then the list
       on the left and the open notification in a reading pane on the right. -->
  <div class="mx-auto max-w-2xl lg:max-w-none">
    <!-- Header -->
    <header class="hero relative overflow-hidden rounded-3xl px-6 py-7 text-white sm:px-8 lg:py-6">
      <div class="glow" aria-hidden="true" />
      <div class="relative flex items-center gap-4" :class="list.length && 'pr-12 lg:pr-0'">
        <span class="flex size-12 shrink-0 items-center justify-center rounded-2xl bg-white/15 ring-1 ring-white/25">
          <Bell class="size-6" />
        </span>
        <div class="min-w-0 flex-1">
          <h1 class="text-2xl leading-tight font-bold tracking-tight sm:text-3xl">Notifications</h1>
          <p class="mt-0.5 text-sm text-white/80">
            <template v-if="pick.active.value">{{ pick.count.value }} selected</template>
            <template v-else>
              <span class="lg:hidden">{{ unread.length ? `${unread.length} new` : "You're all caught up" }}</span>
              <!-- Laptops: the counts are on the right, so say what is here -->
              <span class="hidden lg:inline">{{ list.length ? 'Rent reminders, receipts and messages from your landlord' : "You're all caught up" }}</span>
            </template>
          </p>
        </div>
        <!-- Laptops: the counts, beside the ⋮ -->
        <div v-if="list.length" class="hidden items-center gap-2 lg:flex">
          <span class="hero-stat"><b>{{ unread.length }}</b> new</span>
          <span class="hero-stat"><b>{{ list.length }}</b> in total</span>
        </div>

      <!-- ⋮ at the top right (phones: over the corner of the header; laptops: after the counts) -->
      <div v-if="list.length" class="absolute top-1/2 right-0 z-10 -translate-y-1/2 lg:static lg:translate-y-0">
        <DropMenu label="Notification options" width="w-64" trigger-class="nt-more">
          <template #trigger><EllipsisVertical class="size-5" /></template>
          <template #default="{ close: closeMenu }">
            <button type="button" class="menu-item" role="menuitem" :disabled="!unread.length || marking" @click="markAll(closeMenu)">
              <span class="menu-ico bg-brand-50 text-brand-700"><CheckCheck class="size-4" /></span>
              <span class="flex-1 text-left">
                Mark all as read
                <span class="menu-sub">{{ unread.length ? `${unread.length} unread` : 'Nothing unread' }}</span>
              </span>
            </button>
            <template v-if="pick.active.value">
              <button type="button" class="menu-item menu-item-danger" role="menuitem" @click="removePicked(closeMenu)">
                <span class="menu-ico"><Trash2 class="size-4" /></span>
                <span class="flex-1 text-left">
                  Delete selected
                  <span class="menu-sub">{{ plural(pick.count.value) }}</span>
                </span>
              </button>
              <button type="button" class="menu-item" role="menuitem" @click="closeMenu(); pick.clear()">
                <span class="menu-ico"><X class="size-4" /></span>
                <span class="flex-1 text-left">Clear selection</span>
              </button>
            </template>
            <button v-else type="button" class="menu-item menu-item-danger" role="menuitem" @click="removeAll(closeMenu)">
              <span class="menu-ico"><Trash2 class="size-4" /></span>
              <span class="flex-1 text-left">
                Delete all notifications
                <span class="menu-sub">{{ plural(list.length) }}</span>
              </span>
            </button>
          </template>
        </DropMenu>
      </div>
      </div>
    </header>

    <div class="lg:mt-6 lg:grid lg:grid-cols-[minmax(0,24rem)_minmax(0,1fr)] lg:items-start lg:gap-6 xl:grid-cols-[minmax(0,27rem)_minmax(0,1fr)]">
    <div class="min-w-0">
    <!-- Laptops: All / Unread (level with the top of the reading pane) -->
    <div v-if="list.length" class="hidden gap-2 lg:flex" role="tablist" aria-label="Show">
      <button
        v-for="f in [['all', 'All', list.length], ['unread', 'Unread', unread.length]]"
        :key="f[0]"
        type="button"
        role="tab"
        :aria-selected="show === f[0]"
        class="flex h-9 shrink-0 items-center gap-1.5 rounded-full px-4 text-sm font-medium transition"
        :class="show === f[0] ? 'bg-slate-900 text-white' : 'bg-white text-slate-600 ring-1 ring-slate-200 hover:bg-slate-50'"
        @click="show = f[0]"
      >{{ f[1] }} <span class="text-xs tabular-nums opacity-60">{{ f[2] }}</span></button>
    </div>

    <!-- Android / Windows, app not installed yet: pinned at the top until it is -->
    <div class="empty:hidden lg:mt-4"><InstallNotice /></div>
    <p v-if="menuError" class="form-error mt-4" role="alert">{{ menuError }}</p>

    <!-- List -->
    <div v-if="list.length" class="mt-2 lg:mt-0">
      <p v-if="!shown.length" class="sheet mt-4 px-6 py-10 text-center text-sm text-slate-500">Nothing unread. You're all caught up.</p>
      <section v-for="g in groups" :key="g.label">
        <h2 class="section-title mt-6 lg:mt-5">{{ g.label }}</h2>
        <ul class="sheet nt-list">
          <li v-for="n in g.items" :key="n.id">
            <button
              type="button"
              class="nt-row w-full text-left"
              :class="[!n.read && 'nt-unread', wide && viewing?.id === n.id && 'nt-current', pick.has(n.id) && 'nt-picked']"
              :aria-current="wide && viewing?.id === n.id ? 'true' : undefined"
              :aria-pressed="pick.active.value ? pick.has(n.id) : undefined"
              v-bind="pick.row(n.id)"
              @click="pick.tap(n.id) || open(n)"
            >
              <span v-if="pick.has(n.id)" class="nt-tick"><Check class="size-5" stroke-width="3" /></span>
              <span v-else class="kind-icon" :class="kind(n).cls">
                <component :is="kind(n).icon" class="size-[1.15rem]" />
              </span>
              <span class="row-body min-w-0 flex-1">
                <span class="flex items-baseline justify-between gap-3">
                  <span class="truncate text-[15px]" :class="n.read ? 'font-medium text-slate-700' : 'font-semibold text-slate-900'">{{ sender(n) }}</span>
                  <span class="nt-time shrink-0" :class="!n.read && 'nt-time-new'">{{ shortTime(n.createdAt) }}</span>
                </span>
                <span class="mt-0.5 flex items-start gap-3">
                  <span class="line-clamp-2 flex-1 text-sm leading-relaxed" :class="n.read ? 'text-slate-500' : 'text-slate-700'">{{ n.body }}</span>
                  <span v-if="!n.read" class="nt-dot mt-1.5" aria-label="Unread" />
                </span>
              </span>
            </button>
          </li>
        </ul>
      </section>
      <p class="mt-4 text-center text-xs text-slate-400">
        {{
          pick.active.value
            ? `${wide ? 'Click' : 'Tap'} notifications to select more, then use ⋮ at the top to delete them`
            : wide ? 'Right-click a notification (or press and hold it) to select it' : 'Press and hold a notification to select it'
        }}
      </p>
    </div>

    <!-- Empty -->
    <div v-else class="sheet mt-6 lg:mt-0">
      <EmptyState :icon="BellOff" title="No notifications yet" text="Rent reminders, receipts and messages from your landlord will appear here." />
    </div>
    </div>

    <!-- Laptops: reading pane -->
    <NotificationPane
      v-if="wide && list.length"
      class="flex lg:sticky lg:top-24 lg:max-h-[calc(100vh-8rem)]"
      :item="viewing"
      :look="kind(viewing)"
      :from="sender(viewing)"
      :empty="unread.length ? `You have ${unread.length} new. Click one on the left to read it here.` : 'Click one on the left to read it here.'"
      @close="close"
    >
      <template v-if="viewing" #actions>
        <RouterLink v-if="aboutRent(viewing)" to="/tenant/payments" class="btn-primary h-11 px-5">See my payments</RouterLink>
        <RouterLink v-else-if="viewing.type === 'utility'" :to="utilityLink(viewing)" class="btn-primary h-11 px-5">Open utilities</RouterLink>
        <button type="button" class="btn-secondary h-11 px-4" @click="copy"><Copy class="size-4" /> Copy</button>
        <button type="button" class="btn-secondary h-11 px-4" @click="share"><Share2 class="size-4" /> Share</button>
        <button type="button" class="btn-secondary h-11 border-red-200 px-4 text-red-600! hover:bg-red-50" @click="removeFromPane"><Trash2 class="size-4" /> Delete</button>
        <!-- No share menu on this computer: pick an app -->
        <div v-if="mode === 'share'" class="flex w-full flex-wrap items-center gap-2 pt-1">
          <span class="text-sm text-slate-500">Share with</span>
          <component
            :is="s.wa ? AppLink : 'a'"
            v-for="s in shareLinks"
            :key="s.label"
            :href="s.wa ? undefined : s.href"
            :text="s.wa ? s.text : undefined"
            class="flex h-9 items-center gap-1.5 rounded-full px-3.5 text-sm font-medium text-slate-700 ring-1 ring-slate-200 transition hover:bg-slate-50"
            @click="mode = 'view'"
          ><component :is="s.icon" class="size-4" :class="s.cls" /> {{ s.label }}</component>
          <button type="button" class="rounded-full p-1.5 text-slate-400 hover:bg-slate-100 hover:text-slate-600" aria-label="Close" @click="mode = 'view'"><X class="size-4" /></button>
        </div>
      </template>
    </NotificationPane>
    </div>
  </div>

  <Teleport to="body">
    <Transition enter-active-class="transition-opacity duration-200" leave-active-class="transition-opacity duration-150" enter-from-class="opacity-0" leave-to-class="opacity-0">
      <div v-if="sheetOpen" class="fixed inset-0 z-50 bg-slate-900/50" @click="close" />
    </Transition>

    <!-- Detail sheet (phones) -->
    <Transition name="sheet">
      <div
        v-if="sheetOpen"
        class="fixed inset-x-0 bottom-0 z-50 mx-auto w-full max-w-lg sm:inset-y-0 sm:flex sm:items-center sm:p-4"
        role="dialog"
        aria-modal="true"
        aria-label="Notification"
        @click.self="close"
      >
        <div class="w-full overflow-hidden rounded-t-3xl bg-white shadow-2xl sm:rounded-3xl">
          <div class="mx-auto mt-3 h-1 w-10 rounded-full bg-slate-200 sm:hidden" />

          <!-- Header -->
          <div class="flex items-start gap-3.5 px-6 pt-5">
            <span class="kind-icon kind-icon-lg" :class="kind(viewing).cls">
              <component :is="kind(viewing).icon" class="size-5" />
            </span>
            <div class="min-w-0 flex-1">
              <p class="text-xs font-semibold tracking-[0.12em] text-slate-400 uppercase">{{ kind(viewing).label }}</p>
              <p class="mt-0.5 text-lg leading-snug font-semibold text-slate-900">{{ sender(viewing) }}</p>
              <p class="mt-1 flex items-center gap-1.5 text-xs text-slate-500"><Clock class="size-3.5" /> {{ fullDate(viewing.createdAt) }}</p>
            </div>
            <button class="-mt-1 -mr-2 rounded-full p-2 text-slate-400 transition hover:bg-slate-100 hover:text-slate-700" aria-label="Close" @click="close">
              <X class="size-5" />
            </button>
          </div>

          <!-- Message -->
          <div class="mx-6 mt-5 max-h-[45vh] overflow-y-auto border-t border-slate-100 pt-5 pb-6">
            <p class="text-[15px] leading-relaxed whitespace-pre-line text-slate-700 select-text">{{ viewing.body }}</p>
          </div>

          <div v-if="mode === 'view' && aboutRent(viewing)" class="px-6 pb-4"><RouterLink to="/tenant/payments" class="btn-primary h-11 w-full">See my payments</RouterLink></div>
          <div v-else-if="mode === 'view' && viewing.type === 'utility'" class="px-6 pb-4"><RouterLink :to="utilityLink(viewing)" class="btn-primary h-11 w-full">Open utilities</RouterLink></div>

          <!-- Actions -->
          <div class="border-t border-slate-100 px-4 pt-3 pb-[max(1rem,env(safe-area-inset-bottom))]">
            <div v-if="mode === 'view'" class="grid grid-cols-3">
              <button class="action" @click="copy"><span class="action-icon"><Copy class="size-[1.1rem]" /></span> Copy</button>
              <button class="action" @click="share"><span class="action-icon"><Share2 class="size-[1.1rem]" /></span> Share</button>
              <button class="action action-danger" @click="mode = 'delete'"><span class="action-icon"><Trash2 class="size-[1.1rem]" /></span> Delete</button>
            </div>

            <div v-else-if="mode === 'share'" class="px-2 pb-1">
              <div class="mb-3 flex items-center gap-2">
                <button class="rounded-full p-1.5 text-slate-500 hover:bg-slate-100" aria-label="Back" @click="mode = 'view'"><ArrowLeft class="size-4" /></button>
                <p class="text-sm font-semibold text-slate-700">Share with</p>
              </div>
              <div class="grid grid-cols-3">
                <component :is="s.wa ? AppLink : 'a'" v-for="s in shareLinks" :key="s.label" :href="s.wa ? undefined : s.href" :text="s.wa ? s.text : undefined" class="action" @click="mode = 'view'">
                  <span class="action-icon"><component :is="s.icon" class="size-[1.1rem]" :class="s.cls" /></span> {{ s.label }}
                </component>
              </div>
            </div>

            <div v-else class="px-2 pb-1">
              <p class="font-semibold text-slate-900">Delete this notification?</p>
              <p class="mt-0.5 text-sm text-slate-500">It will be removed from your notifications.</p>
              <p v-if="error" class="form-error mt-3" role="alert">{{ error }}</p>
              <div class="mt-4 grid grid-cols-2 gap-2.5">
                <button class="confirm-btn" :disabled="busy" @click="mode = 'view'; error = ''">Cancel</button>
                <button :data-busy="Boolean(busy)" class="confirm-btn confirm-btn-danger" :disabled="busy" @click="remove">
                  <Trash2 class="size-4" /> {{ busy ? 'Deleting…' : 'Delete' }}
                </button>
              </div>
            </div>
          </div>
        </div>
      </div>
    </Transition>

    <!-- Toast -->
    <Transition name="toast">
      <div
        v-if="toast"
        class="nt-snack"
        role="status"
      >
        <span class="menu-check"><Check class="size-3" stroke-width="3" /></span> {{ toast }}
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped>
/* Header: fixed colours, the same in light and dark mode */
.hero {
  --color-white: #fff;
  background: linear-gradient(120deg, #0284c7 0%, #0f766e 55%, #0a3b38 100%);
  box-shadow: 0 18px 40px -24px rgb(2 84 120 / 0.6);
}
.glow {
  position: absolute;
  top: -70%;
  right: -10%;
  width: 18rem;
  height: 18rem;
  border-radius: 9999px;
  background: radial-gradient(circle, rgb(var(--glass) / 0.2), transparent 65%);
  animation: drift 16s ease-in-out infinite alternate;
}
@keyframes drift {
  to { transform: translate(-2rem, 1.5rem) scale(1.1); }
}
@media (prefers-reduced-motion: reduce) {
  .glow { animation: none; }
}
/* Laptops: "3 new", "9 in total" on the header */
.hero-stat {
  display: inline-flex;
  align-items: baseline;
  gap: 0.3rem;
  border-radius: 9999px;
  padding: 0.45rem 0.9rem;
  font-size: 0.8125rem;
  color: rgb(255 255 255 / 0.85);
  background: rgb(var(--glass) / 0.12);
  box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.2);
}
.hero-stat b { font-size: 0.95rem; font-weight: 700; color: #fff; font-variant-numeric: tabular-nums; }
/* The ⋮ button on the header (literal white: the header looks the same in light and dark mode) */
:deep(.nt-more) {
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
:deep(.nt-more:hover),
:deep(.nt-more[aria-expanded='true']) { background: rgb(var(--glass) / 0.26); }

/* Kind icons: soft gradient discs */
.kind-icon {
  display: flex;
  width: 2.5rem;
  height: 2.5rem;
  flex-shrink: 0;
  align-items: center;
  justify-content: center;
  border-radius: 9999px;
}
.kind-icon-lg {
  width: 2.875rem;
  height: 2.875rem;
}
/* Theme colours, so they also work in dark mode */
.k-emerald { color: var(--color-emerald-700); background: var(--color-emerald-50); box-shadow: inset 0 0 0 1px var(--color-emerald-200); }
.k-amber { color: var(--color-amber-700); background: var(--color-amber-50); box-shadow: inset 0 0 0 1px var(--color-amber-200); }
.k-red { color: var(--color-red-700); background: var(--color-red-50); box-shadow: inset 0 0 0 1px var(--color-red-200); }
.k-sky { color: var(--color-sky-700); background: var(--color-sky-50); box-shadow: inset 0 0 0 1px var(--color-sky-200, #bae6fd); }
.k-slate { color: var(--color-slate-700); background: var(--color-slate-100); box-shadow: inset 0 0 0 1px var(--color-slate-200); }
.k-brand { color: var(--color-brand-700); background: var(--color-brand-50); box-shadow: inset 0 0 0 1px var(--color-brand-100); }

/* Sheet actions: icon above label, no boxes */
.action {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 0.375rem;
  border-radius: 1rem;
  padding: 0.5rem 0;
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--color-slate-700);
  transition: background-color 0.15s ease;
}
.action:hover { background: var(--color-slate-50); }
.action:active .action-icon { transform: scale(0.94); }
.action-icon {
  display: flex;
  width: 2.75rem;
  height: 2.75rem;
  align-items: center;
  justify-content: center;
  border-radius: 9999px;
  background: var(--color-slate-100);
  transition: transform 0.15s ease;
}
.action-danger { color: var(--color-red-600); }
.action-danger .action-icon { background: var(--color-red-50); color: var(--color-red-600); }

.confirm-btn {
  display: inline-flex;
  height: 3rem;
  align-items: center;
  justify-content: center;
  gap: 0.5rem;
  border-radius: 0.875rem;
  background: var(--color-slate-100);
  font-size: 0.875rem;
  font-weight: 600;
  color: var(--color-slate-700);
  transition: transform 0.15s ease;
}
.confirm-btn:active { transform: scale(0.98); }
.confirm-btn:disabled { opacity: 0.6; }
.confirm-btn-danger {
  color: #fff;
  background: linear-gradient(135deg, #ef4444, #b91c1c);
}

.sheet-enter-active, .sheet-leave-active { transition: transform 0.28s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.2s ease; }
.sheet-enter-from, .sheet-leave-to { transform: translateY(100%); }
@media (min-width: 640px) {
  .sheet-enter-from, .sheet-leave-to { transform: scale(0.96); opacity: 0; }
}
.toast-enter-active, .toast-leave-active { transition: transform 0.25s ease, opacity 0.2s ease; }
.toast-enter-from, .toast-leave-to { transform: translateY(8px); opacity: 0; }
@media (prefers-reduced-motion: reduce) {
  .sheet-enter-active, .sheet-leave-active, .toast-enter-active, .toast-leave-active { transition: none; }
}
</style>
