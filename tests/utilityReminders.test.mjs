import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

// database/84: a daily reminder while a tenant has not paid a utility; tenants' notifications drop down in the app,
// also the ones that came while it was closed
const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8')
const sql = read('../database/84_utility_reminders.sql')
const update = read('../database/update_existing.sql')
const setup = read('../database/setup_all.sql')
const at = (file, name) => file.indexOf(`── ${name} ──`)

test('84 is in both bundles, after 79 (its helpers)', () => {
  for (const file of [update, setup]) {
    assert.ok(at(file, '79_utilities.sql') > 0)
    assert.ok(at(file, '84_utility_reminders.sql') > at(file, '79_utilities.sql'))
  }
})

test('the reminder: once a day per tenant, in the daytime, only while something is owed', () => {
  const fn = sql.slice(sql.indexOf('create or replace function public.send_utility_reminders()'))
  assert.match(fn, /if v_hour < 8 or v_hour >= 20 then return 0; end if;/)
  assert.match(fn, /'utility_due:' \|\| r\.id::text \|\| ':' \|\| v_day/)
  assert.match(fn, /on conflict \(dedupe_key\) do nothing/)
  assert.match(fn, /'utility', 'Utility reminder'/)
  assert.match(fn, /w\.owed_days > 0/)
  assert.match(fn, /tn\.property_id is not null\s+and tn\.user_id is not null/)
  assert.match(fn, /and u\.active/)
  assert.match(fn, /public\.utility_applies\(u\.rental_ids, u\.property_ids, r\.property_id\)/)
  // what is owed leaves out days paid or waiting for the landlord, as the app does
  assert.match(sql, /x\.status in \('pending', 'confirmed'\)/)
  // every hour; nothing for anyone signed out of the database
  assert.match(sql, /cron\.schedule\('renta-utility-reminders', '15 \* \* \* \*', 'select public\.send_utility_reminders\(\)'\)/)
  for (const f of ['send_utility_reminders()', 'utility_owed(uuid, uuid)', 'utility_taken(uuid, uuid)']) {
    assert.ok(sql.includes(`revoke execute on function public.${f} from public, anon, authenticated;`), f)
  }
  assert.ok(!/\bdelete from\b|\bdrop table\b/i.test(sql), 'deletes nothing')
})

test('phones: a new daily reminder replaces yesterday’s and still sounds', () => {
  const push = read('../server/push.js')
  assert.match(push, /n\.type === 'utility' && n\.title === 'Utility reminder' \? 'utility-reminder'/)
  assert.match(push, /tag: tagOf\(n\)/)
  assert.match(read('../public/sw.js'), /renotify: Boolean\(data\.tag\)/)
  // never texted
  assert.ok(!/utility/.test(read('../server/sms.js').match(/SMS_TYPES \|\| '([^']*)'/)[1]))
})

test('in the app: tenants see unread notifications that came while it was closed, once each', () => {
  const toast = read('../src/components/NotificationToast.vue')
  assert.match(toast, /renta-popped:\$\{userId\}/)
  assert.match(toast, /MISSED_MS = 7 \* 24 \* 60 \* 60 \* 1000/)
  assert.match(toast, /readShown\(me\)\.forEach\(\(id\) => seen\.add\(id\)\)/)
  assert.match(toast, /if \(tenant\) keepShown\(me, seen\)/)
  assert.match(toast, /!seen\.has\(n\.id\) && !n\.read/)
})
