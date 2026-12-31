import test from 'node:test'
import assert from 'node:assert/strict'
import { instalmentsOf, rentWindows, monthTime } from '../src/utils/rentWindows.js'

// The rental time each rent payment bought: the same dates on receipts, the payment pages and the General report.
const windowsOf = (tenant, charges, receipts) =>
  rentWindows(
    tenant,
    receipts,
    (id) => charges.find((c) => c.id === id),
    (id) => receipts.filter((r) => r.paymentId === id),
  )

test('a month paid on 1 December runs 1 December 2026 – 1 January 2027 (31 days)', () => {
  const tenant = { leaseStart: '2026-12-01', leaseEnd: '2027-01-01' }
  const charges = [{ id: 'c1', amount: 400000, amountPaid: 400000, period: '2026-12', monthDays: 31 }]
  const receipts = [{ id: 'r1', paymentId: 'c1', receivedAt: '2026-12-01T09:00:00Z', amount: 400000 }]
  const w = windowsOf(tenant, charges, receipts).get('r1')
  assert.deepEqual(w, { from: '2026-12-01', start: '2026-12-01', to: '2027-01-01', days: 31, len: 31, first: true })
})

test('the next month runs on from the day the one before it ended, whatever day it was paid; shown, it starts the day after', () => {
  const tenant = { leaseStart: '2026-12-01', leaseEnd: '2027-02-01' }
  const charges = [
    { id: 'c1', amount: 400000, amountPaid: 400000, period: '2026-12', monthDays: 31 },
    { id: 'c2', amount: 400000, amountPaid: 400000, period: '2027-01', monthDays: 31 },
  ]
  const receipts = [
    { id: 'r1', paymentId: 'c1', receivedAt: '2026-12-01T09:00:00Z', amount: 400000 },
    { id: 'r2', paymentId: 'c2', receivedAt: '2026-12-20T09:00:00Z', amount: 400000 },
  ]
  const ws = windowsOf(tenant, charges, receipts)
  assert.equal(ws.get('r1').to, '2027-01-01')
  assert.deepEqual(ws.get('r2'), { from: '2027-01-01', start: '2027-01-02', to: '2027-02-01', days: 31, len: 31, first: false })
  // the first month of the rental time starts on its own day
  assert.equal(ws.get('r1').start, '2026-12-01')
})

test('a month paid in two turns: each payment gets the days it bought, one after the other', () => {
  const tenant = { leaseStart: '2026-12-01', leaseEnd: '2027-01-01' }
  const charge = { id: 'c1', amount: 310000, amountPaid: 310000, period: '2026-12', monthDays: 31 }
  const receipts = [
    { id: 'r1', paymentId: 'c1', receivedAt: '2026-12-01T09:00:00Z', amount: 100000 },
    { id: 'r2', paymentId: 'c1', receivedAt: '2026-12-08T09:00:00Z', amount: 210000 },
  ]
  const plan = instalmentsOf(charge, tenant, receipts)
  assert.deepEqual(plan.rows.map((r) => r.days), [10, 21])
  assert.equal(plan.balance, 0)
  assert.equal(plan.days, 31)
  const ws = windowsOf(tenant, [charge], receipts)
  assert.deepEqual([ws.get('r1').from, ws.get('r1').to], ['2026-12-01', '2026-12-11'])
  assert.deepEqual([ws.get('r2').from, ws.get('r2').to], ['2026-12-11', '2027-01-01'])
})

test('General report: a month shows when it was paid and the day its rental time starts and ends', () => {
  const tenant = { leaseStart: '2026-12-01', leaseEnd: '2027-01-01' }
  const charge = { id: 'c1', amount: 310000, amountPaid: 310000, period: '2026-12', monthDays: 31 }
  const receipts = [
    { id: 'r2', paymentId: 'c1', receivedAt: '2026-12-08T09:00:00Z', amount: 210000 },
    { id: 'r1', paymentId: 'c1', receivedAt: '2026-12-01T09:00:00Z', amount: 100000 },
  ]
  const t = monthTime(receipts, windowsOf(tenant, [charge], receipts))
  assert.deepEqual(t, { paidAt: ['2026-12-01T09:00:00Z', '2026-12-08T09:00:00Z'], from: '2026-12-01', start: '2026-12-01', to: '2027-01-01', days: 31 })
  // Not paid yet: no dates
  assert.deepEqual(monthTime([], new Map()), { paidAt: [], from: null, start: null, to: null, days: 0 })
})

test('a tenant who has not started paying has no rental time', () => {
  assert.equal(windowsOf({ leaseStart: null, leaseEnd: null }, [], []).size, 0)
  assert.equal(instalmentsOf(null, {}, []), null)
})

test('General report: "Date of payment", "Rental time starts on" and "Rental time ends on" replace Month, Due date and Paid on', async () => {
  const { readFileSync } = await import('node:fs')
  const src = readFileSync(new URL('../src/views/landlord/ReportsView.vue', import.meta.url), 'utf8')
  for (const label of ['Date of payment', 'Rental time starts on', 'Rental time ends on']) assert.ok(src.includes(`label: '${label}'`), label)
  assert.ok(!src.includes("label: 'Month'"))
  assert.ok(!src.includes("label: 'Due date'"))
  assert.match(src, /rentWindows\(/)
  assert.match(src, /monthTime\(/)
})
