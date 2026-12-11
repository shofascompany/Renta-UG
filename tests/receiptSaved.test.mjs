import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { paymentKey } from '../src/utils/paymentGroups.js'

// database/77: "receipt downloaded" marks + tenancy agreements as photos for the whole stay
const sql = readFileSync(new URL('../database/77_receipt_saved_agreement_photos.sql', import.meta.url), 'utf8')
const update = readFileSync(new URL('../database/update_existing.sql', import.meta.url), 'utf8')
const setup = readFileSync(new URL('../database/setup_all.sql', import.meta.url), 'utf8')

test('77 is in both bundles, after 65 (so its agreement changes win when update_existing.sql is run again)', () => {
  for (const file of [update, setup]) {
    const at65 = file.indexOf('── 65_refs_issues_agreements_photos_sms.sql ──')
    const at77 = file.indexOf('── 77_receipt_saved_agreement_photos.sql ──')
    assert.ok(at65 > 0 && at77 > at65)
  }
})

test('existing receipts count as downloaded once; new receipts start empty', () => {
  for (const col of ['landlord_saved_at', 'tenant_saved_at']) {
    assert.match(sql, new RegExp(`add column if not exists ${col} timestamptz default now\\(\\);`))
    assert.match(sql, new RegExp(`alter column ${col} drop default;`))
  }
})

test('mark_receipt_saved: signed-in only, each side marks only its own column, whole payment by the reverse rule', () => {
  assert.match(sql, /grant execute on function public\.mark_receipt_saved\(uuid\) to authenticated;/)
  assert.match(sql, /revoke execute on function public\.mark_receipt_saved\(uuid\) from public, anon;/)
  assert.doesNotMatch(sql, /mark_receipt_saved\(uuid\) to anon/)
  // landlord branch writes landlord_saved_at only; tenant branch tenant_saved_at only
  assert.match(sql, /public\.is_landlord\(\) and r0\.landlord_id = me then\s+update public\.payment_receipts set landlord_saved_at = now\(\)/)
  assert.match(sql, /r0\.tenant_id = public\.my_tenant_id\(\) then\s+update public\.payment_receipts set tenant_saved_at = now\(\)/)
  // same grouping as reverse_payment (database/63) and utils/paymentGroups.js
  assert.equal((sql.match(/where tenant_id = r0\.tenant_id and created_at = r0\.created_at and received_at = r0\.received_at/g) ?? []).length, 2)
  assert.match(sql, /raise exception 'This receipt is not yours\.'/)
})

test('agreements: photos only from now on, no date reminders', () => {
  assert.match(sql, /allowed_mime_types = array\['image\/jpeg', 'image\/png', 'image\/webp'\]\s+where id = 'agreements'/)
  assert.match(sql, /create or replace function public\.agreement_reminders\(\) returns int\s+language sql[^$]*\$\$\s+select 0;\s+\$\$;/)
  assert.match(sql, /grant execute on function public\.agreement_reminders\(\) to service_role;/)
})

test('the receipts of one payment share one key (the app marks and groups them together)', () => {
  const a = { tenantId: 't1', createdAt: '2026-12-10T10:00:00.123456+00:00', receivedAt: '2026-12-10T09:58:00+00:00' }
  const b = { ...a, id: 'other-month' }
  const later = { ...a, createdAt: '2026-12-11T10:00:00+00:00' }
  assert.equal(paymentKey(a), paymentKey(b))
  assert.notEqual(paymentKey(a), paymentKey(later))
})
