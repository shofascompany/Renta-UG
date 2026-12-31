import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { coverageParts, durationText, monthEnd, monthStart, rentCycle, shownStart, SHORTEST_MONTH } from '../src/utils/rentCycle.js'
import { rentWindows, monthTime } from '../src/utils/rentWindows.js'
import { timeLeft } from '../src/utils/format.js'

// A rent month is never shorter than 30 days: a month through February is 30 days, into March, and the months after
// run on from there. Shown, each month starts the day after the one before it ended (database/90).
const read = (f) => readFileSync(new URL(`../${f}`, import.meta.url), 'utf8')

test('paid on 10 January 2027 for 4 months: 10 Jan – 10 Feb, 11 Feb – 12 Mar, 13 Mar – 12 Apr, 13 Apr – 12 May', () => {
  assert.equal(SHORTEST_MONTH, 30)
  const parts = coverageParts({ tenant: { leaseEnd: null }, rent: 300000, amount: 4 * 300000, payDay: '2027-01-10' })
  assert.deepEqual(parts.map((p) => [p.from, p.to, p.days]), [
    ['2027-01-10', '2027-02-10', 31],
    ['2027-02-10', '2027-03-12', 30], // through February: 30 days
    ['2027-03-12', '2027-04-12', 31], // the months after run on from 12 March
    ['2027-04-12', '2027-05-12', 30],
  ])
  // shown: the first month from the day paid, each next one from the day after the one before it ended
  assert.deepEqual(parts.map((p) => shownStart(p.from, '2027-01-10')), ['2027-01-10', '2027-02-11', '2027-03-13', '2027-04-13'])
  // a leap year: one day less into March
  assert.equal(monthEnd('2028-02-10', '2028-01-10'), '2028-03-11')
  // other months stay calendar months
  assert.equal(monthEnd('2026-11-30', '2026-11-30'), '2026-12-30')
  assert.equal(monthEnd('2027-01-29', '2027-01-29'), '2027-02-28') // already 30 days
})

test('the tenant’s "This rent month": paid ahead to 12 March 2027, the month starts on 11 February (30 days)', () => {
  const c = rentCycle({ leaseStart: '2026-10-10', leaseEnd: '2027-03-12' }, '2026-12-21', Date.parse('2026-12-31T10:00:00Z'))
  assert.deepEqual([c.start, c.startsOn, c.end, c.fullDays, c.paidDays], ['2027-02-10', '2027-02-11', '2027-03-12', 30, 30])
  // their first month starts on the day it started
  const first = rentCycle({ leaseStart: '2027-01-10', leaseEnd: '2027-02-10' }, '2027-01-10', Date.parse('2027-01-20T10:00:00Z'))
  assert.deepEqual([first.start, first.startsOn], ['2027-01-10', '2027-01-10'])
  // the start of the month that ends on a day: one of the rent dates, 30 days before (through February), or a
  // month through February saved before this rule
  assert.equal(monthStart('2027-03-12', '2027-01-10'), '2027-02-10')
  assert.equal(monthStart('2027-04-12', '2027-01-10'), '2027-03-12')
  assert.equal(monthStart('2027-03-10', '2027-01-10'), '2027-02-10')
  assert.equal(monthStart('2027-02-10', '2027-01-10'), '2027-01-10')
})

test('wording: a month through February reads "1 month"', () => {
  assert.equal(durationText(30, '2027-02-10'), '1 month')
  assert.equal(durationText(28, '2027-02-10'), '28 days')
  assert.equal(durationText(61, '2027-01-10'), '2 months')
  assert.equal(timeLeft(30, '2027-03-12'), '1 month left')
  assert.equal(timeLeft(71, '2027-03-12'), '2 months, 10 days left')
})

test('receipts and pages: the month through February shows 11 Feb – 12 Mar 2027', () => {
  const tenant = { leaseStart: '2027-01-10', leaseEnd: '2027-03-12' }
  const charges = [
    { id: 'c1', amount: 400000, amountPaid: 400000, period: '2027-01', monthDays: 31 },
    { id: 'c2', amount: 400000, amountPaid: 400000, period: '2027-02', monthDays: 30 },
  ]
  const receipts = [
    { id: 'r1', paymentId: 'c1', receivedAt: '2027-01-10T09:00:00Z', amount: 400000 },
    { id: 'r2', paymentId: 'c2', receivedAt: '2027-02-09T09:00:00Z', amount: 400000 },
  ]
  const ws = rentWindows(tenant, receipts, (id) => charges.find((c) => c.id === id), (id) => receipts.filter((r) => r.paymentId === id))
  assert.deepEqual(ws.get('r1'), { from: '2027-01-10', start: '2027-01-10', to: '2027-02-10', days: 31, len: 31, first: true })
  assert.deepEqual(ws.get('r2'), { from: '2027-02-10', start: '2027-02-11', to: '2027-03-12', days: 30, len: 30, first: false })
  assert.deepEqual(monthTime([receipts[1]], ws), { paidAt: ['2027-02-09T09:00:00Z'], from: '2027-02-10', start: '2027-02-11', to: '2027-03-12', days: 30 })
  // where the dates are shown, the day it starts is the shown one
  assert.match(read('src/views/landlord/TenantView.vue'), /\{\{ formatDate\(card\.startsOn\) \}\}/)
  assert.match(read('src/views/landlord/ReportsView.vue'), /label: 'Rental time starts on', value: \(p\) => \(timeOf\(p\)\.start \? fullDate\(timeOf\(p\)\.start, true\) : ''\)/)
  assert.match(read('src/views/landlord/PaymentDetailView.vue'), /Rental time starts on<\/dt><dd class="font-medium text-slate-900">\{\{ formatDate\(monthSpan\.start\) \}\}/)
  assert.match(read('src/lib/receiptImage.js'), /dayRange\(w\.start \?\? w\.from, w\.to\)/)
  // days paid late: from the day after the rent ended ("1 Jan – 5 Jan 2027" for 5 days after 31 Dec)
  assert.match(read('src/composables/useReceiptDownload.js'), /return \{ days, from: isoDay\(addDays\(ended, 1\)\), to: isoDay\(addDays\(ended, days\)\) \}/)
})

test('database/90: the month function is never less than 30 days, and every tenant is counted again once', () => {
  const sql = read('database/90_february_month_30_days.sql')
  assert.match(sql, /create or replace function public\.rent_month_end\(p_start date, p_anchor date\) returns date/)
  assert.match(sql, /select greatest\(\s*case[\s\S]*?end,\s*p_start \+ 30\);/)
  assert.match(sql, /if exists \(select 1 from public\.renta_once where name = 'rent_month_30_days'\) then\s+return;/)
  assert.match(sql, /insert into public\.renta_once \(name\) values \('rent_month_30_days'\) on conflict \(name\) do nothing;/)
  assert.match(sql, /v_len := public\.rent_month_end\(v_cur, v_anchor\) - v_cur;/)
  assert.match(sql, /where x\.property_id is not null and x\.lease_end is not null/) // current tenants only
  assert.match(sql, /revoke execute on function public\.rent_month_end\(date, date\) from public, anon;/)
  // in both bundles, after 89 (whose calendar function it replaces)
  for (const f of ['database/update_existing.sql', 'database/setup_all.sql']) {
    const b = read(f)
    assert.ok(b.indexOf('90_february_month_30_days.sql ──') > b.indexOf('89_rent_calendar_months.sql ──'), f)
    assert.ok(b.indexOf('89_rent_calendar_months.sql ──') > 0, f)
  }
})

test('Help: landlords are told the rule; tenants are still only told "a month"', () => {
  const help = read('src/views/settings/HelpView.vue')
  const landlord = help.slice(0, help.indexOf('const tenantTopics'))
  assert.match(landlord, /A month is never shorter than 30 days: a month through February is 30 days and runs into March \(from 10 February to 12 March\)/)
  assert.match(landlord, /after a month that ends on 10 February, the next starts on 11 February/)
  const tenant = help.slice(help.indexOf('const tenantTopics'), help.indexOf('const commonTopics'))
  assert.doesNotMatch(tenant, /30 days|\b31\b/)
})
