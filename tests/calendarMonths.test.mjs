import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { rentalTime } from '../src/lib/receiptImage.js'

// database/81 (one tenancy agreement for a house or a rental) and database/82 (a rent month is a calendar month)
const sql = readFileSync(new URL('../database/82_calendar_rent_months.sql', import.meta.url), 'utf8')
const update = readFileSync(new URL('../database/update_existing.sql', import.meta.url), 'utf8')
const setup = readFileSync(new URL('../database/setup_all.sql', import.meta.url), 'utf8')
const at = (file, name) => file.indexOf(`── ${name} ──`)

test('81 and 82 are in both bundles; 82 comes after every file whose rent functions it replaces', () => {
  for (const file of [update, setup]) {
    const a80 = at(file, '80_agreement_pages_pdf.sql')
    const a81 = at(file, '81_property_agreements.sql')
    const a82 = at(file, '82_calendar_rent_months.sql')
    assert.ok(a80 > 0 && a81 > a80 && a82 > a81)
    // update_existing runs older files again: 82 must still be last for these functions
    for (const fn of ['extend_rental_time()', 'edit_receipt(', 'reverse_payment(p_receipt_id uuid)', 'confirm_cash_payment(p_id uuid']) {
      const last = file.lastIndexOf(`create or replace function public.${fn}`)
      assert.ok(last > a82, `${fn} is last defined by 82`)
    }
  }
})

test('82 keeps every paid-up-to date and sets the date the months run on from', () => {
  assert.match(sql, /alter table public\.payments add column if not exists month_days int;/)
  assert.match(sql, /alter table public\.tenants add column if not exists rent_anchor date;/)
  // nothing rewrites the tenants at the top level: only the functions change them, payment by payment
  assert.doesNotMatch(sql, /^update public\.tenants/m)
  // a new month off the anchor's dates makes its start the anchor; no paid time clears it
  assert.match(sql, /not public\.rent_on_anchor\(v_from, v_anchor\) then\s+v_anchor := v_from;/)
  assert.match(sql, /rent_anchor = nullif\(v_anchor, coalesce\(lease_start, v_day\)\)/)
  assert.match(sql, /rent_anchor = case when v_end is null then null else rent_anchor end/)
  assert.match(sql, /set lease_start = v_day, rent_anchor = null/)
  // the trigger runs BEFORE the row is saved (it records the month's days)
  assert.match(sql, /before insert or update of status, amount_paid on public\.payments/)
})

test('receipts: a rent month given in full reads "1 month", whatever its length', () => {
  assert.equal(rentalTime(31, [{ days: 31, len: 31 }]), '1 month')
  assert.equal(rentalTime(28, [{ days: 28, len: 28 }]), '1 month')
  assert.equal(rentalTime(59, [{ days: 28, len: 28 }, { days: 31, len: 31 }]), '2 months')
  assert.equal(rentalTime(46, [{ days: 31, len: 31 }, { days: 15, len: 30 }]), '1 month 15 days')
  assert.equal(rentalTime(15, [{ days: 15, len: 31 }]), '15 days')
  assert.equal(rentalTime(45), '1 month 15 days') // no months known: 30 days each, as before
  assert.equal(rentalTime(0, [{ days: 0, len: 31 }]), '—')
})
