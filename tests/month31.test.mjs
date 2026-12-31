import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { monthEnd, plusMonths, coverage, rentCycle } from '../src/utils/rentCycle.js'
import { FREQUENCIES, lastDayToPay } from '../src/utils/utilityMonths.js'

// Rent: a month runs to the same date of the next month (database/82, and again with database/89: 30 November →
// 30 December). Utilities and subscriptions: a month is 31 days (database/85). Tenants only ever read "a month".
const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8')
const sql = read('../database/85_month_31_days.sql')
const cal = read('../database/89_rent_calendar_months.sql')
const update = read('../database/update_existing.sql')
const setup = read('../database/setup_all.sql')
const at = (file, name) => file.indexOf(`── ${name} ──`)

test('85 and then 89 are in both bundles; 89 has the last word on the rent month functions', () => {
  for (const file of [update, setup]) {
    const a85 = at(file, '85_month_31_days.sql')
    const a89 = at(file, '89_rent_calendar_months.sql')
    for (const older of ['61_exact_time.sql', '68_bank_preferred_30day.sql', '79_utilities.sql', '82_calendar_rent_months.sql', '84_utility_reminders.sql']) {
      assert.ok(at(file, older) > 0 && a85 > at(file, older), `85 after ${older}`)
    }
    assert.ok(a89 > a85, '89 after 85')
    for (const fn of ['edit_receipt(', 'utility_days(', 'utility_take_days(', 'utility_covers_text(', 'subscription_days(',
      'admin_confirm_subscription_payment(', 'admin_record_subscription_cash(']) {
      assert.ok(file.lastIndexOf(`create or replace function public.${fn}`) > a85, `${fn} is last defined by 85`)
    }
    for (const fn of ['rent_months_between(', 'rent_on_anchor(', 'rent_month_end(']) {
      assert.ok(file.lastIndexOf(`create or replace function public.${fn}`) > a89, `${fn} is last defined by 89`)
    }
    assert.equal(file.indexOf('89_rent_31_days'), -1, 'the 31-day rent change is gone')
  }
})

test('the database: rent months are calendar months again, utilities and subscriptions 31 days', () => {
  // rent (89): the same date of the next month, kept within the month (31 January → 28 February → 31 March)
  assert.match(cal, /function public\.rent_month_end\(p_start date, p_anchor date\)[\s\S]*?make_interval\(months => public\.rent_months_between\(p_anchor, p_start\) \+ 1\)/)
  assert.match(cal, /else \(p_start \+ interval '1 month'\)::date/)
  assert.doesNotMatch(cal, /\+ 31\b|\/ 31\b|% 31\b/)
  // every current tenant's dates counted again, once, inside a guarded block; former tenants keep theirs
  assert.match(cal, /if exists \(select 1 from public\.renta_once where name = 'rent_calendar_months'\) then\s+return;/)
  assert.match(cal, /insert into public\.renta_once \(name\) values \('rent_calendar_months'\)/)
  assert.match(cal, /where x\.property_id is not null and x\.lease_end is not null/)
  assert.doesNotMatch(cal, /^(update|delete from|insert into) /m)
  assert.doesNotMatch(cal, /amount_paid =|status =|lease_start =/) // no amount, status or start changes
  // utilities and subscriptions (85): 31 days a month, 12 months a year
  assert.match(sql, /when 'quarterly' then 93\s+when 'half_yearly' then 186 when 'yearly' then 372 else 31 end;/)
  assert.match(sql, /select 31 \* greatest\(coalesce\(p_months, 1\), 1\);/)
  assert.match(sql, /if v_end > public\.kampala_today\(\) \+ 372 then/) // a whole year's amount always fits
  // a corrected first payment date moves the paid time by the same days; its month's length comes from rent_month_end
  assert.match(sql, /v_end := v_end \+ \(v_new_day - v_old_day\);/)
  assert.match(sql, /else public\.rent_month_end\(v_from, v_anchor\) - v_from end\);/)
  // utility days read like rent: up to the day after the last day paid ("1 January 2027 – 1 February 2027")
  assert.match(sql, /' – ' \|\| to_char\(split_part\(c, '\/', 2\)::date \+ 1, 'FMDD FMMonth YYYY'\)/)
  assert.match(sql, /if exists \(select 1 from public\.renta_once where name = 'utility_31_days'\) then\s+return;/)
  assert.equal((sql.match(/^\s+update public\.utility_payments x$/gm) ?? []).length, 1)
  assert.doesNotMatch(sql, /\(%s days\)/)
})

test('the app counts rent the same: paid on 30 November for a month, it ends on 30 December', () => {
  assert.equal(monthEnd('2026-11-30', '2026-11-30'), '2026-12-30')
  assert.equal(monthEnd('2027-01-01', '2027-01-01'), '2027-02-01')
  assert.equal(monthEnd('2027-02-01', '2027-02-01'), '2027-03-03') // through February: 30 days (database/90)
  assert.equal(monthEnd('2027-01-31', '2027-01-31'), '2027-03-02')
  assert.equal(monthEnd('2027-03-31', '2027-03-31'), '2027-04-30')
  assert.equal(monthEnd('2027-04-30', '2027-03-31'), '2027-05-31') // back on the 31st
  assert.equal(plusMonths('2026-12-01', 6), '2027-06-01')
  const first = coverage({ tenant: { leaseEnd: null }, rent: 400000, amount: 400000, payDay: '2026-11-30' })
  assert.equal(first.end, '2026-12-30')
  assert.equal(rentCycle({ leaseStart: '2026-11-30', leaseEnd: '2026-12-30' }).start, '2026-11-30')
  // utilities and subscriptions: 31 days a month
  assert.deepEqual(FREQUENCIES.map((f) => f.days), [1, 7, 31, 93, 186, 372])
  assert.equal(lastDayToPay(Date.UTC(2026, 11, 11, 9)), '2027-12-18')
  for (const f of ['src/views/landlord/SubscriptionView.vue', 'src/components/super/CashSubscriptionModal.vue']) {
    assert.doesNotMatch(read(`../${f}`), /\b(30|360) \*|\? 360 : 30|360 days|30 days\)/, f)
  }
  for (const f of ['src/utils/rentCycle.js', 'src/utils/format.js', 'src/lib/receiptImage.js']) {
    assert.doesNotMatch(read(`../${f}`), /MONTH_DAYS = 31|\* 31\b|[\w)] \/ 31\b/, f)
  }
})

test('tenants are never told how many days a month is', () => {
  const help = read('../src/views/settings/HelpView.vue')
  const tenantHelp = help.slice(help.indexOf('const tenantTopics'), help.indexOf('const commonTopics'))
  assert.ok(tenantHelp.length > 100)
  assert.doesNotMatch(tenantHelp, /\b31\b|30 days|days long/)
  const pay = read('../src/views/tenant/PaymentsView.vue')
  assert.doesNotMatch(pay, /of \{\{ plan\.len \}\} days/)
  assert.match(pay, /coveredText\(plan\.days, plan\.len\)/)
  assert.doesNotMatch(read('../src/lib/receiptImage.js'), /of \$\{inst\.len/)
})
