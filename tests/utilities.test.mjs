import test from 'node:test'
import assert from 'node:assert/strict'
import {
  addMonths, monthsBetween, monthsText, monthCount, utilityApplies, payersText, firstDayFor, utilityState, takeDays, mostToPay,
  utilityMethodText, utilityReceiptMethod, kampalaMonth, fullDate, monthStart, monthEnd, periodRuns, periodDates,
  monthEndText, monthStartText, showsMethod, utilityPaidWith, utilityPaymentLink, FREQUENCIES, frequencyOf, perText,
  minUtilityAmount, daysFor, amountForDays, durationText, rangesOf, rangesText, coverText, paymentDays, paymentDuration,
  addDays, daysBetween, dayAfter, lastDayToPay,
} from '../src/utils/utilityMonths.js'

// Utilities (database/79): how often, what an amount pays for, and the days owed, paid and waiting, worked out as the
// database does

const DEC_11 = Date.UTC(2026, 11, 11, 9) // 11 December 2026, morning in Kampala
const water = { id: 'w', name: 'Water', amount: 30000, frequency: 'monthly', rentalIds: [], propertyIds: [], active: true, startsOn: '2026-10-01' }
const john = { id: 't1', leaseStart: '2026-07-01', createdAt: '2026-07-01T08:00:00Z' }
const pay = (covers, status = 'confirmed') => ({ covers, periods: [], status }) // covers: 'YYYY-MM-DD/YYYY-MM-DD'
const old = (periods, status = 'confirmed') => ({ periods, status }) // made before days were counted: whole months

test('months: add, count between, and read out', () => {
  assert.equal(addMonths('2026-11', 2), '2027-01')
  assert.equal(addMonths('2027-01', -1), '2026-12')
  assert.deepEqual(monthsBetween('2026-11', '2027-02'), ['2026-11', '2026-12', '2027-01', '2027-02'])
  assert.deepEqual(monthsBetween('2027-02', '2026-11'), [])
  assert.equal(monthsText(['2026-12']), 'December 2026')
  assert.equal(monthsText(['2026-12', '2026-11', '2027-01']), 'Nov 2026 – Jan 2027')
  assert.equal(monthsText(['2026-10', '2026-12']), 'Oct 2026, Dec 2026')
  assert.equal(monthsText([]), '—')
  assert.equal(monthCount(1), '1 month')
  assert.equal(monthCount(3), '3 months')
})

test('the month is Kampala time: 31 December 22:00 UTC is already January there', () => {
  assert.equal(kampalaMonth(Date.UTC(2026, 11, 31, 22)), '2027-01')
  assert.equal(kampalaMonth(Date.UTC(2026, 11, 31, 20)), '2026-12')
})

test('who pays: nothing chosen = every tenant, else the chosen rentals and houses', () => {
  const room = { id: 'p1', rentalId: 'r1' }
  const house = { id: 'p9', rentalId: null }
  assert.ok(utilityApplies(water, room))
  assert.ok(utilityApplies({ ...water, rentalIds: ['r1'] }, room))
  assert.ok(!utilityApplies({ ...water, rentalIds: ['r1'] }, house))
  assert.ok(utilityApplies({ ...water, propertyIds: ['p9'] }, house))
  assert.ok(!utilityApplies({ ...water, propertyIds: ['p9'] }, room))
  const names = { rentalName: (id) => ({ r1: 'Kira Heights' })[id], placeName: (id) => ({ p9: 'Ntinda House', p8: 'Room 4', p7: 'Room 5' })[id] }
  assert.equal(payersText(water, names), 'Every tenant')
  assert.equal(payersText({ ...water, rentalIds: ['r1'], propertyIds: ['p9'] }, names), 'Kira Heights, Ntinda House')
  assert.equal(payersText({ ...water, rentalIds: ['r1'], propertyIds: ['p9', 'p8', 'p7'] }, names), 'Kira Heights, Ntinda House and 2 more')
})

test('how often: every day, week, month (31 days), 3 months, 6 months or year (12 months, 372 days)', () => {
  assert.deepEqual(FREQUENCIES.map((f) => [f.value, f.days]), [['daily', 1], ['weekly', 7], ['monthly', 31], ['quarterly', 93], ['half_yearly', 186], ['yearly', 372]])
  assert.equal(frequencyOf({}).value, 'monthly') // none saved yet = every month
  assert.equal(frequencyOf({ frequency: 'nonsense' }).value, 'monthly')
  assert.equal(perText({ frequency: 'weekly' }), 'a week')
  assert.equal(perText({ frequency: 'quarterly' }), 'every 3 months')
  assert.equal(perText(water), 'a month')
  // At least UGX 100, and at least UGX 1 a day (as public.save_utility)
  assert.equal(minUtilityAmount('monthly'), 100)
  assert.equal(minUtilityAmount('half_yearly'), 186)
  assert.equal(minUtilityAmount('yearly'), 372)
})

test('an amount pays for whole days: what is less than a day does not add one', () => {
  assert.equal(daysFor(water, 30000), 31) // one month
  assert.equal(daysFor(water, 45000), 46)
  assert.equal(daysFor(water, 45500), 47)
  assert.equal(amountForDays(water, 31), 30000)
  assert.equal(amountForDays(water, 45), 43549) // rounded up to the shilling
  assert.equal(daysFor(water, 967), 0) // less than a day
  assert.equal(amountForDays(water, 1), 968)
  const weekly = { amount: 7000, frequency: 'weekly' }
  assert.equal(daysFor(weekly, 10500), 10)
  assert.equal(durationText(10, weekly), '1 week 3 days')
  const daily = { amount: 1500, frequency: 'daily' }
  assert.equal(daysFor(daily, 4000), 2)
  assert.equal(amountForDays(daily, 3), 4500)
  // An amount for N days always pays for N days, whatever the price
  for (const u of [water, weekly, daily, { amount: 100000, frequency: 'quarterly' }, { amount: 372, frequency: 'yearly' }, { amount: 777, frequency: 'monthly' }]) {
    for (const n of [1, 2, 7, 29, 30, 31, 45, 89, 93, 186, 365, 372]) assert.equal(daysFor(u, amountForDays(u, n)), n, `${u.frequency} ${u.amount} ${n}`)
  }
})

test('how long, in words, by how often it is paid', () => {
  assert.equal(durationText(45, water), '1 month 14 days')
  assert.equal(durationText(31, water), '1 month')
  assert.equal(durationText(30, water), '30 days')
  assert.equal(durationText(372, water), '12 months')
  assert.equal(durationText(1, water), '1 day')
  assert.equal(durationText(0, water), '0 days')
  assert.equal(durationText(17, { frequency: 'daily' }), '17 days')
  assert.equal(durationText(14, { frequency: 'weekly' }), '2 weeks')
  assert.equal(durationText(93, { frequency: 'quarterly' }), '3 months')
  assert.equal(durationText(186, { frequency: 'half_yearly' }), '6 months')
  assert.equal(durationText(372, { frequency: 'yearly' }), '1 year')
  assert.equal(durationText(420, { frequency: 'yearly' }), '1 year 1 month 17 days')
})

test('days: add, count, and the days a payment pays for in full', () => {
  assert.equal(addDays('2026-12-31', 1), '2027-01-01')
  assert.equal(addDays('2028-02-28', 1), '2028-02-29') // leap year
  assert.equal(addDays('2026-03-01', -1), '2026-02-28')
  assert.equal(daysBetween('2026-12-01', '2026-12-30'), 30)
  assert.equal(lastDayToPay(DEC_11), '2027-12-18') // a year (12 months, 372 days) from today
  // Like rent: from the first day to the day after the last day paid
  assert.equal(dayAfter('2027-01-31'), '2027-02-01')
  assert.equal(dayAfter(null), null)
  assert.equal(rangesText([{ from: '2026-12-01', to: '2027-01-14' }]), '1 December 2026 – 15 January 2027')
  assert.equal(rangesText([{ from: '2026-12-13', to: '2026-12-13' }]), '13 December 2026 – 14 December 2026') // one day
  assert.equal(rangesText([{ from: '2026-10-31', to: '2026-11-30' }, { from: '2026-12-31', to: '2027-01-13' }]), '31 Oct 2026 – 1 Dec 2026, 31 Dec 2026 – 14 Jan 2027')
  assert.equal(rangesText([{ from: '2026-12-01', to: '2026-12-31' }], true), '1 Dec 2026 – 1 Jan 2027')
  assert.equal(rangesText([]), '—')
  const p = { covers: ['2026-12-01/2027-01-14'], days: 45, periods: ['2026-12', '2027-01'] }
  assert.deepEqual(rangesOf(p), [{ from: '2026-12-01', to: '2027-01-14' }])
  assert.equal(coverText(p), '1 December 2026 – 15 January 2027')
  assert.equal(paymentDays(p), 45)
  assert.equal(paymentDuration(p, water), '1 month 14 days')
  // Made before days were counted: its whole calendar months
  const before = { covers: [], periods: ['2026-11', '2026-12'] }
  assert.equal(coverText(before), '1 November 2026 – 1 January 2027')
  assert.equal(paymentDays(before), 61)
  assert.equal(paymentDuration(before, water), '2 months')
})

test('the first day owed is the later of: the day it started, the day the tenant moved in', () => {
  assert.equal(firstDayFor(water, john), '2026-10-01')
  assert.equal(firstDayFor(water, { ...john, leaseStart: '2026-11-20' }), '2026-11-20')
  assert.equal(firstDayFor(water, { leaseStart: null, createdAt: '2026-11-30T22:30:00Z' }), '2026-12-01') // 1 Dec in Kampala
})

test('where a tenant stands: nothing paid = every period up to the one running today', () => {
  const s = utilityState(water, john, [], DEC_11)
  assert.equal(s.now, 'due')
  assert.equal(s.today, '2026-12-11')
  // 1 Oct, 1 Nov and 2 Dec start a month (31 days) each: the third runs to 1 January
  assert.deepEqual(s.owed, [{ from: '2026-10-01', to: '2027-01-01' }])
  assert.equal(s.owedDays, 93)
  assert.equal(s.owedAmount, 90000) // 3 months
  assert.equal(s.upTo, null)
})

test('where a tenant stands: when the days paid run out, one more period is owed from that day', () => {
  const s = utilityState(water, john, [pay(['2026-10-01/2026-11-14'])], DEC_11) // 45 days paid
  assert.equal(s.now, 'due')
  assert.equal(s.upTo, '2026-11-14')
  assert.deepEqual(s.owed, [{ from: '2026-11-15', to: '2026-12-15' }])
  assert.equal(s.owedAmount, 30000)
  // Paying exactly that pays exactly those days
  const t = takeDays(water, john, [pay(['2026-10-01/2026-11-14'])], daysFor(water, s.owedAmount), DEC_11)
  assert.deepEqual(t.ranges, s.owed)
  assert.equal(t.tooFar, false)

  // Every week: periods of 7 days
  const weekly = { ...water, amount: 7000, frequency: 'weekly', startsOn: '2026-12-01' }
  const w = utilityState(weekly, john, [], DEC_11)
  assert.deepEqual(w.owed, [{ from: '2026-12-01', to: '2026-12-14' }])
  assert.equal(w.owedAmount, 14000)
})

test('where a tenant stands: paid, waiting, a turned-down payment, ahead, later and paused', () => {
  // Paid today (whole months, made before days were counted): nothing owed, paid up to the end of January
  const all = utilityState(water, john, [old(['2026-10', '2026-11', '2026-12', '2027-01'])], DEC_11)
  assert.equal(all.now, 'paid')
  assert.deepEqual(all.owed, [])
  assert.equal(all.upTo, '2027-01-31')
  assert.equal(all.ahead, 51) // 12 December 2026 – 31 January 2027

  // A turned-down payment pays nothing: its days are owed. Waiting days are not owed.
  const s = utilityState(water, john, [pay(['2026-10-01/2026-10-30']), pay(['2026-12-01/2026-12-30'], 'pending'), pay(['2026-10-31/2026-11-29'], 'rejected')], DEC_11)
  assert.equal(s.now, 'waiting')
  assert.deepEqual(s.owed, [{ from: '2026-10-31', to: '2026-11-30' }])
  assert.equal(s.owedAmount, 30000) // 31 days: one month
  assert.deepEqual(s.waiting, [{ from: '2026-12-01', to: '2026-12-30' }])
  assert.equal(s.upTo, '2026-10-30')

  assert.equal(utilityState(water, { ...john, leaseStart: '2027-01-05' }, [], DEC_11).now, 'later')
  assert.equal(utilityState(water, { ...john, leaseStart: '2027-01-05' }, [], DEC_11).owedAmount, 0)
  const off = utilityState({ ...water, active: false }, john, [], DEC_11)
  assert.equal(off.now, 'off')
  assert.deepEqual(off.owed, [])
})

test('the next payment pays the oldest days first, skips days paid or waiting, and goes at most a year ahead', () => {
  const pays = [pay(['2026-10-01/2026-10-30']), pay(['2026-12-01/2026-12-30'], 'pending')]
  const t = takeDays(water, john, pays, 45, DEC_11)
  assert.deepEqual(t.ranges, [{ from: '2026-10-31', to: '2026-11-30' }, { from: '2026-12-31', to: '2027-01-13' }])
  assert.equal(t.last, '2027-01-13')
  assert.equal(t.tooFar, false)
  assert.deepEqual(takeDays(water, john, pays, 0, DEC_11).ranges, [])

  const far = takeDays(water, john, [], 500, DEC_11)
  assert.equal(far.ranges[0].from, '2026-10-01')
  assert.equal(far.last, '2028-02-12')
  assert.equal(far.tooFar, true)
  // The most now: every day not paid from 1 October 2026 to 18 December 2027
  assert.deepEqual(mostToPay(water, john, [], DEC_11), { days: 444, amount: 429678 })
  assert.equal(takeDays(water, john, [], 444, DEC_11).tooFar, false)
  assert.equal(takeDays(water, john, [], 445, DEC_11).tooFar, true)
  assert.deepEqual(mostToPay(water, john, [pay(['2026-10-01/2027-12-18'])], DEC_11), { days: 0, amount: 0 })
  // a whole year's amount always fits, even paid today for a year from today
  const fresh = { ...john, leaseStart: '2026-12-11' }
  assert.equal(takeDays({ ...water, frequency: 'yearly', amount: 372000 }, fresh, [], 372, DEC_11).tooFar, false)
})

test('how a payment was made, in a list and on the receipt', () => {
  assert.equal(utilityMethodText({ method: 'mobile_money', network: 'mtn' }), 'Mobile money · MTN')
  assert.equal(utilityMethodText({ method: 'bank' }), 'Bank')
  assert.equal(utilityMethodText({ method: 'cash' }), 'Cash')
  assert.equal(utilityReceiptMethod({ method: 'mobile_money', network: 'airtel' }), 'Airtel Money')
  assert.equal(utilityReceiptMethod({ method: 'bank' }), 'Bank transfer')
})

test('how it was paid shows only for mobile money and bank: cash (and a recorded payment) shows nothing', () => {
  assert.ok(showsMethod({ method: 'mobile_money' }))
  assert.ok(showsMethod({ method: 'bank' }))
  assert.ok(!showsMethod({ method: 'cash' }))
  assert.ok(!showsMethod(null))
  assert.equal(utilityPaidWith({ method: 'mobile_money', network: 'airtel' }), 'Mobile money · Airtel')
  assert.equal(utilityPaidWith({ method: 'bank' }), 'Bank')
  assert.equal(utilityPaidWith({ method: 'cash' }), '')
})

test('dates in full, with the year: a day, a month, and the days a payment covers', () => {
  assert.equal(fullDate('2026-12-11'), '11 December 2026')
  assert.equal(fullDate('2026-12-11', true), '11 Dec 2026')
  assert.equal(fullDate('2026-12-31T22:30:00Z'), '1 January 2027') // a moment is read in Kampala time
  assert.equal(fullDate(null), '—')
  assert.equal(fullDate('not a date'), '—')
  assert.equal(monthStart('2026-12'), '2026-12-01')
  assert.equal(monthEnd('2026-12'), '2026-12-31')
  assert.equal(monthEnd('2027-02'), '2027-02-28')
  assert.equal(monthEnd('2028-02'), '2028-02-29') // leap year
  assert.equal(monthEnd('2026-11'), '2026-11-30')
  assert.equal(monthEndText('2026-12'), '31 December 2026')
  assert.equal(monthStartText('2027-01', true), '1 Jan 2027')
  assert.equal(monthEndText(null), '—')
  assert.deepEqual(periodRuns(['2027-01', '2026-12', '2026-10', '2026-12']), [
    { from: '2026-10-01', to: '2026-10-31' },
    { from: '2026-12-01', to: '2027-01-31' },
  ])
  assert.equal(periodDates(['2026-12']), '1 December 2026 – 1 January 2027')
  assert.equal(periodDates(['2026-12', '2027-01', '2027-02']), '1 December 2026 – 1 March 2027')
  assert.equal(periodDates(['2026-10', '2026-12']), '1 Oct 2026 – 1 Nov 2026, 1 Dec 2026 – 1 Jan 2027') // apart: short
  assert.equal(periodDates(['2026-12'], true), '1 Dec 2026 – 1 Jan 2027')
  assert.equal(periodDates(['2026-10', '2026-12'], false), '1 October 2026 – 1 November 2026, 1 December 2026 – 1 January 2027')
  assert.equal(periodDates([]), '—')
})

test("a payment's own page, for each side", () => {
  assert.equal(utilityPaymentLink('abc', 'tenant'), '/tenant/utilities/payment/abc')
  assert.equal(utilityPaymentLink('abc', 'landlord'), '/landlord/utilities/payment/abc')
  assert.equal(utilityPaymentLink('abc', 'superadmin'), '/admin2026/utilities/payment/abc')
  assert.deepEqual(utilityPaymentLink('abc', 'landlord', { reject: '1' }), { path: '/landlord/utilities/payment/abc', query: { reject: '1' } })
})

test('add utility: typing finds suggestions; one already added, or no match, is left out', async () => {
  const { suggestUtilities, utilityLook, UTILITY_SUGGESTIONS } = await import('../src/lib/utilities.js')
  assert.equal(suggestUtilities('').length, UTILITY_SUGGESTIONS.length)
  const wa = suggestUtilities('wa', ['Water']).map((s) => s.name)
  assert.ok(!wa.includes('Water'))
  assert.equal(wa[0], 'Waste management')
  assert.equal(suggestUtilities('elec')[0].name, 'Electricity')
  assert.equal(suggestUtilities('umeme')[0].name, 'Electricity') // a word people use for it
  assert.deepEqual(suggestUtilities('borehole pump'), []) // no dropdown: the typed name is used
  // Any name gets an icon: a known word, or the plain one
  assert.equal(utilityLook('NWSC water bill').tone, 'sky')
  assert.equal(utilityLook('Power').tone, 'amber')
  assert.equal(utilityLook('Borehole pump').tone, 'teal')
  assert.equal(utilityLook('Gas').tone, utilityLook('Cooking gas').tone) // short words match whole words only
  assert.equal(utilityLook('Vegas fund').tone, 'teal')
})

test('a utility receipt: same layout as rent, its own heading, the utility and the months it pays', async () => {
  const texts = []
  const ctx = new Proxy({}, {
    get: (_, k) => (k === 'measureText' ? (t) => ({ width: String(t).length * 11 }) : k === 'fillText' ? (t) => texts.push(String(t)) : () => {}),
    set: () => true,
  })
  globalThis.document ??= { createElement: () => ({ width: 0, height: 0, getContext: () => ctx }) }
  const { drawReceipt, receiptFileName, receiptNumber } = await import('../src/lib/receiptImage.js')
  const r = {
    kind: 'utility', id: 'abc123def456', utility: 'Water', amount: 60000, method: 'MTN Mobile Money', paidOn: '2026-12-11T09:30:00Z',
    confirmedOn: '2026-12-11', confirmedBy: 'Landlord', months: ['Nov 2026 – Dec 2026'],
    tenantName: 'Sarah Nakato', tenantPhone: '+256772123456', property: 'Room 3 · Kira Heights', landlordName: 'John Mukasa',
    window: { from: '2026-11-01', start: '2026-11-01', to: '2026-12-01', days: 30 }, late: { days: 9 }, // rent-only facts: ignored
  }
  const c = drawReceipt(r)
  assert.equal(c.width, 1600)
  assert.equal(c.height, 900)
  assert.ok(texts.includes('UTILITY PAYMENT RECEIPT'), texts.join(' | '))
  assert.ok(!texts.includes('RENT PAYMENT RECEIPT'))
  for (const t of ['Utility', 'Water', 'For', 'Nov 2026 – Dec 2026', 'Received from', 'Sarah Nakato', 'Payment method', 'MTN Mobile Money', `Receipt No. ${receiptNumber(r.id)}`]) {
    assert.ok(texts.includes(t), `missing ${t}`)
  }
  assert.ok(!texts.includes('Rent period'))
  assert.ok(!texts.some((t) => /without paying/.test(t)), 'no late-rent line')
  assert.equal(receiptFileName(r), `Sarah Nakato Water Receipt No. ${receiptNumber(r.id)}.png`)
  assert.equal(receiptFileName({ ...r, kind: undefined }), `Sarah Nakato Receipt No. ${receiptNumber(r.id)}.png`)

  // Cash (or recorded by the landlord): no "Payment method" line; the days in full, under "For · 2 months"
  texts.length = 0
  drawReceipt({ ...r, method: null, forLabel: 'For · 2 months', months: [periodDates(['2026-11', '2026-12'])] })
  assert.ok(!texts.includes('Payment method'), 'no method line for cash')
  assert.ok(!texts.includes('Cash'))
  for (const t of ['For · 2 months', '1 November 2026 – 1 January 2027', 'Date paid', '11 December 2026']) assert.ok(texts.includes(t), `missing ${t}`)

  // A month paid from 1 January (31 days): "1 January 2027 – 1 February 2027", "For · 1 month"
  texts.length = 0
  const jan = { covers: ['2027-01-01/2027-01-31'], days: 31, periods: ['2027-01'] }
  assert.equal(paymentDuration(jan, water), '1 month')
  drawReceipt({ ...r, method: null, forLabel: `For · ${paymentDuration(jan, water)}`, months: [coverText(jan)] })
  for (const t of ['For · 1 month', '1 January 2027 – 1 February 2027']) assert.ok(texts.includes(t), `missing ${t}`)

  // Too long for one line: two lines, broken after a comma
  texts.length = 0
  const apart = periodDates(['2026-02', '2026-04', '2026-06', '2026-08', '2026-10'])
  drawReceipt({ ...r, months: [apart] })
  const i = texts.indexOf('For')
  assert.ok(i >= 0)
  assert.ok(texts[i + 1].endsWith(','), texts[i + 1])
  assert.equal(`${texts[i + 1]} ${texts[i + 2]}`.replace(/…$/, ''), apart.slice(0, `${texts[i + 1]} ${texts[i + 2]}`.replace(/…$/, '').length))
  // Rent receipts keep their method line whatever it is
  texts.length = 0
  drawReceipt({ ...r, kind: undefined, method: 'Cash' })
  assert.ok(texts.includes('Payment method') && texts.includes('Cash'))
})
