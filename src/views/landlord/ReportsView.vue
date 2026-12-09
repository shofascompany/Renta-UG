<script setup>
import { computed, ref } from 'vue'
import { Download, Wallet, Percent, AlertCircle, TrendingUp, Table2, BarChart3, FileText, Loader2 } from '@lucide/vue'
import { useRentalStore } from '@/stores/rental'
import { useAuthStore } from '@/stores/auth'
import { downloadPDF } from '@/lib/pdfReport'
import { useFilter } from '@/composables/useFilter'
import { useRentAnalytics, compactUGX, longMonth, downloadCSV } from '@/composables/useRentAnalytics'
import { formatUGX, formatDate, formatPeriod } from '@/utils/format'
import AdminHeader from '@/components/admin/AdminHeader.vue'
import Panel from '@/components/admin/Panel.vue'
import KpiCard from '@/components/charts/KpiCard.vue'
import ColumnChart from '@/components/charts/ColumnChart.vue'
import SegmentBar from '@/components/charts/SegmentBar.vue'
import RankBars from '@/components/charts/RankBars.vue'

// Landlord reports: income over time, how tenants pay, how late unpaid rent is, income per house.
const rental = useRentalStore()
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
const view = useFilter('view', 'chart') // chart | table (the same numbers as a table)

const houses = computed(() =>
  a.byHouse.value.map((h) => ({ label: h.label, sub: h.occupied ? '' : 'vacant', value: h.value })),
)
const aging = computed(() => a.aging.value.map((b) => ({ label: b.label, sub: b.count ? `${b.count} charge${b.count === 1 ? '' : 's'}` : '', value: b.value })))

// ── Exports: CSV (Excel, Google Sheets) or PDF (to print or send) ──
const auth = useAuthStore()
const stamp = () => new Date().toLocaleDateString('en-CA')
const sum = (rows, f) => rows.reduce((s, r) => s + (Number(f(r)) || 0), 0).toLocaleString('en-US')
const pdfBusy = ref('')
const pdfError = ref('')
// One export, either format. The PDF gets a title, the landlord's name and a totals row.
async function save(kind, format) {
  const r = REPORTS[kind]()
  if (format === 'csv') return downloadCSV(`${r.file}-${stamp()}.csv`, r.columns, r.rows)
  pdfError.value = ''
  pdfBusy.value = kind
  try {
    await downloadPDF(`${r.file}-${stamp()}.pdf`, { title: r.title, subtitle: r.subtitle, owner: auth.user?.name, columns: r.columns, rows: r.rows, totals: r.totals })
  } catch (e) {
    pdfError.value = `Could not make the PDF: ${e.message}`
  } finally {
    pdfBusy.value = ''
  }
}
const REPORTS = {
  monthly: () => {
    const columns = [
      { label: 'Month', value: (m) => longMonth(m.period) },
      { label: 'Billed (UGX)', value: (m) => m.billed },
      { label: 'Collected (UGX)', value: (m) => m.collected },
      { label: 'Unpaid (UGX)', value: (m) => m.billed - m.collected },
      { label: 'Collection rate (%)', value: (m) => m.rate },
    ]
    const rows = months.value
    return {
      file: 'renta-monthly-report', title: 'Monthly rent report', subtitle: `Last ${range.value} months`, columns, rows,
      totals: ['Total', sum(rows, (m) => m.billed), sum(rows, (m) => m.collected), sum(rows, (m) => m.billed - m.collected), `${totals.value.rate}%`],
    }
  },
  payments: () => {
    const columns = [
      { label: 'Month', value: (p) => formatPeriod(p.period) },
      { label: 'Tenant', value: (p) => rental.tenantById(p.tenantId)?.name ?? '' },
      { label: 'House', value: (p) => rental.placeName(p.propertyId) },
      { label: 'Rent (UGX)', value: (p) => p.amount },
      { label: 'Paid (UGX)', value: (p) => p.amountPaid },
      { label: 'Balance (UGX)', value: (p) => p.balance },
      { label: 'Due date', value: (p) => p.dueDate },
      { label: 'Paid on', value: (p) => (p.paidAt ? formatDate(p.paidAt) : '') },
      { label: 'Method', value: (p) => p.method ?? '' },
      { label: 'Reference', value: (p) => p.reference ?? '' },
      { label: 'Status', value: (p) => p.status },
    ]
    const rows = [...rental.payments].sort((x, y) => y.period.localeCompare(x.period))
    return {
      file: 'renta-payments', title: 'All rent charges and payments', subtitle: `${rows.length} rent charges`, columns, rows,
      totals: ['Total', '', '', sum(rows, (p) => p.amount), sum(rows, (p) => p.amountPaid), sum(rows, (p) => p.balance), '', '', '', '', ''],
    }
  },
  houses: () => {
    const columns = [
      { label: 'House', value: (h) => h.label },
      { label: 'Collected (UGX)', value: (h) => h.value },
      { label: 'Unpaid (UGX)', value: (h) => h.owed },
      { label: 'Occupied', value: (h) => (h.occupied ? 'Yes' : 'No') },
    ]
    const rows = a.byHouse.value
    return {
      file: 'renta-income-by-house', title: 'Income per house', subtitle: 'Everything collected so far', columns, rows,
      totals: ['Total', sum(rows, (h) => h.value), sum(rows, (h) => h.owed), ''],
    }
  },
}
const exportMonthly = () => save('monthly', 'csv')
const exportHouses = () => save('houses', 'csv')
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
      <button class="btn-secondary h-10" @click="exportMonthly"><Download class="size-4" /> Export</button>
    </AdminHeader>

    <!-- Period totals -->
    <div class="kpi-row">
      <KpiCard :label="`Collected · ${range} months`" :value="formatUGX(totals.collected)" :icon="Wallet" tone="emerald" :trend="months.map((m) => m.collected)" />
      <KpiCard label="Collection rate" :value="`${totals.rate}%`" :icon="Percent" tone="sky" :hint="`of ${formatUGX(totals.billed)} billed`" />
      <KpiCard label="Average per month" :value="formatUGX(totals.average)" :icon="TrendingUp" tone="brand" :hint="totals.best?.collected ? `Best: ${longMonth(totals.best.period)}` : 'No income yet'" />
      <KpiCard label="Unpaid now" :value="formatUGX(a.outstanding.value)" :icon="AlertCircle" tone="red" :hint="`${formatUGX(a.overdueTotal.value)} overdue`" />
    </div>

    <!-- Income over time -->
    <Panel class="mt-6" title="Billed vs collected" :subtitle="`Rent per month · last ${range} months`">
      <template #action>
        <div class="flex rounded-lg bg-slate-100 p-0.5 text-xs">
          <button class="flex h-7 items-center gap-1 rounded-md px-2.5 font-medium" :class="view === 'chart' ? 'bg-white text-slate-900 shadow-sm' : 'text-slate-500'" @click="view = 'chart'"><BarChart3 class="size-3.5" /> Chart</button>
          <button class="flex h-7 items-center gap-1 rounded-md px-2.5 font-medium" :class="view === 'table' ? 'bg-white text-slate-900 shadow-sm' : 'text-slate-500'" @click="view = 'table'"><Table2 class="size-3.5" /> Table</button>
        </div>
      </template>
      <ColumnChart v-if="view === 'chart'" :data="chart" value-label="Collected" ghost-label="Billed" :format="formatUGX" :tick="compactUGX" :height="260" />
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
      <Panel title="How tenants pay" subtitle="Share of all money received">
        <SegmentBar :parts="a.methods.value" :format="formatUGX" />
      </Panel>

      <Panel title="Unpaid rent by age" subtitle="How late each unpaid month is">
        <RankBars :rows="aging" :format="formatUGX" ramp :limit="5" />
      </Panel>

      <Panel class="lg:col-span-2" title="Income per house" subtitle="Everything collected so far">
        <template #action>
          <button class="inline-flex items-center gap-1 text-xs font-semibold text-brand-700 hover:text-brand-600" @click="exportHouses"><Download class="size-3.5" /> CSV</button>
        </template>
        <RankBars :rows="houses" :format="formatUGX" :limit="12" />
      </Panel>
    </div>

    <!-- Downloads -->
    <Panel class="mt-6" title="Download your data" subtitle="PDF to print or send · CSV opens in Excel or Google Sheets">
      <div class="grid gap-3 sm:grid-cols-3">
        <div v-for="d in [
          { kind: 'monthly', label: 'Monthly report', sub: `Billed, collected, rate · ${range} months` },
          { kind: 'payments', label: 'All payments', sub: `${rental.payments.length} rent charges with status` },
          { kind: 'houses', label: 'Income per house', sub: `${rental.properties.length} houses` },
        ]" :key="d.kind" class="rounded-xl border border-slate-200 p-4">
          <p class="font-semibold text-slate-900">{{ d.label }}</p>
          <p class="truncate text-xs text-slate-500">{{ d.sub }}</p>
          <div class="mt-3 grid grid-cols-2 gap-2">
            <button type="button" class="btn-primary h-9 rounded-lg text-sm" :disabled="pdfBusy === d.kind" @click="save(d.kind, 'pdf')">
              <Loader2 v-if="pdfBusy === d.kind" class="size-4 animate-spin" /><FileText v-else class="size-4" /> PDF
            </button>
            <button type="button" class="btn-secondary h-9 rounded-lg text-sm" @click="save(d.kind, 'csv')"><Download class="size-4" /> CSV</button>
          </div>
        </div>
      </div>
      <p v-if="pdfError" class="form-error mt-3" role="alert">{{ pdfError }}</p>
    </Panel>
  </div>
</template>
