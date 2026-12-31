import test from 'node:test'
import assert from 'node:assert/strict'
import { existsSync, readFileSync } from 'node:fs'

// Change room (database/86): a landlord, or the main admin, moves a current tenant to another empty house or room of
// the same landlord. The same tenancy: nothing is deleted or rewritten, only the room changes, and the tenant is told.

const read = (p) => readFileSync(new URL(`../${p}`, import.meta.url), 'utf8')
const sql = read('database/86_change_room.sql')

test('86 is in both bundles, after the helpers it uses', () => {
  for (const name of ['setup_all.sql', 'update_existing.sql']) {
    const file = read(`database/${name}`)
    const at = (f) => file.indexOf(`── ${f} ──`)
    assert.ok(at('86_change_room.sql') > 0, `86 in ${name}`)
    for (const older of ['27_one_house_per_tenant.sql', '32_admin_console.sql', '45_landlord_subscriptions.sql', '85_month_31_days.sql']) {
      assert.ok(at(older) > 0 && at('86_change_room.sql') > at(older), `86 after ${older} in ${name}`)
    }
  }
})

test('move_tenant: only the same landlord, only an empty room, only a current tenant', () => {
  assert.match(sql, /create or replace function public\.move_tenant\(p_tenant_id uuid, p_property_id uuid\) returns json/)
  assert.match(sql, /security definer set search_path = ''/)
  assert.match(sql, /not v_admin and t\.landlord_id <> me/) // a landlord moves only their own tenants
  assert.match(sql, /v_new\.landlord_id <> t\.landlord_id/) // …into their own rooms (the admin too: the tenant's landlord's)
  assert.match(sql, /exists \(select 1 from public\.tenants where property_id = p_property_id\)/) // the room must be empty
  assert.match(sql, /for update of p;/) // two moves never take the same room
  assert.match(sql, /t\.property_id is null then/) // an ended tenancy cannot be moved
  assert.match(sql, /p_property_id = t\.property_id then/)
  assert.match(sql, /not public\.landlord_subscribed\(me\)/)
  // Only the room changes: no rent month, receipt, payment or paid time is touched
  assert.equal((sql.match(/^\s*update public\.\w+/gm) ?? []).length, 1)
  assert.match(sql, /update public\.tenants set property_id = p_property_id where id = t\.id;/)
  assert.doesNotMatch(sql, /delete from|lease_end\s*=|update public\.payments/)
  // The tenant is told ("a month", never a number of days); the landlord too when the main admin moves them
  assert.match(sql, /'Your room has changed'/)
  assert.match(sql, /The rent there is %s a month\./)
  assert.doesNotMatch(sql, /\d+ days/)
  assert.match(sql, /insert into public\.staff_notifications/)
  assert.match(sql, /admin_log\('tenant\.move'/)
  assert.match(sql, /revoke execute on function public\.move_tenant\(uuid, uuid\) from public, anon;/)
  assert.match(sql, /grant execute on function public\.move_tenant\(uuid, uuid\) to authenticated;/)
})

test('the app: a Change room button on both tenant pages, a card that asks, then Confirm move', () => {
  const store = read('src/stores/rental.js')
  assert.match(store, /async moveTenant\(tenantId, propertyId\) \{\s+const \{ data, error \} = await supabase\.rpc\('move_tenant', \{ p_tenant_id: tenantId, p_property_id: propertyId \}\)/)
  assert.match(store, /NEEDS_DB_UPDATE : error\.message\)\s+const t = this\.tenants\.find/)
  // A tenant's phone loads the new room (and its utilities and agreement) when it is moved
  assert.match(store, /table === 'tenants' && useAuthStore\(\)\.isTenant\) this\.queueReload\('properties', 'rentals', 'utilities', 'property_agreements'\)/)

  const card = read('src/components/ChangeRoomModal.vue')
  assert.match(card, /Lives in now/)
  assert.match(card, /Move \{\{ first \}\} to/)
  assert.match(card, /p\.landlordId === t\.value\.landlordId && p\.id !== t\.value\.propertyId && !rental\.tenantForProperty\(p\.id\)/)
  assert.match(card, /:disabled="busy \|\| !target"/) // nothing happens until a room is chosen
  assert.match(card, /Confirm move/)
  assert.match(card, /await rental\.moveTenant\(t\.value\.id, target\.value\)/)

  const landlord = read('src/views/landlord/TenantView.vue')
  assert.match(landlord, /data-change-room @click="roomOpen = true"/)
  assert.match(landlord, /<ChangeRoomModal v-model="roomOpen" :tenant="t" @record="recordPay" \/>/)
  // Every tenant (with the app or without a smartphone) has the same page: Details → Lives in → Change
  assert.match(landlord, /Lives in<\/dt>[\s\S]{0,300}?<button v-if="t\.propertyId"[^>]*@click="roomOpen = true">Change<\/button>/)
  assert.equal(existsSync(new URL('../src/views/landlord/ManagedAccountView.vue', import.meta.url)), false)
  const admin = read('src/views/super/TenantDetailView.vue')
  assert.match(admin, /data-change-room @click="roomOpen = true"/)
  assert.match(admin, /<ChangeRoomModal v-model="roomOpen" :tenant="t" by="admin" \/>/)
})
