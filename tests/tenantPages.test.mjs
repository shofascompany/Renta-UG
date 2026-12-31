import test from 'node:test'
import assert from 'node:assert/strict'
import { existsSync, readFileSync } from 'node:fs'

// One Tenants page for every tenant: with the app, not connected yet, or without a smartphone (the separate pages for
// tenants without a smartphone are gone; their features are on the tenant's page). Adding a tenant asks whether to
// connect them to the app: now (they sign in with their phone number or email, the first time they add their details
// and choose a password), later, or no need (the landlord runs their account).
const read = (p) => readFileSync(new URL(`../${p}`, import.meta.url), 'utf8')
const exists = (p) => existsSync(new URL(`../${p}`, import.meta.url))

test('the pages for tenants without a smartphone are gone; older links open the Tenants pages', () => {
  assert.equal(exists('src/views/landlord/ManagedView.vue'), false)
  assert.equal(exists('src/views/landlord/ManagedAccountView.vue'), false)
  const router = read('src/router/index.js')
  assert.doesNotMatch(router, /Managed(Account)?View/)
  assert.match(router, /path: 'managed', redirect: \(to\) => \(\{ path: '\/landlord\/tenants', query: \{ \.\.\.to\.query, show: 'managed' \} \}\)/)
  assert.match(router, /path: 'managed\/:id', redirect: \(to\) => \(\{ path: `\/landlord\/tenants\/\$\{to\.params\.id\}`, query: to\.query \}\)/)
  assert.doesNotMatch(read('src/layouts/AppShell.vue'), /\/landlord\/managed/)
  for (const f of ['src/views/landlord/DashboardView.vue', 'src/views/landlord/PropertyDetailView.vue', 'src/views/landlord/TenantView.vue', 'src/views/UtilityPaymentView.vue', 'src/views/settings/HelpView.vue']) {
    assert.doesNotMatch(read(f), /\/landlord\/managed|Managed accounts/, f)
  }
})

test('the Tenants list shows every current tenant, with or without a name or email', () => {
  const list = read('src/views/landlord/TenantsView.vue')
  assert.match(list, /rental\.currentTenants\.map\(/)
  assert.match(list, /label: name \|\| phone \|\| email \|\| 'No name yet'/)
  assert.match(list, /hit\(t\.name, t\.label, t\.email, t\.phone, t\.house\)/)
  assert.match(list, /\{\{ t\.label \}\}/)
  assert.doesNotMatch(list, /\{\{ t\.name \}\}/)
  assert.match(list, /all: \(\) => true/)
  assert.match(list, /managed: \(t\) => t\.account === 'managed'/) // "No smartphone" filter
})

test('adding a tenant: the same form, then "Connect them to their app?" now, later or no need', () => {
  const form = read('src/components/TenantFormModal.vue')
  assert.match(form, /\{ id: 'now', label: 'Now'/)
  assert.match(form, /\{ id: 'later', label: 'Later'/)
  assert.match(form, /\{ id: 'none', label: 'No need'/)
  assert.match(form, /:data-connect-choice="o\.id"/)
  assert.match(form, /await rental\.setManagedByLandlord\(created\.value\.id, true\)/) // no need: the landlord runs it
  assert.match(form, /access\.value = await rental\.giveAppAccess\(created\.value\.id\)/) // now: their login is made
  assert.match(form, /data-connect-code @click="close\('code'\)"/) // already has a Renta account: a connection code
})

test('app access with a phone number or an email; the first sign-in by email works for tenants too', () => {
  const admin = read('server/admin.js')
  assert.match(admin, /select\('id, landlord_id, user_id, property_id, full_name, phone, email'\)/)
  assert.match(admin, /if \(!hasPhone && !ownEmail\) throw new HttpError\(400, "Add the tenant's phone number or email first\. They sign in with it\."\)/)
  assert.match(admin, /signInWith: hasPhone \? t\.phone : ownEmail/)
  const signIn = read('server/signIn.js')
  assert.match(signIn, /const tenant = profile\?\.role === 'tenant' && profile\.must_change_password/)
  assert.match(signIn, /if \(!landlord && !tenant\) throw/)
  const sql = read('database/88_tenant_email_first_login.sql')
  assert.match(sql, /when p\.role = 'tenant' and p\.must_change_password then 'tenant_first_login'/)
  for (const f of ['database/update_existing.sql', 'database/setup_all.sql']) assert.ok(read(f).includes('── 88_tenant_email_first_login.sql ──'), f)
  assert.match(read('src/views/LoginView.vue'), /tenant_first_login/)
  assert.match(read('src/components/AppInvite.vue'), /`Email to log in with: \$\{t\.value\?\.email \?\? ''\}`/)
})

test("a tenant's page has everything: details to fill in, Recent months and Payments buttons (lists on their page), connect", () => {
  const page = read('src/views/landlord/TenantView.vue')
  // details: filled in or changed while the tenant does not use the app; a login's email / number stay
  assert.match(page, /const canEdit = computed\(\(\) => Boolean\(t\.value && !t\.value\.usesApp\)\)/)
  assert.match(page, /data-edit-details @click="startEdit"/)
  assert.match(page, /data-details-form @submit\.prevent="saveDetails"/)
  assert.match(page, /if \(!phone && !email\) return \(detailError\.value = 'Add their phone number or email\.'\)/)
  assert.match(page, /await rental\.changeManagedPhone\(t\.value\.id, phone\)/)
  assert.match(page, /await rental\.updateTenantDetails\(t\.value\.id, \{ name, email:/)
  assert.match(page, /route\.query\.edit === '1'/) // older "Edit" links open the form
  // The current payment: the day it starts (its first month: the day after the time before it ended), next to the day
  // it ends (its last month's end)
  assert.match(page, /<div class="bg-white p-3" data-month-starts>\s*<dt class="text-xs text-slate-500">Rent starts on<\/dt>\s*<dd class="mt-0\.5 font-semibold text-slate-900">\{\{ formatDate\(card\.startsOn\) \}\}<\/dd>/)
  assert.ok(page.indexOf('Rent starts on') < page.indexOf("card.ended ? 'Ended on' : 'Ends on'"))
  // Recent months and Payments: a button each on the tenant's page, no list there…
  assert.match(page, /<RouterLink :to="`\/landlord\/tenants\/\$\{t\.id\}\/months`" class="tv-tile group" data-recent-months>/)
  assert.match(page, /<RouterLink :to="`\/landlord\/tenants\/\$\{t\.id\}\/payments`" class="tv-tile group" data-payments-list>/)
  assert.match(page, /const \{ rentMonths, payments \} = useTenantHistory\(\(\) => props\.id\)/)
  assert.doesNotMatch(page, /data-month-row|data-payment-row|pay-ico-btn|saveRevenue|shareRevenue|EditPaymentModal/)
  // …each opens its own page with only its own list (no switch to the other one; Back returns to the tenant)
  const router = read('src/router/index.js')
  assert.match(router, /path: 'tenants\/:id\/months', name: 'landlord-tenant-months', component: \(\) => import\('@\/views\/landlord\/TenantHistoryView\.vue'\), props: \(to\) => \(\{ id: to\.params\.id, kind: 'months' \}\), meta: \{ focus: true \}/)
  assert.match(router, /path: 'tenants\/:id\/payments', name: 'landlord-tenant-payments', component: \(\) => import\('@\/views\/landlord\/TenantHistoryView\.vue'\), props: \(to\) => \(\{ id: to\.params\.id, kind: 'payments' \}\), meta: \{ focus: true \}/)
  const list = read('src/views/landlord/TenantHistoryView.vue')
  assert.match(list, /const \{ rentMonths, payments \} = useTenantHistory\(\(\) => props\.id\)/)
  assert.match(list, /<li v-for="m in rentMonths" :key="m\.p\.id">\s*<RouterLink :to="m\.link" class="th-row group"[^>]*data-month-row>/)
  assert.match(list, /<li v-for="g in payments" :key="g\.key">\s*<RouterLink :to="g\.link" class="th-row group"[^>]*data-payment-row>/)
  assert.match(list, /<template v-if="isMonths">[\s\S]*data-months-page[\s\S]*<template v-else>[\s\S]*data-payments-page/)
  assert.doesNotMatch(list, /role="tablist"|tab\.to/)
  assert.match(list, /router\.push\(`\/landlord\/tenants\/\$\{props\.id\}`\)/)
  // …and each month or payment opens its own page, a payment whole (money that paid two months is one payment)
  const history = read('src/composables/useTenantHistory.js')
  assert.match(history, /link: \{ path: `\/landlord\/payments\/\$\{p\.id\}`, query: \{ only: 'month' \} \}/)
  assert.match(history, /link: \{ path: `\/landlord\/payments\/\$\{g\.receipts\[0\]\.paymentId\}`, query: \{ receipt: g\.id \} \}/)
  assert.match(history, /const g = paymentOf\(rental\.payment_receipts, r\.id, periodOf\)/)
  // …where the receipt (download, WhatsApp), Edit for a tenant without a smartphone, and Reverse are
  const detail = read('src/views/landlord/PaymentDetailView.vue')
  assert.match(detail, /@click="savePayment\(p\)"/)
  assert.match(detail, /@click="sharePayment\(p\)"/)
  assert.match(detail, /const canEdit = computed\(\(\) => tenant\.value\?\.managedByLandlord === true\)/)
  assert.match(detail, /data-edit-payment @click="editMonth\(m\)"/)
  assert.match(detail, /<EditPaymentModal v-if="canEdit" v-model="editOpen" :receipt="editing" \/>/)
  assert.match(detail, /@click="reverse\(p\)"/)
  // connect: sign in now with their phone number or email, or a connection code
  assert.match(page, /data-connect-now @click="giveAccess"/)
  assert.match(page, /data-connect-code @click="useCode"/)
  assert.match(page, /needsCode\.value = \/already used by another Renta account\/i\.test\(e\.message\)/)
  // still there: the not-paid notice, change room, agreement, end and delete
  for (const s of ['data-unpaid-notice', 'data-change-room', '<AgreementsPanel', 'endOpen = true', 'deleteOpen = true']) assert.ok(page.includes(s), s)
  const property = read('src/views/landlord/PropertyDetailView.vue')
  assert.match(property, /data-sign-in-now @click="accessOpen = true"/)
  assert.match(property, /:to="`\/landlord\/tenants\/\$\{tenant\.id\}`"/)
})

test('a rent month on its payment page: the day its rental time starts and ends, not the old due date', () => {
  const page = read('src/views/landlord/PaymentDetailView.vue')
  assert.match(page, /data-month-starts><dt class="text-slate-500">Rental time starts on<\/dt>/)
  assert.match(page, /data-month-ends><dt class="text-slate-500">Rental time ends on<\/dt>/)
})
