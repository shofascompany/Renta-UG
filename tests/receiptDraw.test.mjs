import test from 'node:test'
import assert from 'node:assert/strict'

// A stand-in canvas that records what is drawn, so the receipt layout can be checked without a browser
function fakeCanvas() {
  const texts = []
  const ctx = new Proxy({}, {
    get: (_, k) => (k === 'measureText' ? (t) => ({ width: String(t).length * 11 }) : k === 'fillText' ? (t) => texts.push(String(t)) : () => {}),
    set: () => true,
  })
  return { width: 0, height: 0, getContext: () => ctx, texts }
}
globalThis.document = { createElement: () => fakeCanvas() }
const { drawReceipt, rentalTime, receiptNumber, coveredText } = await import('../src/lib/receiptImage.js')

const base = {
  id: 'abc123def456', amount: 500000, method: 'Cash', paidOn: '2026-11-03T09:30:00Z', confirmedOn: '2026-11-03', confirmedBy: 'Landlord', months: ['November 2026'],
  tenantName: 'Sarah Nakato', tenantPhone: '+256772123456', property: 'Room 3 · Kira Rentals', landlordName: 'John Mukasa',
}

test('the receipt keeps its original layout: 1600 wide, same facts', () => {
  const c = drawReceipt(base)
  assert.equal(c.width, 1600)
  assert.equal(c.height, 900)
  for (const label of ['Received from', 'Tenant phone', 'Property', 'Paid to (landlord)', 'Rent period', 'Payment method', 'Date paid', 'Confirmed on', 'Confirmed by']) {
    assert.ok(c.texts.includes(label), `missing ${label}`)
  }
  assert.ok(c.texts.includes(`Receipt No. ${receiptNumber(base.id)}`))
})

test('the receipt has no "Details" part', () => {
  const c = drawReceipt({ ...base, details: 'Ref 4455' })
  assert.ok(!c.texts.includes('Details'))
  assert.ok(!c.texts.includes('Ref 4455'))
})

test('without rental-time information "Rent period" is the rent month, as before', () => {
  assert.ok(drawReceipt(base).texts.includes('November 2026'))
})

// A month runs to the same date of the next month (database/82 and 89); windows carry the month's length (parts)
const month = (days) => [{ days, len: days }]

test('"Rent period": the first payment starts on its own day and lasts a month', () => {
  const c = drawReceipt({ ...base, window: { from: '2026-11-03', start: '2026-11-03', to: '2026-12-03', days: 30, parts: month(30), first: true } })
  assert.ok(c.texts.includes('3 Nov – 3 Dec 2026 · 1 month'), c.texts.join(' | '))
})

test('"Rent period": paid on 30 November for a month, it ends on 30 December', () => {
  const c = drawReceipt({ ...base, window: { from: '2026-11-30', start: '2026-11-30', to: '2026-12-30', days: 30, parts: month(30), first: true } })
  assert.ok(c.texts.includes('30 Nov – 30 Dec 2026 · 1 month'), c.texts.join(' | '))
})

test('"Rent period": a top-up made while days were left starts on the day the time before it ends', () => {
  // Paid on 20 Dec while the rent still ran to 1 Jan: it pays 1 Jan – 1 Feb, whatever day it was paid on
  const c = drawReceipt({ ...base, paidOn: '2026-12-20T10:00:00Z', window: { from: '2027-01-01', start: '2027-01-01', to: '2027-02-01', days: 31, parts: month(31) } })
  assert.ok(c.texts.includes('1 Jan – 1 Feb 2027 · 1 month'), c.texts.join(' | '))
  assert.ok(!c.texts.some((t) => /without paying/.test(t)), 'not late')
})

test('across two years both dates show their year', () => {
  const c = drawReceipt({ ...base, window: { from: '2026-12-15', start: '2026-12-15', to: '2027-01-15', days: 31, parts: month(31) } })
  assert.ok(c.texts.includes('15 Dec 2026 – 15 Jan 2027 · 1 month'), c.texts.join(' | '))
})

test('February is a month too: 1 Feb – 1 Mar', () => {
  const c = drawReceipt({ ...base, window: { from: '2027-02-01', start: '2027-02-01', to: '2027-03-01', days: 28, parts: month(28) } })
  assert.ok(c.texts.includes('1 Feb – 1 Mar 2027 · 1 month'), c.texts.join(' | '))
})

test('a late payment shows the days the tenant stayed without paying', () => {
  const c = drawReceipt({
    ...base,
    paidOn: '2027-01-05T10:00:00Z',
    window: { from: '2026-12-31', start: '2026-12-31', to: '2027-01-31', days: 31, parts: month(31) },
    late: { days: 5, from: '2026-12-31', to: '2027-01-05' },
  })
  assert.ok(c.texts.includes('Paid late · includes 5 days without paying'))
  assert.ok(c.texts.includes('Paid late: days without paying'))
  assert.ok(c.texts.includes('5 days · 31 Dec 2026 – 5 Jan 2027'))
  assert.equal(c.height, 900) // the extra line fits the same size
})

test('rental time reads as days or months', () => {
  // with the rent months it gave time to: a month given all its days is 1 month, 28 to 31 days
  assert.equal(rentalTime(30, month(30)), '1 month')
  assert.equal(rentalTime(31, month(31)), '1 month')
  assert.equal(rentalTime(28, month(28)), '1 month')
  assert.equal(rentalTime(30, [{ days: 30, len: 31 }]), '30 days')
  assert.equal(rentalTime(59, [...month(31), ...month(28)]), '2 months')
  // without them (older payments): 30 days a month, as before
  assert.equal(rentalTime(30), '1 month')
  assert.equal(rentalTime(60), '2 months')
  assert.equal(rentalTime(45), '1 month 15 days')
  assert.equal(rentalTime(12), '12 days')
  assert.equal(rentalTime(1), '1 day')
  assert.equal(rentalTime(0), '—')
})

test('a part-paid month adds the payments table below, as before', () => {
  const c = drawReceipt({
    ...base,
    instalments: { period: 'November 2026', rent: 500000, paid: 300000, balance: 200000, days: 18, len: 31, current: 'x2',
      rows: [{ id: 'x1', n: 1, at: '2026-11-03T08:00:00Z', method: 'Cash', amount: 100000, days: 6 }, { id: 'x2', n: 2, at: '2026-11-10T08:00:00Z', method: 'Cash', amount: 200000, days: 12 }] },
  })
  assert.equal(c.height, 900 + 150 + 2 * 50 + 70)
  // how much of the month is paid for, never how many days a month is
  assert.ok(c.texts.some((t) => t.endsWith('· 18 days covered')), c.texts.join(' | '))
  // (the day it is issued is today's date, which is the 31st on some days: that line is not about the month)
  assert.ok(!c.texts.some((t) => !t.startsWith('Issued ') && /\b31\b/.test(t)), 'the receipt never says 31')
})

test('covered: "1 month" once the month has all its days, else the days', () => {
  assert.equal(coveredText(31, 31), '1 month')
  assert.equal(coveredText(30, 30), '1 month') // a month that gave time before keeps its own length
  assert.equal(coveredText(18, 31), '18 days')
  assert.equal(coveredText(1, 31), '1 day')
  assert.equal(coveredText(15), '15 days')
})

test('a payment that paid its whole month reads "1 month" in the payments table, never "31 days"', () => {
  const c = drawReceipt({
    ...base,
    instalments: { period: 'November 2026', rent: 500000, paid: 500000, balance: 0, days: 31, len: 31, current: 'y2',
      rows: [{ id: 'y1', n: 1, at: '2026-11-03T08:00:00Z', method: 'Cash', amount: 0, days: 0 }, { id: 'y2', n: 2, at: '2026-11-10T08:00:00Z', method: 'Cash', amount: 500000, days: 31 }] },
  })
  assert.ok(c.texts.includes('1 month'), c.texts.join(' | '))
  assert.ok(!c.texts.includes('31 days'))
})

test('a tenant who has not paid: a "Rent not paid" notice, same size, never a receipt', async () => {
  const { drawUnpaidNotice, receiptFileName } = await import('../src/lib/receiptImage.js')
  const { formatUGX } = await import('../src/utils/format.js')
  const n = { kind: 'unpaid', tenantName: 'sarah nakato', tenantPhone: '+256772123456', property: 'Room 3 · Kira Rentals', landlordName: 'John Mukasa',
    rent: 400000, owed: 800000, part: false, how: '2 months × 400,000', endedOn: '2026-11-15', daysWithout: 46 }
  const c = drawUnpaidNotice(n)
  assert.equal(c.width, 1600)
  assert.equal(c.height, 900)
  for (const t of ['RENT NOT PAID · NOTICE', 'Not a receipt', 'AMOUNT OWED', formatUGX(800000), 'NOT PAID', '46 days without paying', 'Rental time ended on',
    '15 November 2026', `${formatUGX(400000)} a month`, '2 months × 400,000', 'sarah nakato']) {
    assert.ok(c.texts.includes(t), `missing ${t}: ${c.texts.join(' | ')}`)
  }
  assert.ok(!c.texts.some((t) => /receipt no\./i.test(t)))
  assert.ok(!c.texts.some((t) => !t.startsWith('Issued ') && /\b31\b/.test(t)), 'never says how many days a month is')
  // Before their first payment
  const fresh = drawUnpaidNotice({ ...n, endedOn: null, daysWithout: 0, how: '1 month × 400,000', owed: 400000 })
  assert.ok(fresh.texts.includes('Not started: no rent paid yet'))
  assert.ok(!fresh.texts.some((t) => /^\d+ days? without paying$/.test(t)))
  assert.match(receiptFileName(n), /^Sarah Nakato Rent Not Paid \d{1,2} \w{3} \d{4}\.png$/)
})
