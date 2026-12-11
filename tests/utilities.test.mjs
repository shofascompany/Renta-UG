import test from 'node:test'
import assert from 'node:assert/strict'
import {
  addMonths, monthsBetween, monthsText, monthCount, utilityApplies, payersText, firstMonthFor, utilityState, nextMonths,
  monthsLeftToPay, utilityMethodText, utilityReceiptMethod, kampalaMonth, fullDate, monthStart, monthEnd, periodRuns, periodDates,
  monthEndText, monthStartText, showsMethod, utilityPaidWith, utilityPaymentLink,
} from '../src/utils/utilityMonths.js'

// Utilities (database/79): months owed, paid and waiting, worked out as the database does

const DEC_11 = Date.UTC(2026, 11, 11, 9) // 11 December 2026, morning in Kampala
const water = { id: 'w', name: 'Water', amount: 30000, rentalIds: [], propertyIds: [], active: true, startsOn: '2026-10-01' }
const john = { id: 't1', leaseStart: '2026-07-01', createdAt: '2026-07-01T08:00:00Z' }
const paid = (periods, status = 'confirmed') => ({ periods, status })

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

test('the first month owed is the later of: the month it started, the month the tenant moved in', () => {
  assert.equal(firstMonthFor(water, john), '2026-10')
  assert.equal(firstMonthFor(water, { ...john, leaseStart: '2026-11-20' }), '2026-11')
  assert.equal(firstMonthFor(water, { leaseStart: null, createdAt: '2026-11-30T22:30:00Z' }), '2026-12') // 1 Dec in Kampala
})

test('where a tenant stands: paid, waiting, owed and ahead', () => {
  const s = utilityState(water, john, [paid(['2026-10']), paid(['2026-12'], 'pending'), paid(['2026-11'], 'rejected')], DEC_11)
  assert.equal(s.month, '2026-12')
  assert.deepEqual(s.owed, ['2026-11']) // a turned-down payment pays nothing
  assert.equal(s.thisMonth, 'waiting')

  const all = utilityState(water, john, [paid(['2026-10', '2026-11', '2026-12', '2027-01'])], DEC_11)
  assert.equal(all.thisMonth, 'paid')
  assert.deepEqual(all.owed, [])
  assert.equal(all.ahead, 1)

  assert.equal(utilityState(water, john, [], DEC_11).thisMonth, 'due')
  assert.deepEqual(utilityState(water, john, [], DEC_11).owed, ['2026-10', '2026-11', '2026-12'])
  assert.equal(utilityState(water, { ...john, leaseStart: '2027-01-05' }, [], DEC_11).thisMonth, 'later')
  const off = utilityState({ ...water, active: false }, john, [], DEC_11)
  assert.equal(off.thisMonth, 'off')
  assert.deepEqual(off.owed, [])
})

test('the next payment pays the oldest months first, skips months waiting, and goes at most 12 months ahead', () => {
  const pays = [paid(['2026-10']), paid(['2026-11'], 'pending')]
  assert.deepEqual(nextMonths(water, john, pays, 3, DEC_11), ['2026-12', '2027-01', '2027-02'])
  const far = nextMonths(water, john, [], 40, DEC_11)
  assert.equal(far[0], '2026-10')
  assert.equal(far.at(-1), '2027-12') // 12 months after December 2026
  assert.equal(monthsLeftToPay(water, john, [], DEC_11), 12)
  const prepaid = [paid(monthsBetween('2026-10', '2027-10'))]
  assert.deepEqual(nextMonths(water, john, prepaid, 5, DEC_11), ['2027-11', '2027-12'])
  assert.equal(monthsLeftToPay(water, john, prepaid, DEC_11), 2)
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
  assert.equal(periodDates(['2026-12']), '1 December 2026 – 31 December 2026')
  assert.equal(periodDates(['2026-12', '2027-01', '2027-02']), '1 December 2026 – 28 February 2027')
  assert.equal(periodDates(['2026-10', '2026-12']), '1 Oct 2026 – 31 Oct 2026, 1 Dec 2026 – 31 Dec 2026') // apart: short
  assert.equal(periodDates(['2026-12'], true), '1 Dec 2026 – 31 Dec 2026')
  assert.equal(periodDates(['2026-10', '2026-12'], false), '1 October 2026 – 31 October 2026, 1 December 2026 – 31 December 2026')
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
  for (const t of ['For · 2 months', '1 November 2026 – 31 December 2026', 'Date paid', '11 December 2026']) assert.ok(texts.includes(t), `missing ${t}`)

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
