import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

// database/83: up to four bank accounts, and update_existing.sql never deletes or rejects them when it runs the
// older files (41, 68, 69) again
const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8')
const update = read('../database/update_existing.sql')
const setup = read('../database/setup_all.sql')
const SLOTS = ['bank', 'bank2', 'bank3', 'bank4']
const at = (file, name) => file.indexOf(`── ${name} ──`)

test('83 is in both bundles, after 41, 68 and 69, and its network check is the last one', () => {
  for (const file of [update, setup]) {
    const a83 = at(file, '83_four_banks.sql')
    for (const older of ['41_manual_mobile_money.sql', '68_bank_preferred_30day.sql', '69_second_bank.sql']) {
      assert.ok(at(file, older) > 0 && a83 > at(file, older), `83 after ${older}`)
    }
    assert.ok(file.lastIndexOf('add constraint landlord_pay_accounts_network_check') > a83)
  }
})

test('running update_existing.sql again keeps every bank account', () => {
  // a delete of pay accounts may only remove networks that are no longer used (Lycamobile), never a bank account
  const deletes = [...update.matchAll(/delete from public\.landlord_pay_accounts where network not in \(([^)]*)\)/g)]
  assert.ok(deletes.length > 0)
  for (const [, list] of deletes) for (const s of SLOTS) assert.ok(list.includes(`'${s}'`), `the delete keeps ${s}`)
  assert.equal([...update.matchAll(/delete from public\.landlord_pay_accounts/g)].length, deletes.length)
  // every network check allows all four bank places, so it never fails on accounts added since
  const checks = [...update.matchAll(/add constraint landlord_pay_accounts_network_check\s+check \(network in \(([^)]*)\)\)/g)]
  assert.equal(checks.length, [...update.matchAll(/add constraint landlord_pay_accounts_network_check/g)].length)
  for (const [, list] of checks) for (const s of ['mtn', 'airtel', ...SLOTS]) assert.ok(list.includes(`'${s}'`), `the check allows ${s}`)
})

test('the app knows the four bank places and fills the first free one', () => {
  assert.match(read('../src/stores/rental.js'), /export const BANK_SLOTS = \['bank', 'bank2', 'bank3', 'bank4'\]/)
  const modal = read('../src/components/PayAccountsModal.vue')
  assert.match(modal, /slot: b\.network, account: b/) // a saved account is edited in its own place
  assert.match(modal, /BANK_SLOTS\.find\(\(s\) => !banks\.value\.some\(\(b\) => b\.network === s\)\)/)
})

test('record a payment: cash, mobile money or bank for any tenant, and no note', () => {
  const modal = read('../src/components/RecordPaymentModal.vue')
  for (const m of ['cash', 'mobile_money', 'bank']) assert.match(modal, new RegExp(`data-record-method="${m}"`))
  assert.doesNotMatch(modal, /managedByLandlord|:disabled="!mobileAllowed"/) // no longer only for tenants without a smartphone
  assert.doesNotMatch(modal, /id="rp-note"|note:/)
  assert.doesNotMatch(read('../src/views/landlord/UtilitiesView.vue'), /id="rec-note"|recNote/)
})
