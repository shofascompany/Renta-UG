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
const { drawReceipt, rentalTime, receiptNumber } = await import('../src/lib/receiptImage.js')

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

test('"Rent period": the first payment starts on its own day and lasts 30 days', () => {
  const c = drawReceipt({ ...base, window: { from: '2026-11-03', start: '2026-11-03', to: '2026-12-03', days: 30, first: true } })
  assert.ok(c.texts.includes('3 Nov – 3 Dec 2026 · 1 month'), c.texts.join(' | '))
})

test('"Rent period": a top-up made while days were left starts the day after the time before it ends', () => {
  // Paid on 20 Dec while the rent still ran to 31 Dec: it pays 1 Jan – 30 Jan, whatever day it was paid on
  const c = drawReceipt({ ...base, paidOn: '2026-12-20T10:00:00Z', window: { from: '2026-12-31', start: '2027-01-01', to: '2027-01-30', days: 30 } })
  assert.ok(c.texts.includes('1 Jan – 30 Jan 2027 · 1 month'), c.texts.join(' | '))
  assert.ok(!c.texts.some((t) => /without paying/.test(t)), 'not late')
})

test('across two years both dates show their year', () => {
  const c = drawReceipt({ ...base, window: { from: '2026-12-15', start: '2026-12-16', to: '2027-01-14', days: 30 } })
  assert.ok(c.texts.includes('16 Dec 2026 – 14 Jan 2027 · 1 month'), c.texts.join(' | '))
})

test('a late payment shows the days the tenant stayed without paying', () => {
  const c = drawReceipt({
    ...base,
    paidOn: '2027-01-05T10:00:00Z',
    window: { from: '2026-12-31', start: '2027-01-01', to: '2027-01-30', days: 30 },
    late: { days: 5, from: '2027-01-01', to: '2027-01-05' },
  })
  assert.ok(c.texts.includes('Paid late · includes 5 days without paying'))
  assert.ok(c.texts.includes('Paid late: days without paying'))
  assert.ok(c.texts.includes('5 days · 1 Jan – 5 Jan 2027'))
  assert.equal(c.height, 900) // the extra line fits the same size
})

test('rental time reads as days or months', () => {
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
    instalments: { period: 'November 2026', rent: 500000, paid: 300000, balance: 200000, days: 18, current: 'x2',
      rows: [{ id: 'x1', n: 1, at: '2026-11-03T08:00:00Z', method: 'Cash', amount: 100000, days: 6 }, { id: 'x2', n: 2, at: '2026-11-10T08:00:00Z', method: 'Cash', amount: 200000, days: 12 }] },
  })
  assert.equal(c.height, 900 + 150 + 2 * 50 + 70)
})
