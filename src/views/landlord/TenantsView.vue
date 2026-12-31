<script setup>
import { computed, onBeforeUnmount, ref } from 'vue'
import {
  Search, UserCog, ChevronRight, KeyRound, Smartphone, ArrowUpDown, UserRoundPlus, ListFilter, EllipsisVertical,
  FileDown, FolderArchive, Check, X, Users, Wallet, AlertCircle, CalendarClock,
} from '@lucide/vue'
import DropMenu from '@/components/admin/DropMenu.vue'
import { useRentalStore } from '@/stores/rental'
import { useFilter } from '@/composables/useFilter'
import { compare, searcher } from '@/lib/search'
import { timeLeft } from '@/composables/useRentAnalytics'
import { downloadPDF, landlordOf } from '@/lib/pdfReport'
import { useAuthStore } from '@/stores/auth'
import { formatUGX, formatDate } from '@/utils/format'
import { rentDaysLeft } from '@/lib/now'
import { prettyPhone } from '@/lib/phone'
import { isPlaceholderEmail } from '@/lib/placeholderEmail'
import AdminHeader from '@/components/admin/AdminHeader.vue'
import TenantFormModal from '@/components/TenantFormModal.vue'
import ConnectCodeModal from '@/components/ConnectCodeModal.vue'
import EmptyState from '@/components/EmptyState.vue'

// Every current tenant as a sortable table: with the app, not connected yet or without a smartphone, with or without a
// name or an email (no name: their phone number or email stands in). Former tenants live on the Records page.
const rental = useRentalStore()
const query = useFilter('q', '')
const filter = useFilter('show', 'all', ['all', 'paid', 'owing', 'overdue', 'ending', 'app', 'managed'])
const sort = useFilter('sort', { key: 'balance', dir: -1 })

const realEmail = (e) => (e && !isPlaceholderEmail(e) ? e : '')
const all = computed(() =>
  rental.currentTenants.map((t) => {
    const dues = rental.duesForTenant(t.id)
    const pay = rental.payStateFor(t.id) // Paid / Part paid / Not paid (same rule on every page)
    const name = String(t.name ?? '').trim()
    const phone = t.phone ? prettyPhone(t.phone) || t.phone : ''
    const email = realEmail(t.email)
    return {
      ...t,
      // What the list shows: their name, else their phone number or email, so nobody is a blank row
      label: name || phone || email || 'No name yet',
      named: Boolean(name),
      contact: (name ? phone || email : phone && email) || (name ? '—' : ''),
      email,
      house: rental.placeName(t.propertyId),
      rent: rental.propertyById(t.propertyId)?.rent ?? 0,
      // What they need to pay now (every month in debt × the rent; a tenant who never paid owes the first month)
      balance: pay?.owed ?? dues.reduce((s, p) => s + p.balance, 0),
      pay,
      status: pay?.key ?? 'unpaid',
      overdue: Boolean(pay?.late),
      leaseDays: rentDaysLeft(t),
      account: t.usesApp ? 'app' : t.managedByLandlord ? 'managed' : 'none',
    }
  }),
)

const TESTS = {
  all: () => true,
  paid: (t) => t.status === 'paid',
  owing: (t) => t.status !== 'paid',
  overdue: (t) => t.overdue,
  app: (t) => t.account === 'app',
  managed: (t) => t.account === 'managed',
  ending: (t) => t.leaseDays !== null && t.leaseDays > 0 && t.leaseDays <= 30,
}
const found = computed(() => {
  const hit = searcher(query.value)
  return all.value.filter((t) => hit(t.name, t.label, t.email, t.phone, t.house))
})
// Sorted by what the column means: not paid → part paid → paid, not connected → managed → app
const RANK = { status: { unpaid: 0, part: 1, paid: 2 }, account: { none: 0, managed: 1, app: 2 } }
const rows = computed(() => {
  const { key, dir } = sort.value
  const of = (t) => (key === 'name' ? t.label : RANK[key]?.[t[key]] ?? t[key])
  return found.value.filter(TESTS[filter.value]).sort((a, b) => compare(of(a), of(b), dir) || compare(a.label, b.label))
})
function sortBy(key) {
  sort.value = sort.value.key === key ? { key, dir: -sort.value.dir } : { key, dir: key === 'balance' ? -1 : 1 }
}

// Beside each filter: how many it will show with the search as it is
const counts = computed(() => Object.fromEntries(Object.entries(TESTS).map(([k, test]) => [k, found.value.filter(test).length])))
// "Add tenant" words show for 5 s when the page opens, then fold into the icon
const showAddLabel = ref(true)
const addTimer = setTimeout(() => (showAddLabel.value = false), 5000)
onBeforeUnmount(() => clearTimeout(addTimer))

const FILTERS = [
  ['all', 'All tenants', Users],
  ['paid', 'Paid', Check],
  ['owing', 'Owing rent', Wallet],
  ['overdue', 'Overdue', AlertCircle],
  ['ending', 'Ending soon', CalendarClock],
  ['app', 'On the app', Smartphone],
  ['managed', 'No smartphone', UserCog],
]
const filterLabel = computed(() => FILTERS.find((f) => f[0] === filter.value)?.[1] ?? 'Filter')

const owedTotal = computed(() => all.value.reduce((s, t) => s + t.balance, 0))

const statusStyle = { paid: 'bg-emerald-50 text-emerald-700', part: 'bg-amber-50 text-amber-800', unpaid: 'bg-red-50 text-red-700' }
const statusText = { paid: 'Paid', part: 'Part paid', unpaid: 'Not paid' }
// Their initials; no name yet: a question mark
const initials = (t) => (t.named ? t.label.split(/\s+/).filter(Boolean).map((p) => p[0]).slice(0, 2).join('').toUpperCase() : '?')

// The list as shown (filter, search and order), as a PDF
const auth = useAuthStore()
const pdfBusy = ref(false)
const pdfError = ref('')
async function exportPDF() {
  if (pdfBusy.value) return
  pdfBusy.value = true
  pdfError.value = ''
  const list = rows.value
  const sum = (f) => list.reduce((s, t) => s + (Number(f(t)) || 0), 0).toLocaleString('en-US')
  try {
    await downloadPDF(`renta-tenants-${new Date().toLocaleDateString('en-CA')}.pdf`, {
      title: 'Tenants',
      subtitle: `${filterLabel.value}${query.value.trim() ? ` · search "${query.value.trim()}"` : ''} · ${list.length} tenant${list.length === 1 ? '' : 's'}`,
      landlord: landlordOf(auth),
      columns: [
        { label: 'Name', value: (t) => (t.named ? t.label : 'No name yet') },
        { label: 'Phone', value: (t) => t.phone ?? '' },
        { label: 'Email', value: (t) => t.email ?? '' },
        { label: 'House', value: (t) => t.house },
        { label: 'Monthly rent (UGX)', value: (t) => t.rent },
        { label: 'Balance (UGX)', value: (t) => t.balance },
        { label: 'Paid?', value: (t) => statusText[t.status] },
        { label: 'Payment details', value: (t) => t.pay?.detail ?? '' },
        { label: 'Moved in', value: (t) => (t.leaseStart ? formatDate(t.leaseStart) : '') },
        { label: 'Rental time ends', value: (t) => (t.leaseEnd ? formatDate(t.leaseEnd) : '') },
        { label: 'Account', value: (t) => ({ app: 'Uses the app', managed: 'No smartphone', none: 'Not connected yet' })[t.account] },
      ],
      rows: list,
      totals: ['Total', '', '', '', sum((t) => t.rent), sum((t) => t.balance), '', '', '', '', ''],
    })
  } catch (e) {
    pdfError.value = `Could not make the PDF: ${e.message}`
  } finally {
    pdfBusy.value = false
  }
}

const adding = ref(false)
const codeFor = ref(null)
// A tenant with a smartphone who already has a Renta account of their own joins it with a connection code
// (TenantFormModal: "Connect them to the app?" → Now → Get a connection code)
function onSaved(t, how) {
  if (how === 'code') codeFor.value = t.id
}
</script>

<template>
  <div class="mx-auto max-w-6xl">
    <AdminHeader
      eyebrow="People"
      title="Tenants"
      :subtitle="`${all.length} current tenant${all.length === 1 ? '' : 's'}${owedTotal ? ` · ${formatUGX(owedTotal)} owed` : ''}`"
    >
      <template #corner>
        <button type="button" class="add-btn" :class="showAddLabel && 'add-open'" aria-label="Add tenant" data-tour="add-tenant" @click="adding = true">
          <UserRoundPlus class="size-[1.35rem]" stroke-width="2.25" />
          <span class="add-label">Add tenant</span>
        </button>
      </template>
    </AdminHeader>

    <!-- Toolbar: search · filter menu · more menu -->
    <div class="flex items-center gap-2" data-tour="tenant-tools">
      <div class="relative min-w-0 flex-1">
        <Search class="pointer-events-none absolute top-1/2 left-3.5 size-4 -translate-y-1/2 text-slate-400" />
        <input v-model="query" class="input h-11 rounded-xl bg-white pl-10" placeholder="Search name, phone or house" />
      </div>

      <!-- Filter -->
      <DropMenu
        label="Filter tenants"
        title="Show"
        width="w-64"
        trigger-class="tool-btn"
        :class="filter !== 'all' && 'is-on'"
      >
        <template #trigger>
          <ListFilter class="size-[1.15rem]" />
          <span class="hidden sm:inline">{{ filterLabel }}</span>
          <span v-if="filter !== 'all'" class="tool-dot" />
        </template>
        <template #default="{ close }">
          <button
            v-for="f in FILTERS"
            :key="f[0]"
            type="button"
            role="menuitemradio"
            :aria-checked="filter === f[0]"
            class="menu-item"
            :class="filter === f[0] && 'menu-item-on'"
            @click="filter = f[0]; close()"
          >
            <span class="menu-ico"><component :is="f[2]" class="size-4" /></span>
            <span class="flex-1 text-left">{{ f[1] }}</span>
            <span class="menu-count">{{ counts[f[0]] }}</span>
            <span v-if="filter === f[0]" class="menu-check"><Check class="size-3" stroke-width="3" /></span>
          </button>
        </template>
      </DropMenu>

      <!-- More: download + records -->
      <DropMenu label="More options" width="w-60" trigger-class="tool-btn tool-icon">
        <template #trigger><EllipsisVertical class="size-[1.15rem]" /></template>
        <template #default="{ close }">
          <button type="button" class="menu-item" :disabled="!rows.length || pdfBusy" @click="exportPDF(); close()">
            <span class="menu-ico bg-emerald-50 text-emerald-700"><FileDown class="size-4" /></span>
            <span class="flex-1 text-left">
              Download list
              <span class="menu-sub">PDF file</span>
            </span>
          </button>
          <RouterLink to="/landlord/records" class="menu-item" @click="close()">
            <span class="menu-ico bg-violet-50 text-violet-700"><FolderArchive class="size-4" /></span>
            <span class="flex-1 text-left">
              Records
              <span class="menu-sub">Former tenants</span>
            </span>
          </RouterLink>
        </template>
      </DropMenu>
    </div>

    <p v-if="pdfError" class="form-error mt-3" role="alert">{{ pdfError }}</p>

    <!-- Active filter chip -->
    <div v-if="filter !== 'all'" class="mt-3 flex">
      <button type="button" class="inline-flex items-center gap-1.5 rounded-full bg-brand-50 py-1.5 pr-2.5 pl-3 text-xs font-semibold text-brand-700" @click="filter = 'all'">
        {{ filterLabel }} · {{ rows.length }} <X class="size-3.5" />
      </button>
    </div>
    <!-- Table (computers) -->
    <div class="mt-4 hidden overflow-hidden rounded-2xl border border-slate-200 bg-white md:block">
      <table v-if="rows.length" class="min-w-full text-sm">
        <thead class="border-b border-slate-200 bg-slate-50/80 text-left text-xs font-semibold tracking-wide text-slate-500 uppercase">
          <tr>
            <th v-for="c in [['name', 'Tenant'], ['house', 'House'], ['leaseDays', 'Time left'], ['balance', 'To pay'], ['status', 'Paid?'], ['account', 'Account']]" :key="c[0]" class="px-4 py-3">
              <button class="inline-flex items-center gap-1 uppercase hover:text-slate-800" :class="sort.key === c[0] && 'text-slate-900'" @click="sortBy(c[0])">
                {{ c[1] }} <ArrowUpDown class="size-3" :class="sort.key === c[0] ? 'opacity-100' : 'opacity-30'" />
              </button>
            </th>
            <th class="w-10" />
          </tr>
        </thead>
        <tbody class="divide-y divide-slate-100">
          <tr v-for="t in rows" :key="t.id" class="group cursor-pointer transition-colors hover:bg-slate-50" @click="$router.push(`/landlord/tenants/${t.id}`)">
            <td class="px-4 py-3">
              <div class="flex items-center gap-3">
                <span class="icon-disc disc-brand size-9 rounded-full text-xs font-bold">{{ initials(t) }}</span>
                <div class="min-w-0">
                  <p class="truncate font-medium" :class="t.named ? 'text-slate-900' : 'text-slate-700'">{{ t.label }}</p>
                  <p class="truncate text-xs text-slate-500">{{ t.named ? t.contact : t.contact || 'No name yet' }}</p>
                </div>
              </div>
            </td>
            <td class="px-4 py-3 text-slate-700">{{ t.house }}</td>
            <td class="px-4 py-3 whitespace-nowrap text-slate-700">
              {{ formatDate(t.leaseEnd) }}
              <p class="text-xs" :class="t.leaseDays !== null && t.leaseDays <= 30 ? 'font-semibold text-amber-700' : 'text-slate-500'">{{ timeLeft(t.leaseDays, t.leaseEnd) }}</p>
            </td>
            <td class="px-4 py-3 font-semibold whitespace-nowrap tabular-nums" :class="t.balance ? 'text-slate-900' : 'text-slate-400'">{{ formatUGX(t.balance) }}</td>
            <td class="px-4 py-3">
              <span class="rounded-md px-2 py-0.5 text-xs font-semibold" :class="statusStyle[t.status]">{{ statusText[t.status] }}</span>
              <p class="mt-0.5 text-[11px] whitespace-nowrap text-slate-500">{{ t.pay?.detail }}</p>
            </td>
            <td class="px-4 py-3 text-xs">
              <span v-if="t.account === 'app'" class="inline-flex items-center gap-1 font-medium text-emerald-700"><Smartphone class="size-3.5" /> App</span>
              <span v-else-if="t.account === 'managed'" class="inline-flex items-center gap-1 font-medium text-slate-600"><UserCog class="size-3.5" /> No smartphone</span>
              <button v-else class="inline-flex items-center gap-1 rounded-md bg-brand-50 px-2 py-1 font-semibold text-brand-700 hover:bg-brand-100" @click.stop="codeFor = t.id"><KeyRound class="size-3" /> Get code</button>
            </td>
            <td class="pr-4"><ChevronRight class="size-4 text-slate-300 group-hover:text-slate-500" /></td>
          </tr>
        </tbody>
      </table>
      <EmptyState v-else :kind="all.length ? 'search' : 'people'" :title="all.length ? 'No tenants match' : 'No tenants yet'" :text="all.length ? 'Try another name or filter.' : 'Use Add tenant to put someone in a house or room.'" />
    </div>

    <!-- List (phones) -->
    <div class="mt-4 overflow-hidden rounded-2xl border border-slate-200 bg-white md:hidden">
      <ul v-if="rows.length" class="divide-y divide-slate-100">
        <li v-for="t in rows" :key="t.id">
          <button type="button" class="flex w-full items-center gap-3.5 px-4 py-4 text-left active:bg-slate-50" @click="$router.push(`/landlord/tenants/${t.id}`)">
            <span class="icon-disc disc-solid size-11 rounded-full text-xs font-bold">{{ initials(t) }}</span>
            <div class="min-w-0 flex-1">
              <p class="flex items-center gap-1.5 truncate font-medium" :class="t.named ? 'text-slate-900' : 'text-slate-700'">
                {{ t.label }}
                <UserCog v-if="t.account === 'managed'" class="size-3.5 shrink-0 text-slate-400" />
                <Smartphone v-else-if="t.account === 'app'" class="size-3.5 shrink-0 text-emerald-600" />
              </p>
              <p class="truncate text-xs text-slate-500">{{ t.house }} · {{ timeLeft(t.leaseDays, t.leaseEnd) }}</p>
            </div>
            <div class="shrink-0 text-right">
              <p class="text-sm font-semibold tabular-nums" :class="t.balance ? 'text-slate-900' : 'text-slate-400'">{{ formatUGX(t.balance) }}</p>
              <span class="mt-0.5 inline-block rounded px-1.5 py-0.5 text-[11px] font-semibold" :class="statusStyle[t.status]">{{ statusText[t.status] }}</span>
            </div>
          </button>
        </li>
      </ul>
      <EmptyState v-else :kind="all.length ? 'search' : 'people'" :title="all.length ? 'No tenants match' : 'No tenants yet'" :text="all.length ? 'Try another name or filter.' : 'Add a tenant to put someone in a house or room.'" />
    </div>

    <TenantFormModal v-model="adding" @saved="onSaved" />
    <ConnectCodeModal v-if="codeFor" :tenant-id="codeFor" :model-value="true" @update:model-value="!$event && (codeFor = null)" />
  </div>
</template>

<style scoped>
/* Add tenant: round icon in the header card; the words show on hover (computers always show them) */
.add-btn {
  --color-white: #fff;
  display: inline-flex;
  height: 3rem;
  min-width: 3rem;
  align-items: center;
  justify-content: center;
  gap: 0;
  border-radius: 1rem;
  padding: 0 0.8rem;
  font-size: 0.9rem;
  font-weight: 600;
  color: #0a3b38;
  background: #fff;
  box-shadow: 0 10px 22px -10px rgb(0 0 0 / 0.45);
  transition: transform 0.15s ease, gap 0.25s ease;
}
.add-btn:active { transform: scale(0.95); }
.add-label {
  max-width: 0;
  overflow: hidden;
  white-space: nowrap;
  opacity: 0;
  transition: max-width 0.3s cubic-bezier(0.22, 1, 0.36, 1), opacity 0.2s ease;
}
.add-btn:hover, .add-btn:focus-visible, .add-open { gap: 0.5rem; }
.add-btn:hover .add-label, .add-btn:focus-visible .add-label, .add-open .add-label { max-width: 8rem; opacity: 1; }
@media (min-width: 1024px) {
  .add-btn { height: 2.75rem; gap: 0.5rem; padding: 0 1.1rem 0 0.95rem; color: #fff; background: var(--color-brand-600); box-shadow: 0 8px 18px -10px rgb(15 118 110 / 0.7); }
  .add-label { max-width: none; opacity: 1; }
}

/* Toolbar buttons (filter / more) */
:deep(.tool-btn) {
  position: relative;
  display: inline-flex;
  height: 2.75rem;
  min-width: 2.75rem;
  align-items: center;
  justify-content: center;
  gap: 0.5rem;
  border-radius: 0.875rem;
  border: 1px solid var(--color-slate-200);
  background: var(--color-white);
  padding: 0 0.85rem;
  font-size: 0.875rem;
  font-weight: 500;
  color: var(--color-slate-700);
  transition: background-color 0.15s ease, border-color 0.15s ease;
}
:deep(.tool-btn:hover) { background: var(--color-slate-50); }
:deep(.tool-btn[aria-expanded='true']) { border-color: var(--color-brand-200); background: var(--color-brand-50); color: var(--color-brand-700); }
:deep(.tool-icon) { padding: 0; }
.is-on :deep(.tool-btn) { border-color: var(--color-brand-200); color: var(--color-brand-700); }
.tool-dot {
  position: absolute;
  top: 0.45rem;
  right: 0.45rem;
  width: 0.5rem;
  height: 0.5rem;
  border-radius: 9999px;
  background: var(--color-brand-600);
  box-shadow: 0 0 0 2px var(--color-white);
}
@media (min-width: 640px) { .tool-dot { position: static; box-shadow: none; } }

</style>