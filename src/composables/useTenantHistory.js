import { computed, toValue } from 'vue'
import { useRentalStore } from '@/stores/rental'
import { useReceiptDownload } from '@/composables/useReceiptDownload'
import { partsText } from '@/utils/rentCycle'
import { dayRange } from '@/lib/receiptImage'
import { paymentKey, paymentOf } from '@/utils/paymentGroups'

// One tenant's rent months and payments, newest first, as short rows. Each row opens its own page (PaymentDetailView):
// a month with ?only=month, a payment focused with ?receipt= (its dates, the receipt to download or send on WhatsApp,
// Edit, Reverse). Used by the tenant's page (the Recent months and Payments buttons) and by their list pages
// (TenantHistoryView). `tenantId`: a ref, a getter or a string.
export function useTenantHistory(tenantId) {
  const rental = useRentalStore()
  const { windowsFor } = useReceiptDownload()
  const tenant = computed(() => rental.tenantById(toValue(tenantId)) ?? null)

  const receipts = computed(() =>
    tenant.value
      ? rental.payment_receipts.filter((r) => r.tenantId === tenant.value.id).sort((a, b) => String(b.receivedAt).localeCompare(String(a.receivedAt)))
      : [],
  )
  const windows = computed(() => (tenant.value ? windowsFor(tenant.value.id) : new Map()))

  // The rental time some receipts bought: "2 Sept – 1 Oct 2026" and "1 month" (a month given all its days reads
  // "1 month"; shown from the day after the time before it ended, utils/rentWindows.js)
  function timeOf(list) {
    const ws = list.map((r) => windows.value.get(r.id)).filter((w) => w && w.days > 0)
    if (!ws.length) return null
    const from = ws.map((w) => w.start ?? w.from).sort()[0]
    const to = ws.map((w) => w.to).sort().at(-1)
    return { range: dayRange(from, to), length: partsText(ws.map((w) => ({ days: w.days, len: w.len }))) }
  }

  // Their rent months, newest first: the rental time each gave
  const rentMonths = computed(() =>
    (tenant.value ? rental.paymentsForTenant(tenant.value.id) : []).map((p) => ({
      p,
      mon: new Date(`${p.period}-01T12:00:00`).toLocaleDateString('en-GB', { month: 'short' }),
      year: p.period.slice(0, 4),
      time: timeOf(receipts.value.filter((r) => r.paymentId === p.id)),
      link: { path: `/landlord/payments/${p.id}`, query: { only: 'month' } },
    })),
  )

  // Their payments, newest first, each one WHOLE (utils/paymentGroups.js): money that paid two months is one payment,
  // as on the Payments page
  const periodOf = (paymentId) => rental.paymentById(paymentId)?.period ?? ''
  const payments = computed(() => {
    const seen = new Set()
    return receipts.value
      .filter((r) => !seen.has(paymentKey(r)) && seen.add(paymentKey(r)))
      .map((r) => {
        const g = paymentOf(rental.payment_receipts, r.id, periodOf)
        return {
          ...g,
          kind: /cash/i.test(g.method ?? '') ? 'cash' : /bank/i.test(g.method ?? '') ? 'bank' : 'mobile',
          time: timeOf(g.receipts),
          link: { path: `/landlord/payments/${g.receipts[0].paymentId}`, query: { receipt: g.id } },
        }
      })
  })

  return { rentMonths, payments }
}
