import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

// Landlord alerts (database/87): important things reach the landlord's inbox (staff_notifications), which also goes to
// their phone's notification bar (server/push.js) and drops down in the open app (NotificationToast).

const read = (p) => readFileSync(new URL(`../${p}`, import.meta.url), 'utf8')
const sql = read('database/87_landlord_alerts.sql')

test('87 is in both bundles, after the functions it uses and the tables it watches', () => {
  for (const name of ['setup_all.sql', 'update_existing.sql']) {
    const file = read(`database/${name}`)
    const at = (f) => file.indexOf(`── ${f} ──`)
    assert.ok(at('87_landlord_alerts.sql') > 0, `87 in ${name}`)
    for (const older of ['63_reverse_payment.sql', '68_bank_preferred_30day.sql', '79_utilities.sql', '85_month_31_days.sql', '86_change_room.sql']) {
      assert.ok(at(older) > 0 && at('87_landlord_alerts.sql') > at(older), `87 after ${older} in ${name}`)
    }
  }
})

test('rent, utility and tenant changes each have their alert, run again safely', () => {
  for (const [trigger, table, when] of [
    ['landlord_alert_cash', 'cash_payments', 'after insert or update of status'],
    ['landlord_alert_utility', 'utility_payments', 'after insert or update of status'],
    ['landlord_alert_tenant', 'tenants', 'after insert or update of property_id'],
  ]) {
    assert.ok(sql.includes(`drop trigger if exists ${trigger} on public.${table};`), trigger)
    assert.ok(sql.includes(`create trigger ${trigger}\n  ${when} on public.${table}\n  for each row execute function public.${trigger}();`), trigger)
  }
  for (const title of ['Payment confirmed', 'Payment recorded', 'Payment confirmed by Renta UG', 'Payment reversed', 'Utility payment recorded',
    'Utility payment confirmed', 'New tenant added', 'Tenant added by Renta UG', 'Tenancy ended']) {
    assert.ok(sql.includes(`'${title}'`), title)
  }
})

test('alerts only for what a signed-in person did, never twice, and never blocking the change itself', () => {
  assert.equal((sql.match(/if (auth\.uid\(\)|me) is null then return null; end if;/g) ?? []).length, 3)
  assert.equal((sql.match(/exception when others then/g) ?? []).length, 3)
  assert.equal((sql.match(/security definer set search_path = ''/g) ?? []).length, 4)
  // Renta UG's own reversals, endings and moves are told by their functions (63/82, 32, 86): not here again
  assert.match(sql, /new\.reversed_role = 'landlord'/)
  assert.match(sql, /new\.property_id is null and v_mine then/)
  // A tenant joining with a room code already sends "Tenant connected"
  assert.match(sql, /not \(v_mine or public\.is_superadmin\(\)\)/)
  // Every tenant has the same page (with a smartphone or without)
  assert.match(sql, /'\/landlord\/tenants\/' \|\| p_tenant::text/)
  assert.doesNotMatch(sql, /landlord\/managed/)
  // Days are written like rent; nothing ever says how many days a month is
  assert.match(sql, /public\.utility_covers_text\(new\.covers\)/)
  assert.doesNotMatch(sql, /31 days|30 days/)
})

test('a room change reaches the landlord too (database/86)', () => {
  const room = read('database/86_change_room.sql')
  assert.match(room, /'Tenant moved to another room'/)
  assert.match(room, /'Tenant moved by Renta UG'/)
})
