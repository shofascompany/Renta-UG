<script setup>
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import {
  Wallet, Percent, AlertCircle, TrendingUp, Table2, ChartColumn, ChartLine, FileText, FileDown, Loader2, Check,
  Smartphone, Landmark, Banknote, CalendarDays,
} from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { useAuthStore } from '@/stores/auth'
import { downloadPDF, landlordOf } from '@/lib/pdfReport'
import { useFilter } from '@/composables/useFilter'
import { useRentAnalytics, compactUGX, longMonth } from '@/composables/useRentAnalytics'
import { formatUGX } from '@/utils/format'
import { fullDate, coverText, utilityPaidWith } from '@/utils/utilityMonths'
import { receiptNumber } from '@/lib/receiptImage'
import { rentWindows, monthTime } from '@/utils/rentWindows'
import AdminHeader from '@/components/admin/AdminHeader.vue'
import Panel from '@/components/admin/Panel.vue'
import KpiCard from '@/components/charts/KpiCard.vue'
import ColumnChart from '@/components/charts/ColumnChart.vue'
import SegmentBar from '@/components/charts/SegmentBar.vue'
import RankBars from '@/components/charts/RankBars.vue'
import BaseModal from '@/components/BaseModal.vue'

// Landlord reports: income over time (bar or line graph, or a table), how tenants pay (mobile money, bank, cash),
// how late unpaid rent is, income per house, and one download: the general report of a chosen year, as a PDF
// (rent, and the utility fees: water, electricity, garbage collection…).
const rental = useRentalStore()
const auth = useAuthStore()
const a = useRentAnalytics()

const range = useFilter('range', 12) // months: 6 | 12
const months = computed(() => (range.value === 12 ? a.months12.value : a.months6.value))
const totals = computed(() => {
  const billed = months.value.reduce((s, m) => s + m.billed, 0)
  const collected = months.value.reduce((s, m) => s + m.collected, 0)
  const active = months.value.filter((m) => m.billed)
  return {
    billed,
    collected,
    rate: billed ? Math.round((collected / billed) * 100) : 0,
    average: active.length ? Math.round(collected / active.length) : 0,
    best: [...months.value].sort((x, y) => y.collected - x.collected)[0],
  }
})
const chart = computed(() => months.value.map((m) => ({ label: m.label, full: longMonth(m.period), value: m.collected, ghost: m.billed })))
// The same numbers three ways: bar graph, line graph or a table
const VIEWS = [
  { key: 'bar', label: 'Bar', icon: ChartColumn },
  { key: 'line', label: 'Line', icon: ChartLine },
  { key: 'table', label: 'Table', icon: Table2 },
]
const view = useFilter('view', 'bar', VIEWS.map((v) => v.key))

const houses = computed(() =>
  a.byHouse.value.map((h) => ({ label: h.label, sub: h.occupied ? '' : 'vacant', value: h.value })),
)
const aging = computed(() => a.aging.value.map((b) => ({ label: b.label, sub: b.count ? `${b.count} charge${b.count === 1 ? '' : 's'}` : '', value: b.value })))

// How tenants pay: mobile money vs bank vs cash, from every payment received (the receipts in the database)
const CHANNEL_ICON = { 'Mobile money': Smartphone, Bank: Landmark, Cash: Banknote }
const channelsPaid = computed(() => a.channels.value.reduce((s, c) => s + c.count, 0))

// ── General report: every rent charge and payment of one year, and its utility fees, as a PDF ──
const yearOf = (d) => (d ? new Date(d).getFullYear() : null)
// Utility fees received in a year (water, electricity, garbage collection…): the confirmed payments, by the day paid
const feesIn = (year) => rental.utility_payments.filter((p) => p.status === 'confirmed' && String(p.paidOn ?? '').startsWith(`${year}-`))
const years = computed(() => {
  const set = new Set([new Date().getFullYear()])
  for (const p of rental.payments) if (p.period) set.add(Number(p.period.slice(0, 4)))
  for (const r of a.revenue.value) if (yearOf(r.at)) set.add(yearOf(r.at))
  for (const p of rental.utility_payments) if (p.status === 'confirmed' && /^\d{4}-/.test(p.paidOn ?? '')) set.add(Number(p.paidOn.slice(0, 4)))
  return [...set].filter(Boolean).sort((x, y) => y - x)
})
const chargesIn = (year) => rental.payments.filter((p) => String(p.period).startsWith(`${year}-`))
const hasReport = (year) => chargesIn(year).length > 0 || feesIn(year).length > 0
// Under each year: "12 rent charges · 4 utility fees"
const yearLine = (year) => {
  const n = chargesIn(year).length
  const f = feesIn(year).length
  return [`${n} rent charge${n === 1 ? '' : 's'}`, f && `${f} utility fee${f === 1 ? '' : 's'}`].filter(Boolean).join(' · ')
}
const reportOpen = ref(false)
const reportYear = ref(null)
const reportBusy = ref(false)
const reportError = ref('')
function openReport() {
  reportError.value = ''
  reportYear.value = years.value.find((y) => hasReport(y)) ?? years.value[0]
  reportOpen.value = true
}
// The yearly reminder in the inbox (database/78) links to ?report=<year>: the download opens with that year chosen
// (the link is then tidied away, so Back doesn't open it again)
const route = useRoute()
const router = useRouter()
watch(
  () => route.query.report,
  (y) => {
    if (typeof y !== 'string' || !/^\d{4}$/.test(y)) return
    openReport()
    if (years.value.includes(Number(y))) reportYear.value = Number(y)
    router.replace({ query: { ...route.query, report: undefined } })
  },
  { immediate: true },
)
const money = (n) => `UGX ${Math.round(Number(n) || 0).toLocaleString('en-US')}`
const sum = (rows, f) => rows.reduce((s, r) => s + (Number(f(r)) || 0), 0)
const tenantName = (id) => rental.tenantById(id)?.name ?? 'Former tenant'
const place = (id) => (id && rental.propertyById(id) ? rental.placeName(id) : 'Removed house')
const STATUS = { paid: 'Paid', pending: 'Due', overdue: 'Overdue' }
async function downloadReport() {
  const year = reportYear.value
  if (!year || reportBusy.value) return
  reportError.value = ''
  reportBusy.value = true
  try {
    // Each rent month: the days it was paid and the rental time those payments bought, the same dates as on their
    // receipts (utils/rentWindows.js): it starts the day after the time before it ended (the first month of the rental
    // time: on its own day) and ends on the day it ends
    const windows = new Map()
    const windowsOf = (tenantId) => {
      if (!windows.has(tenantId)) {
        windows.set(
          tenantId,
          rentWindows(
            rental.tenantById(tenantId),
            rental.receiptsByTenant.get(tenantId),
            (id) => rental.paymentById(id),
            (id) => rental.receiptsByPayment.get(id),
          ),
        )
      }
      return windows.get(tenantId)
    }
    const times = new Map(chargesIn(year).map((p) => [p.id, monthTime(rental.receiptsByPayment.get(p.id), windowsOf(p.tenantId))]))
    const timeOf = (p) => times.get(p.id)
    // The days it was paid ("3 Dec 2026, 20 Dec 2026" when paid in turns)
    const paidDays = (p) => {
      const at = timeOf(p).paidAt.length ? timeOf(p).paidAt : p.paidAt ? [p.paidAt] : []
      return [...new Set(at.map((d) => fullDate(d, true)))].join(', ')
    }
    // Oldest payment first; months not paid yet by the day they were due
    const sortDay = (p) => String(timeOf(p).paidAt[0] ?? p.paidAt ?? p.dueDate ?? '')
    const rows = chargesIn(year).sort(
      (x, y) => sortDay(x).localeCompare(sortDay(y)) || x.period.localeCompare(y.period) || tenantName(x.tenantId).localeCompare(tenantName(y.tenantId)),
    )
    const billed = sum(rows, (p) => p.amount)
    const collected = sum(rows, (p) => p.amountPaid)
    // Money received during the year, by how it came in (from the receipts)
    const received = a.revenue.value.filter((r) => yearOf(r.at) === year)
    const by = (label) => received.filter((r) => r.channel === label)
    const count = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`
    const channelLine = (label) => {
      const list = by(label)
      return `${money(sum(list, (r) => r.amount))} · ${count(list.length, 'payment')}`
    }
    const rentReceived = sum(received, (r) => r.amount)

    // Utility fees (water, electricity, garbage collection…): confirmed payments made in the year, oldest first
    const fees = feesIn(year).sort(
      (x, y) => String(x.paidOn).localeCompare(String(y.paidOn)) || tenantName(x.tenantId).localeCompare(tenantName(y.tenantId)),
    )
    const feesTotal = sum(fees, (p) => p.amount)
    // One line per utility, the largest first: "Garbage collection fees · UGX 120,000 · 4 payments"
    const perUtility = [
      ...fees
        .reduce((m, p) => {
          const e = m.get(p.utilityId) ?? { name: rental.utilityById(p.utilityId)?.name ?? p.utilityName, total: 0, n: 0 }
          e.total += p.amount
          e.n += 1
          return m.set(p.utilityId, e)
        }, new Map())
        .values(),
    ].sort((x, y) => y.total - x.total || x.name.localeCompare(y.name))
    const feesLabel = (name) => (/\bfees?$/i.test(name) ? name : `${name} fees`)
    // Only for landlords who use utilities (or were paid some this year)
    const withFees = fees.length > 0 || rental.utilities.length > 0
    const houseOf = (tenantId) => {
      const t = rental.tenantById(tenantId)
      return place(t?.propertyId ?? t?.lastPropertyId)
    }

    await downloadPDF(`renta-general-report-${year}.pdf`, {
      title: `General report ${year}`,
      subtitle: withFees
        ? `Every rent charge, payment and utility fee of ${year} · ${count(rows.length, 'rent charge')} · ${count(fees.length, 'utility fee')}`
        : `Every rent charge and payment of ${year} · ${count(rows.length, 'rent charge')}`,
      landlord: landlordOf(auth),
      summary: [
        ['Rent billed', money(billed)],
        ['Rent collected', money(collected)],
        ['Still unpaid', money(sum(rows, (p) => p.balance))],
        ['Collection rate', billed ? `${Math.round((collected / billed) * 100)}%` : '-'],
        [`Rent received in ${year}`, money(rentReceived)],
        ['By mobile money', channelLine('Mobile money')],
        ['By bank', channelLine('Bank')],
        ['In cash', channelLine('Cash')],
        ...(withFees
          ? [
              [`Utility fees received in ${year}`, `${money(feesTotal)} · ${count(fees.length, 'payment')}`],
              ...perUtility.map((u) => [feesLabel(u.name), `${money(u.total)} · ${count(u.n, 'payment')}`]),
              [`Rent and utility fees received in ${year}`, money(rentReceived + feesTotal)],
            ]
          : []),
      ],
      empty: `No rent charges in ${year}.`,
      columns: [
        { label: 'Date of payment', value: paidDays },
        { label: 'Tenant', value: (p) => tenantName(p.tenantId) },
        { label: 'House', value: (p) => place(p.propertyId) },
        { label: 'Rent (UGX)', value: (p) => p.amount },
        { label: 'Paid (UGX)', value: (p) => p.amountPaid },
        { label: 'Balance (UGX)', value: (p) => p.balance },
        { label: 'Rental time starts on', value: (p) => (timeOf(p).start ? fullDate(timeOf(p).start, true) : ''), nowrap: true },
        { label: 'Rental time ends on', value: (p) => (timeOf(p).to ? fullDate(timeOf(p).to, true) : ''), nowrap: true },
        { label: 'Method', value: (p) => p.method ?? '' },
        { label: 'Reference', value: (p) => p.reference ?? '' },
        { label: 'Status', value: (p) => STATUS[p.status] ?? p.status },
      ],
      rows,
      totals: ['Total', '', '', billed.toLocaleString('en-US'), collected.toLocaleString('en-US'), sum(rows, (p) => p.balance).toLocaleString('en-US'), '', '', '', '', ''],
      sections: withFees
        ? [
            {
              title: `Utility fees ${year}`,
              subtitle: `${perUtility.length ? perUtility.map((u) => u.name).join(', ') : 'Utilities'} · every payment you confirmed or recorded in ${year}, by the day it was paid`,
              columns: [
                { label: 'Paid on', value: (p) => fullDate(p.paidOn, true), nowrap: true },
                { label: 'Tenant', value: (p) => tenantName(p.tenantId) },
                { label: 'House', value: (p) => houseOf(p.tenantId) },
                { label: 'Utility', value: (p) => p.utilityName },
                { label: 'Days it pays for', value: (p) => coverText(p, true) },
                { label: 'Amount (UGX)', value: (p) => p.amount },
                { label: 'Paid with', value: (p) => utilityPaidWith(p) },
                { label: 'Recorded by', value: (p) => (p.submittedRole === 'landlord' ? 'You' : 'Tenant') },
                { label: 'Receipt No.', value: (p) => receiptNumber(p.id), nowrap: true },
              ],
              rows: fees,
              totals: fees.length ? ['Total', '', '', '', '', feesTotal.toLocaleString('en-US'), '', '', ''] : null,
              empty: `No utility fees were paid in ${year}.`,
            },
          ]
        : null,
    })
    reportOpen.value = false
  } catch (e) {
    reportError.value = `Could not make the PDF: ${e.message}`
  } finally {
    reportBusy.value = false
  }
}
</script>

<template>
  <div class="mx-auto max-w-6xl">
    <AdminHeader eyebrow="Statistics" title="Reports" subtitle="Your rental income, how tenants pay and where money is owed.">
      <div class="range-switch flex rounded-xl border border-slate-200 bg-white p-0.5 text-sm">
        <button
          v-for="r in [6, 12]"
          :key="r"
          class="h-full min-h-9 flex-1 rounded-[0.7rem] px-2 font-medium whitespace-nowrap transition"
          :class="range === r ? 'bg-slate-900 text-white' : 'text-slate-600 hover:text-slate-900'"
          @click="range = r"
        >{{ r }} months</button>
      </div>
    </AdminHeader>

    <!-- Period totals -->
    <div class="kpi-row">
      <KpiCard :label="`Collected · ${range} months`" :value="formatUGX(totals.collected)" :icon="Wallet" tone="emerald" :trend="months.map((m) => m.collected)" />
      <KpiCard label="Collection rate" :value="`${totals.rate}%`" :icon="Percent" tone="sky" :hint="`of ${formatUGX(totals.billed)} billed`" />
      <KpiCard label="Average per month" :value="formatUGX(totals.average)" :icon="TrendingUp" tone="brand" :hint="totals.best?.collected ? `Best: ${longMonth(totals.best.period)}` : 'No income yet'" />
      <KpiCard label="Unpaid now" :value="formatUGX(a.outstanding.value)" :icon="AlertCircle" tone="red" :hint="`${formatUGX(a.overdueTotal.value)} overdue`" />
    </div>

    <!-- Income over time: bar graph, line graph or table -->
    <Panel class="mt-6" title="Billed vs collected" :subtitle="`Rent per month · last ${range} months`">
      <template #action>
        <div class="flex rounded-lg bg-slate-100 p-0.5 text-xs" role="tablist" aria-label="Show as">
          <button
            v-for="v in VIEWS"
            :key="v.key"
            type="button"
            role="tab"
            :aria-selected="view === v.key"
            class="flex h-7 items-center gap-1 rounded-md px-2.5 font-medium"
            :class="view === v.key ? 'bg-white text-slate-900 shadow-sm' : 'text-slate-500'"
            @click="view = v.key"
          ><component :is="v.icon" class="size-3.5" /> {{ v.label }}</button>
        </div>
      </template>
      <ColumnChart v-if="view !== 'table'" :type="view" :data="chart" value-label="Collected" ghost-label="Billed" :format="formatUGX" :tick="compactUGX" :height="260" />
      <!-- Phones: one card per month, no sideways scrolling -->
      <ul v-if="view === 'table'" class="-mx-5 -my-5 divide-y divide-slate-100 sm:hidden">
        <li v-for="m in [...months].reverse()" :key="m.period" class="px-5 py-3.5">
          <div class="flex items-baseline justify-between gap-3">
            <p class="font-medium text-slate-900">{{ longMonth(m.period) }}</p>
            <p class="text-sm font-semibold" :class="m.rate >= 90 ? 'text-emerald-700' : m.rate >= 60 ? 'text-slate-900' : 'text-red-600'">{{ m.billed ? `${m.rate}%` : '—' }}</p>
          </div>
          <dl class="mt-1.5 grid grid-cols-3 gap-2 text-xs tabular-nums">
            <div><dt class="text-slate-500">Billed</dt><dd class="font-medium text-slate-700">{{ formatUGX(m.billed) }}</dd></div>
            <div><dt class="text-slate-500">Collected</dt><dd class="font-semibold text-slate-900">{{ formatUGX(m.collected) }}</dd></div>
            <div><dt class="text-slate-500">Unpaid</dt><dd class="font-medium text-slate-700">{{ formatUGX(m.billed - m.collected) }}</dd></div>
          </dl>
        </li>
      </ul>
      <div v-if="view === 'table'" class="-mx-5 -my-5 hidden overflow-x-auto sm:block">
        <table class="min-w-full text-sm">
          <thead class="bg-slate-50 text-left text-xs font-semibold tracking-wide text-slate-500 uppercase">
            <tr><th class="px-5 py-3">Month</th><th class="px-5 py-3 text-right">Billed</th><th class="px-5 py-3 text-right">Collected</th><th class="px-5 py-3 text-right">Unpaid</th><th class="px-5 py-3 text-right">Rate</th></tr>
          </thead>
          <tbody class="divide-y divide-slate-100 tabular-nums">
            <tr v-for="m in [...months].reverse()" :key="m.period">
              <td class="px-5 py-3 font-medium text-slate-900">{{ longMonth(m.period) }}</td>
              <td class="px-5 py-3 text-right text-slate-600">{{ formatUGX(m.billed) }}</td>
              <td class="px-5 py-3 text-right font-medium text-slate-900">{{ formatUGX(m.collected) }}</td>
              <td class="px-5 py-3 text-right text-slate-600">{{ formatUGX(m.billed - m.collected) }}</td>
              <td class="px-5 py-3 text-right font-semibold" :class="m.rate >= 90 ? 'text-emerald-700' : m.rate >= 60 ? 'text-slate-900' : 'text-red-600'">{{ m.billed ? `${m.rate}%` : '—' }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </Panel>

    <div class="mt-6 grid gap-6 lg:grid-cols-2">
      <!-- Mobile money vs bank vs cash, then each network on its own -->
      <Panel title="How tenants pay" subtitle="Mobile money, bank and cash · all money received">
        <div class="viz grid grid-cols-3 gap-2" data-channels>
          <div v-for="c in a.channels.value" :key="c.label" class="min-w-0 rounded-2xl bg-slate-50 p-3">
            <p class="flex items-center gap-1.5 truncate text-xs font-medium text-slate-600">
              <span class="flex size-6 shrink-0 items-center justify-center rounded-lg text-white" :style="{ background: c.color }"><component :is="CHANNEL_ICON[c.label]" class="size-3.5" /></span>
              {{ c.label }}
            </p>
            <p class="mt-2 truncate text-sm font-bold text-slate-900 tabular-nums sm:text-base">{{ formatUGX(c.value) }}</p>
            <p class="truncate text-[11px] text-slate-500">{{ c.count }} payment{{ c.count === 1 ? '' : 's' }} · {{ c.share }}%</p>
          </div>
        </div>
        <p v-if="!channelsPaid" class="mt-3 text-xs text-slate-500">Once tenants pay, each way they pay is counted here.</p>
        <p class="mt-5 mb-2 text-xs font-semibold tracking-[0.12em] text-slate-400 uppercase">By network and bank</p>
        <SegmentBar :parts="a.methods.value" :format="formatUGX" />
      </Panel>

      <Panel title="Unpaid rent by age" subtitle="How late each unpaid month is">
        <RankBars :rows="aging" :format="formatUGX" ramp :limit="5" />
      </Panel>

      <Panel class="lg:col-span-2" title="Income per house" subtitle="Everything collected so far">
        <RankBars :rows="houses" :format="formatUGX" :limit="12" />
      </Panel>
    </div>

    <!-- Download: the general report of one year (PDF) -->
    <Panel class="mt-6" title="Download" subtitle="A PDF to print or send">
      <div class="flex flex-col gap-4 rounded-2xl border border-slate-200 p-4 sm:flex-row sm:items-center">
        <span class="icon-tile tile-teal size-12 shrink-0"><FileText class="size-6" /></span>
        <div class="min-w-0 flex-1">
          <p class="font-semibold text-slate-900">General report</p>
          <p class="text-sm text-slate-500">Every rent charge and payment of a year, with totals and mobile money, bank and cash, and the utility fees (water, garbage collection…).</p>
        </div>
        <button type="button" class="btn-primary h-11 shrink-0 rounded-xl" data-general-report @click="openReport">
          <FileDown class="size-4" /> General report
        </button>
      </div>
    </Panel>

    <!-- Which year? Then the PDF -->
    <BaseModal v-model="reportOpen" title="General report" width="max-w-md" center>
      <p class="text-sm text-slate-600">Which year should the report cover?</p>
      <div class="mt-4 grid grid-cols-2 gap-2.5 sm:grid-cols-3" role="radiogroup" aria-label="Year">
        <button
          v-for="y in years"
          :key="y"
          type="button"
          role="radio"
          :aria-checked="reportYear === y"
          class="year-btn"
          :class="reportYear === y && 'year-on'"
          @click="reportYear = y"
        >
          <span class="flex items-center gap-1.5 text-base font-bold tabular-nums"><CalendarDays class="size-4 opacity-70" /> {{ y }}</span>
          <span class="text-[11px] font-medium leading-snug opacity-75">{{ yearLine(y) }}</span>
          <span v-if="reportYear === y" class="year-check"><Check class="size-3" stroke-width="3" /></span>
        </button>
      </div>
      <p v-if="reportYear && !hasReport(reportYear)" class="mt-3 text-xs text-amber-700">There are no rent charges or utility fees in {{ reportYear }} yet.</p>
      <p v-if="reportError" class="form-error mt-3" role="alert">{{ reportError }}</p>
      <button type="button" class="btn-primary mt-5 h-12 w-full rounded-2xl" :data-busy="reportBusy" :disabled="reportBusy || !reportYear || !hasReport(reportYear)" @click="downloadReport">
        <Loader2 v-if="reportBusy" class="size-4 animate-spin" /><FileDown v-else class="size-4" />
        {{ reportBusy ? 'Making the PDF…' : `Download ${reportYear ?? ''} report (PDF)` }}
      </button>
    </BaseModal>
  </div>
</template>

<style scoped>
/* Year choice in the General report card */
.year-btn {
  position: relative;
  display: flex;
  flex-direction: column;
  align-items: flex-start;
  gap: 0.15rem;
  border-radius: 1rem;
  padding: 0.8rem 0.9rem;
  text-align: left;
  color: var(--color-slate-800);
  background: var(--color-white);
  box-shadow: inset 0 0 0 1.5px var(--color-slate-200);
  transition: box-shadow 0.15s ease, background-color 0.15s ease, transform 0.12s ease;
}
.year-btn:hover { box-shadow: inset 0 0 0 1.5px var(--color-slate-300); }
.year-btn:active { transform: scale(0.97); }
.year-on { color: var(--color-brand-800); background: var(--color-brand-50); box-shadow: inset 0 0 0 2px var(--color-brand-500); }
.year-check {
  position: absolute;
  top: 0.55rem;
  right: 0.55rem;
  display: flex;
  width: 1.25rem;
  height: 1.25rem;
  align-items: center;
  justify-content: center;
  border-radius: 9999px;
  color: #fff;
  background: var(--color-brand-600);
}
</style>
