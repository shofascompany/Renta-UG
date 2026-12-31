import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { instalmentsOf, rentWindows, paymentSpans } from '../src/utils/rentWindows.js'
import { partsText } from '../src/utils/rentCycle.js'

// The tenant's page shows the CURRENT payment (money that paid two months is one payment: from the day its first month
// starts to the day its last month ends) and, below it, each payment made while days were still left (paid ahead). That
// one starts the day after the current one ends, then it is the current payment, and the tenant is told that day
// (database/91).
const read = (f) => readFileSync(new URL(`../${f}`, import.meta.url), 'utf8')
const windowsOf = (tenant, charges, receipts) =>
  rentWindows(
    tenant,
    receipts,
    (id) => charges.find((c) => c.id === id),
    (id) => receipts.filter((r) => r.paymentId === id),
  )
const month = (id, period, monthDays, amount = 400000) => ({ id, amount, amountPaid: amount, period, monthDays, monthCredited: true })
const receipt = (id, paymentId, receivedAt, createdAt, amount = 400000) => ({ id, paymentId, tenantId: 't1', receivedAt, createdAt, amount })

// First month paid on 11 December 2026; on 21 December, 2 months more (while days were still left)
const tenant = { leaseStart: '2026-12-11', leaseEnd: '2027-03-13' }
const charges = [month('c1', '2026-12', 31), month('c2', '2027-01', 31), month('c3', '2027-02', 30)]
const receipts = [
  receipt('r1', 'c1', '2026-12-11T12:00:00Z', '2026-12-11T09:30:00Z'),
  receipt('r2', 'c2', '2026-12-21T12:00:00Z', '2026-12-21T08:00:00Z'),
  receipt('r3', 'c3', '2026-12-21T12:00:00Z', '2026-12-21T08:00:00Z'),
]
const ws = windowsOf(tenant, charges, receipts)
const at = (iso) => Date.parse(iso)

test('2 months paid ahead are one payment: from the day its first month starts to the day its last month ends', () => {
  const s = paymentSpans(tenant, receipts, ws, at('2026-12-31T10:00:00Z'))
  assert.equal(s.list.length, 2)
  // the current payment: their first month (it starts on its own day)
  assert.deepEqual(
    [s.current.start, s.current.to, s.current.days, s.current.paidOn, s.current.first, s.current.late, partsText(s.current.parts)],
    ['2026-12-11', '2027-01-11', 31, '2026-12-11', true, 0, '1 month'],
  )
  // paid ahead: it starts the day after the current one ends, and ends where its last month ends (through February: 30 days)
  assert.equal(s.ahead.length, 1)
  const a = s.ahead[0]
  assert.deepEqual(
    [a.from, a.start, a.to, a.days, a.paidOn, a.late, a.total, partsText(a.parts), a.receipts.map((r) => r.id)],
    ['2027-01-11', '2027-01-12', '2027-03-13', 61, '2026-12-21', 0, 800000, '2 months', ['r2', 'r3']],
  )
})

test('the current payment stays until it ends (to the exact moment); then the payment made ahead is the current one', () => {
  // no time of day known: it ends at the end of 11 January (Kampala, 21:00 UTC)
  let s = paymentSpans(tenant, receipts, ws, at('2027-01-11T20:59:59Z'))
  assert.equal(s.current.to, '2027-01-11')
  assert.equal(s.ahead.length, 1)
  s = paymentSpans(tenant, receipts, ws, at('2027-01-11T21:00:00Z'))
  assert.deepEqual([s.current.start, s.current.to, s.ahead.length], ['2027-01-12', '2027-03-13', 0])
  // with the time of day the rent ends (14:00 in Kampala = 11:00 UTC)
  const clocked = { ...tenant, leaseClock: '14:00:00' }
  assert.equal(paymentSpans(clocked, receipts, ws, at('2027-01-11T10:59:00Z')).current.to, '2027-01-11')
  assert.equal(paymentSpans(clocked, receipts, ws, at('2027-01-11T11:00:00Z')).current.to, '2027-03-13')
  // every payment ended (rent due): the last one, nothing ahead
  s = paymentSpans(tenant, receipts, ws, at('2027-03-20T10:00:00Z'))
  assert.deepEqual([s.current.to, s.ahead.length], ['2027-03-13', 0])
})

test('3 months paid on 9 December, the day before the time before it ended: 11 Dec 2026 – 12 Mar 2027', () => {
  const t = { leaseStart: '2026-10-10', leaseEnd: '2027-03-12' }
  const cs = [month('o', '2026-10', 31), month('n', '2026-11', 30), month('d', '2026-12', 31), month('j', '2027-01', 31), month('f', '2027-02', 30)]
  const rs = [
    receipt('a1', 'o', '2026-10-10T12:00:00Z', '2026-10-10T07:00:00Z'),
    receipt('a2', 'n', '2026-10-10T12:00:00Z', '2026-10-10T07:00:00Z'),
    receipt('b1', 'd', '2026-12-09T12:00:00Z', '2026-12-09T10:00:00Z'),
    receipt('b2', 'j', '2026-12-09T12:00:00Z', '2026-12-09T10:00:00Z'),
    receipt('b3', 'f', '2026-12-09T12:00:00Z', '2026-12-09T10:00:00Z'),
  ]
  const s = paymentSpans(t, rs, windowsOf(t, cs, rs), at('2026-12-31T10:00:00Z'))
  assert.deepEqual(s.list.map((x) => [x.start, x.to, x.days]), [['2026-10-10', '2026-12-10', 61], ['2026-12-11', '2027-03-12', 92]])
  assert.deepEqual([s.current.start, s.current.to, s.current.paidOn, partsText(s.current.parts), s.ahead.length], ['2026-12-11', '2027-03-12', '2026-12-09', '3 months', 0])
})

test('paid late: the days that had passed come off it (debt days), and nothing is ahead', () => {
  const t = { leaseStart: '2026-11-01', leaseEnd: '2027-01-01' }
  const cs = [month('n', '2026-11', 30), month('d', '2026-12', 31)]
  const rs = [receipt('p1', 'n', '2026-11-01T12:00:00Z', '2026-11-01T08:00:00Z'), receipt('p2', 'd', '2026-12-05T12:00:00Z', '2026-12-05T08:00:00Z')]
  const s = paymentSpans(t, rs, windowsOf(t, cs, rs), at('2026-12-20T10:00:00Z'))
  assert.deepEqual([s.current.from, s.current.start, s.current.to, s.current.days, s.current.late], ['2026-12-01', '2026-12-02', '2027-01-01', 31, 4])
  assert.equal(s.ahead.length, 0)
  // nothing paid yet: no payment
  assert.deepEqual(paymentSpans({ leaseEnd: null }, [], new Map()), { list: [], current: null, ahead: [] })
})

test('two payments on the same day are counted in the order they were confirmed', () => {
  const t = { leaseStart: '2026-12-01', leaseEnd: '2027-01-01' }
  const c = { id: 'c1', amount: 310000, amountPaid: 310000, period: '2026-12', monthDays: 31, monthCredited: true }
  // listed the other way round, and the later one has the smaller id
  const rs = [receipt('a', 'c1', '2026-12-01T12:00:00Z', '2026-12-01T15:00:00Z', 210000), receipt('b', 'c1', '2026-12-01T12:00:00Z', '2026-12-01T09:00:00Z', 100000)]
  assert.deepEqual(instalmentsOf(c, t, rs).rows.map((r) => [r.id, r.days]), [['b', 10], ['a', 21]])
  const w = windowsOf(t, [c], rs)
  assert.deepEqual([w.get('b').from, w.get('b').to, w.get('a').from, w.get('a').to], ['2026-12-01', '2026-12-11', '2026-12-11', '2027-01-01'])
})

test("the tenant's page: the current payment's card, then a Paid ahead card for each payment made ahead", () => {
  const page = read('src/views/landlord/TenantView.vue')
  assert.match(page, /paymentSpans\(t\.value, rental\.receiptsByTenant\.get\(t\.value\.id\) \?\? \[\], windowsFor\(t\.value\.id\), timeNow\(\)\)/)
  assert.match(page, /\{\{ card\.ended \? 'Rent due' : 'Current payment' \}\}/)
  assert.match(page, /timeLeft\(card\.left, card\.end\)/)
  assert.match(page, /<div v-for="\(a, i\) in ahead" :key="a\.key" class="overflow-hidden rounded-2xl border border-sky-200" data-paid-ahead>/)
  assert.match(page, /\{\{ formatDate\(a\.start\) \}\}/)
  assert.match(page, /\{\{ formatDate\(a\.to\) \}\}/)
  assert.ok(page.indexOf('data-current-payment') < page.indexOf('data-paid-ahead'))
  // debt days of a payment paid late: the number saved when it was confirmed, as on its receipt
  assert.match(page, /const saved = cashRecordOf\(s, rental\.cashForTenant\(t\.value\.id\)\)\?\.debtDays \?\? 0/)
})

test('database/91: the day a payment made ahead starts, its tenant gets a notification; the confirmation says when it starts', () => {
  const sql = read('database/91_paid_ahead_start_notice.sql')
  // counted as the app does: the receipts of a month oldest first, then every receipt one after the other
  assert.match(sql, /create or replace function public\.rent_payment_times\(p_tenant uuid\)/)
  assert.match(sql, /window w as \(partition by pr\.payment_id order by pr\.received_at, pr\.created_at, pr\.id/)
  assert.match(sql, /when rc\.total >= rc\.rent or \(rc\.month_credited and rc\.credited = 0 and rc\.total \* 10 >= rc\.rent \* 6\) then rc\.len/)
  assert.match(sql, /sum\(b\.got\) over \(order by b\.received_at, b\.created_at, b\.period, b\.id rows between unbounded preceding and current row\)/)
  assert.match(sql, /group by x\.created_at, x\.received_at;/)
  // the notice: in the daytime, once, only a payment made ahead, on the day it starts
  assert.match(sql, /create or replace function public\.send_payment_start_notices\(\) returns integer/)
  assert.match(sql, /if v_hour < 8 or v_hour >= 20 then return 0; end if;/)
  assert.match(sql, /where p\.from_day \+ 1 = v_today/)
  assert.match(sql, /and p\.from_day is distinct from t\.lease_start/)
  assert.match(sql, /and \(p\.received_at at time zone 'Africa\/Kampala'\)::date <= p\.from_day/)
  assert.match(sql, /'payment_started:' \|\| t\.id::text \|\| ':' \|\| v_day\)\s+on conflict \(dedupe_key\) do nothing;/)
  assert.match(sql, /format\('Your new rent payment has started today, %s, and runs to %s%s\. You paid it on %s\.%s',/)
  assert.match(sql, /perform cron\.schedule\('renta-payment-start-notices', '40 \* \* \* \*', 'select public\.send_payment_start_notices\(\)'\);/)
  assert.match(sql, /revoke execute on function public\.rent_payment_times\(uuid\) from public, anon, authenticated;/)
  assert.match(sql, /revoke execute on function public\.send_payment_start_notices\(\) from public, anon, authenticated;/)
  // the confirmation: a payment made while days are still left says when it starts and ends
  assert.match(sql, /v_later := v_old_end is not null and v_new_end > v_old_end and v_debt = 0 and c\.paid_on <= v_old_end;/)
  assert.match(sql, /format\(' This payment starts on %s, when your current one ends, and runs to %s\.%s',\s+to_char\(v_old_end \+ 1, 'FMDD Mon YYYY'\), to_char\(v_new_end, 'FMDD Mon YYYY'\)/)
  assert.match(sql, /else format\(' Your rent now runs to %s\.', to_char\(v_new_end, 'FMDD Mon YYYY'\)\) end,/)
  // tenants are told "a month", never how many days
  const told = sql.match(/format\('[^']*'/g).join('\n')
  assert.doesNotMatch(told, /30 days|31 days/)
  // in both bundles, after 90
  for (const f of ['database/update_existing.sql', 'database/setup_all.sql']) {
    const b = read(f)
    assert.ok(b.indexOf('91_paid_ahead_start_notice.sql ──') > b.indexOf('90_february_month_30_days.sql ──'), f)
    assert.ok(b.indexOf('90_february_month_30_days.sql ──') > 0, f)
  }
})

test('Help: landlords and tenants are told when a payment made ahead starts', () => {
  const help = read('src/views/settings/HelpView.vue')
  const landlord = help.slice(0, help.indexOf('const tenantTopics'))
  assert.match(landlord, /A payment made while days are still left shows below it as Paid ahead: it starts the day after the current one ends/)
  const tenant = help.slice(help.indexOf('const tenantTopics'), help.indexOf('const commonTopics'))
  assert.match(tenant, /If you pay while you still have days left, your new payment starts the day after your current one ends\. You get a notification the day it starts\./)
  assert.doesNotMatch(tenant, /30 days|\b31\b/)
})
