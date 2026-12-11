import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

// database/78: monthly and yearly reminders to download the records
const sql = readFileSync(new URL('../database/78_report_reminders.sql', import.meta.url), 'utf8')
const update = readFileSync(new URL('../database/update_existing.sql', import.meta.url), 'utf8')
const setup = readFileSync(new URL('../database/setup_all.sql', import.meta.url), 'utf8')

test('78 is in both bundles, after 77', () => {
  for (const file of [update, setup]) {
    const at77 = file.indexOf('── 77_receipt_saved_agreement_photos.sql ──')
    const at78 = file.indexOf('── 78_report_reminders.sql ──')
    assert.ok(at77 > 0 && at78 > at77)
  }
})

test('the reminders link to the pages that download them (the app reads these links)', () => {
  assert.match(sql, /'\/landlord\/payments\?month=' \|\| v_period/)
  assert.match(sql, /'\/landlord\/reports\?report=' \|\| v_year/)
  // PaymentsView picks the month from ?month=YYYY-MM; ReportsView opens the download from ?report=YYYY
  assert.match(readFileSync(new URL('../src/views/landlord/PaymentsView.vue', import.meta.url), 'utf8'), /useFilter\('month', '', \(v\) =>/)
  assert.match(readFileSync(new URL('../src/views/landlord/ReportsView.vue', import.meta.url), 'utf8'), /route\.query\.report/)
})

test('each landlord gets each reminder once, only the job can send them', () => {
  assert.equal((sql.match(/x\.user_id = p\.id and x\.type = 'report' and x\.url = v_url/g) ?? []).length, 2)
  assert.match(sql, /revoke execute on function public\.send_report_reminders\(\) from public, anon, authenticated;/)
  assert.match(sql, /cron\.schedule\('renta-report-reminders', '0 5 \* \* \*'/)
})
