import { defineStore } from 'pinia'
import { supabase, must, fetchAll } from '@/lib/supabase'
import { api } from '@/lib/api'
import { useAuthStore } from './auth'
import { useBillingStore } from './billing'
import { rentCycle, isoDay } from '@/utils/rentCycle'
import { payState } from '@/utils/payState'
import { paymentKey } from '@/utils/paymentGroups'
import { utilityApplies } from '@/utils/utilityMonths'
import { timeNow } from '@/lib/now'
import { SITE } from '@/lib/site'
import { MAX_FILE_MB as AGREEMENT_MAX_MB } from '@/lib/agreement'

// Sender line for a landlord's message, shown under the "Renta UG" title
export function landlordSenderLine() {
  const auth = useAuthStore()
  const name = auth.profile?.full_name?.trim()
  return name ? `From ${name} (Landlord)` : 'From your landlord'
}

// All app data, loaded from Supabase. Row level security decides what each user sees:
// the owner gets everything, a tenant only gets their own records.

// Names always start each word with a capital: "john mukasa" → "John Mukasa"
export const titleCase = (s) => (s ?? '').trim().replace(/(^|[\s\-'(])([a-zà-ÿ])/g, (_, a, b) => a + b.toUpperCase())

const today = () => new Date().toLocaleDateString('en-CA') // YYYY-MM-DD, local time
const NEEDS_DB_UPDATE = 'This needs a database update: run database/update_existing.sql in Supabase.'

// Files people upload (database/65, 77): what is allowed, checked here and again by the storage bucket itself
const PHOTO_TYPES = ['image/jpeg', 'image/png', 'image/webp']
// The signed tenancy agreement: one PDF (made in the app from photos of its pages), 50 MB at most (database/80,
// lib/agreement.js)
const AGREEMENT_TYPES = ['application/pdf']
function checkFile(file, types, maxMb, what) {
  if (!file) throw new Error('Choose a file first.')
  if (!types.includes(file.type)) throw new Error(`Choose ${what}.`)
  if (file.size > maxMb * 1024 * 1024) throw new Error(`That file is too big. The most is ${maxMb} MB.`)
}
// What the storage said when an agreement file was refused, in words. A database without database/80 still takes
// photos only, of 10 MB at most.
function agreementUploadError(err, file) {
  const m = String(err?.message ?? '')
  if (/bucket not found/i.test(m)) return NEEDS_DB_UPDATE
  if (/mime|content.?type|not supported/i.test(m)) return NEEDS_DB_UPDATE // a PDF: only database/80 takes it
  if (/maximum allowed size|too large|payload|413/i.test(m)) {
    const size = `${(file.size / 1024 / 1024).toFixed(1)} MB`
    return file.size > 10 * 1024 * 1024 ? `That file is ${size}. ${NEEDS_DB_UPDATE}` : `That file is too big to upload (${size}).`
  }
  return m || 'The upload stopped. Check your internet and try again.'
}
// A file name safe for storage paths: letters, digits, dot, dash
const safeName = (name) => String(name).toLowerCase().replace(/[^a-z0-9.-]+/g, '-').replace(/-+/g, '-').slice(-60) || 'file'
// Whose agreement is uploaded: one tenant's, a house's or a rental's (database/65, 81). Its table, its folder in the
// landlord's part of the "agreements" bucket, and the column that says whose it is.
function agreementTarget({ tenantId, propertyId, rentalId }) {
  if (tenantId) return { table: 'tenant_agreements', column: 'tenant_id', id: tenantId, folder: tenantId }
  if (rentalId) return { table: 'property_agreements', column: 'rental_id', id: rentalId, folder: `rental-${rentalId}` }
  if (propertyId) return { table: 'property_agreements', column: 'property_id', id: propertyId, folder: `property-${propertyId}` }
  throw new Error('Choose whose agreement this is.')
}

const map = {
  properties: (r) => ({
    id: r.id,
    landlordId: r.landlord_id,
    name: r.name,
    location: r.location,
    type: r.type,
    bedrooms: r.bedrooms,
    bathrooms: r.bathrooms,
    rent: Number(r.rent),
    rentalId: r.rental_id ?? null, // room in a rental business (null = a standalone house)
    photoPath: r.photo_path ?? null, // in the private "property-photos" bucket (database/65)
    // 8 digits on its QR code: someone moving in scans it to sign up. Made and shown by the main admin only (database/70)
    roomCode: r.room_code ?? null,
    roomCodeAt: r.room_code_at ?? null,
    createdAt: r.created_at,
  }),
  // A rental business with several rooms (each room is a property)
  rentals: (r) => ({
    id: r.id,
    landlordId: r.landlord_id,
    name: r.name,
    location: r.location,
    type: r.type,
    createdAt: r.created_at,
  }),
  tenants: (r) => ({
    id: r.id,
    landlordId: r.landlord_id,
    userId: r.user_id,
    propertyId: r.property_id,
    name: r.full_name,
    email: r.email,
    phone: r.phone,
    leaseStart: r.lease_start,
    leaseEnd: r.lease_end,
    leaseClock: r.rent_clock ?? null, // the time of day it ends: for counting only, never shown
    rentAnchor: r.rent_anchor ?? null, // the date the rent months run on from, when not leaseStart (database/82)
    connectCode: r.connect_code ?? null,
    connectCodeExpiresAt: r.connect_code_expires_at ?? null,
    lastPropertyId: r.last_property_id ?? null,
    endedAt: r.ended_at ?? null,
    personId: r.person_id ?? r.id, // same person across stays
    managedByLandlord: r.managed_by_landlord === true, // no smartphone: the landlord manages them
    // A smartphone tenant: has a login AND has opened their dashboard (until then: still "no smartphone")
    usesApp: Boolean(r.user_id) && r.managed_by_landlord !== true,
    createdAt: r.created_at,
  }),
  // Numbers a landlord receives mobile money on (one per network), and up to four bank accounts
  landlord_pay_accounts: (r) => ({
    id: r.id,
    landlordId: r.landlord_id,
    network: r.network, // mtn | airtel | bank | bank2 | bank3 | bank4 (database/68, 69, 83: for a bank, phone = the account number)
    phone: r.phone,
    accountName: r.account_name,
    bankName: r.bank_name ?? null,
    dialCode: r.dial_code,
    createdAt: r.created_at,
  }),
  // Cash or mobile money paid to the landlord, waiting for / after confirmation
  cash_payments: (r) => ({
    id: r.id,
    tenantId: r.tenant_id,
    landlordId: r.landlord_id,
    method: r.method ?? 'cash', // cash | mobile_money
    network: r.network ?? null,
    amount: Number(r.amount),
    paidOn: r.paid_on,
    note: r.note,
    submittedBy: r.submitted_by,
    submittedRole: r.submitted_role, // tenant | landlord
    status: r.status, // pending | confirmed | rejected | reversed (database/63)
    confirmedAmount: r.confirmed_amount == null ? null : Number(r.confirmed_amount),
    reviewedRole: r.reviewed_role,
    reviewedAt: r.reviewed_at,
    rejectReason: r.reject_reason,
    reversedAt: r.reversed_at ?? null,
    reversedRole: r.reversed_role ?? null,
    // Mobile money sent by a tenant: the number and the name registered to it, as TYPED BY THE TENANT (not checked)
    payerPhone: r.payer_phone ?? null,
    payerName: r.payer_name ?? null,
    // Bank payment sent by a tenant: the bank and the transaction reference, as typed by the tenant (database/68)
    payerBank: r.payer_bank ?? null,
    txnRef: r.txn_ref ?? null,
    // Saved when it is confirmed: debt days it paid first, and days it added to the rental time (database/68)
    debtDays: r.debt_days == null ? null : Number(r.debt_days),
    daysAdded: r.days_added == null ? null : Number(r.days_added),
    createdAt: r.created_at,
  }),
  // A tenant reports a payment record is wrong; the landlord answers (database/65)
  payment_issues: (r) => ({
    id: r.id,
    tenantId: r.tenant_id,
    landlordId: r.landlord_id,
    receiptId: r.receipt_id ?? null,
    cashPaymentId: r.cash_payment_id ?? null,
    about: r.about,
    message: r.message,
    status: r.status, // open | resolved
    reply: r.reply ?? null,
    resolvedAt: r.resolved_at ?? null,
    createdAt: r.created_at,
  }),
  // Tenancy agreements of one tenant (file in the private "agreements" bucket)
  tenant_agreements: (r) => ({
    id: r.id,
    landlordId: r.landlord_id,
    tenantId: r.tenant_id,
    filePath: r.file_path,
    fileName: r.file_name,
    createdAt: r.created_at,
  }),
  // The tenancy agreement of a whole property (database/81): a house (propertyId) or a rental business, every room in
  // it (rentalId). Every tenant living there sees it, unless they have their own.
  property_agreements: (r) => ({
    id: r.id,
    landlordId: r.landlord_id,
    propertyId: r.property_id ?? null,
    rentalId: r.rental_id ?? null,
    filePath: r.file_path,
    fileName: r.file_name,
    createdAt: r.created_at,
  }),
  payments: (r) => ({
    id: r.id,
    landlordId: r.landlord_id,
    tenantId: r.tenant_id,
    propertyId: r.property_id,
    period: r.period,
    amount: Number(r.amount),
    amountPaid: Number(r.amount_paid ?? (r.status === 'paid' ? r.amount : 0)),
    balance: r.status === 'paid' ? 0 : Number(r.amount) - Number(r.amount_paid ?? 0), // still owed
    // Rental time this month has given (database/52): part payments give days, a full month a month
    creditedDays: Number(r.credited_days ?? 0),
    // How many days this rent month is (database/82 and 89: a calendar month, 28 to 31), fixed once it gives time.
    // null: not yet, or a month counted before calendar months (30 days)
    monthDays: r.month_days == null ? null : Number(r.month_days),
    monthCredited:
      r.month_credited ?? (r.status === 'paid' || (Number(r.amount) > 0 && Number(r.amount_paid ?? 0) * 10 >= Number(r.amount) * 6)),
    dueDate: r.due_date,
    paidAt: r.paid_at,
    method: r.method,
    reference: r.reference,
    // "overdue" is derived, not stored
    status: r.status === 'paid' ? 'paid' : r.due_date < today() ? 'overdue' : 'pending',
  }),
  notifications: (r) => ({
    id: r.id,
    tenantId: r.tenant_id,
    landlordId: r.landlord_id,
    type: r.type,
    title: r.title,
    body: r.body,
    read: r.read,
    tenantHidden: r.tenant_hidden === true, // deleted by the tenant (landlord still sees it)
    createdAt: r.created_at,
  }),
  // Tenant asks to leave their room (approved by their landlord or the main admin)
  move_out_requests: (r) => ({
    id: r.id,
    tenantId: r.tenant_id,
    landlordId: r.landlord_id,
    propertyId: r.property_id,
    userId: r.user_id,
    rating: r.rating,
    review: r.review,
    reason: r.reason,
    details: r.details,
    status: r.status, // pending | approved | declined | cancelled
    decidedRole: r.decided_role,
    decidedAt: r.decided_at,
    decisionNote: r.decision_note,
    createdAt: r.created_at,
  }),
  // Every amount received (cash or mobile money)
  payment_receipts: (r) => ({
    id: r.id,
    paymentId: r.payment_id,
    tenantId: r.tenant_id,
    landlordId: r.landlord_id,
    amount: Number(r.amount),
    method: r.method,
    reference: r.reference,
    note: r.note,
    receivedAt: r.received_at,
    createdAt: r.created_at ?? null, // the receipts of one payment are saved in the same moment (utils/paymentGroups.js)
    // When its receipt was downloaded (database/77). null = not yet: the landlord's Payments list shows a one-time
    // download button, the tenant's dashboard a card. undefined = the database update has not been run (nothing shows).
    landlordSavedAt: r.landlord_saved_at,
    tenantSavedAt: r.tenant_saved_at,
  }),
  // Utilities a landlord charges on top of rent: water, electricity, garbage collection… (database/79)
  utilities: (r) => ({
    id: r.id,
    landlordId: r.landlord_id,
    name: r.name,
    amount: Number(r.amount), // for one period: a day, a week, a month (31 days)… (frequency)
    frequency: r.frequency ?? 'monthly', // daily | weekly | monthly | quarterly | half_yearly | yearly
    methods: r.methods ?? ['mobile_money', 'cash'], // the ways tenants may pay: mobile_money | bank | cash
    rentalIds: r.rental_ids ?? [], // who pays: these rentals' rooms and these houses (both empty = every tenant)
    propertyIds: r.property_ids ?? [],
    note: r.note ?? null,
    active: r.active !== false, // paused = nobody is asked to pay it
    startsOn: r.starts_on, // days are owed from this day
    createdAt: r.created_at,
    updatedAt: r.updated_at ?? r.created_at,
  }),
  // A payment of one utility: the whole days its amount pays for (covers: 'YYYY-MM-DD/YYYY-MM-DD', days: how many;
  // a payment made before days were counted has only its months: periods 'YYYY-MM')
  utility_payments: (r) => ({
    id: r.id,
    utilityId: r.utility_id,
    landlordId: r.landlord_id,
    tenantId: r.tenant_id,
    utilityName: r.utility_name, // as it was named when paid
    amount: Number(r.amount),
    covers: (r.covers ?? []).slice().sort(),
    days: r.days == null ? null : Number(r.days),
    periods: (r.periods ?? []).slice().sort(),
    method: r.method, // mobile_money | bank | cash
    network: r.network ?? null,
    payerPhone: r.payer_phone ?? null,
    note: r.note ?? null,
    paidOn: r.paid_on,
    status: r.status, // pending | confirmed | rejected | cancelled
    submittedRole: r.submitted_role, // tenant | landlord
    reviewedRole: r.reviewed_role ?? null,
    reviewedAt: r.reviewed_at ?? null,
    rejectReason: r.reject_reason ?? null,
    // When its receipt was downloaded (as payment_receipts): null = not yet, so the one-time button shows
    landlordSavedAt: r.landlord_saved_at,
    tenantSavedAt: r.tenant_saved_at,
    createdAt: r.created_at,
  }),
  // Inbox for landlords and the main admin
  staff_notifications: (r) => ({
    id: r.id,
    type: r.type,
    title: r.title,
    body: r.body,
    url: r.url,
    read: r.read,
    createdAt: r.created_at,
  }),
}

const TABLES = Object.keys(map)
// A landlord's bank accounts, first to fourth (database/69, 83), always filled in this order
export const BANK_SLOTS = ['bank', 'bank2', 'bank3', 'bank4']
const NEWEST = { notifications: 5000, staff_notifications: 2000 } // messages: the newest are enough. Everything else: every row
const TABLE_NAMES = { payment_receipts: 'payments received', staff_notifications: 'the inbox', cash_payments: 'payments to confirm', rentals: 'rental businesses', move_out_requests: 'requests to leave', landlord_pay_accounts: 'mobile money numbers and bank accounts', payment_issues: 'payment problems', tenant_agreements: 'tenancy agreements', property_agreements: 'property tenancy agreements', utilities: 'utilities', utility_payments: 'utility payments' }
const byNewest = (field) => (a, b) => new Date(b[field]) - new Date(a[field])
// created_at of the newest row, exactly as the database wrote it (it keeps microseconds; a Date would drop them)
const newestAt = (rows) => rows.reduce((m, r) => (r.createdAt > m ? r.createdAt : m), '')
const hideError = (e) =>
  /tenant_hidden/.test(e.message) ? 'Deleting needs a database update: run database/update_existing.sql in Supabase.' : e.message
let channel = null

// ── Speed: indexes ──
// Pages look rows up for every line they show, and again whenever the clock ticks (lib/now.js). Searching a
// whole list for each lookup made pages slow as accounts grew (every tenant × every payment). So each list is
// indexed once when it changes (the getters below are cached), and a lookup is then instant.
// indexBy: the FIRST row for each key, like list.find(). groupBy: every row for each key, in list order.
const indexBy = (rows, key) => {
  const m = new Map()
  for (const r of rows) if (!m.has(r[key])) m.set(r[key], r)
  return m
}
const groupBy = (rows, key) => {
  const m = new Map()
  for (const r of rows) {
    const k = r[key]
    const list = m.get(k)
    if (list) list.push(r)
    else m.set(k, [r])
  }
  return m
}
// Newest first, reading each date once (not twice per comparison)
const newestFirst = (rows, field) =>
  rows
    .map((r) => [new Date(r[field]).getTime(), r])
    .sort((a, b) => b[0] - a[0] || 0)
    .map((p) => p[1])
// "Room 2" before "Room 10". One shared collator: localeCompare with options builds a new one on every call.
export const naturalCompare = new Intl.Collator(undefined, { numeric: true }).compare
const NONE = Object.freeze([])

// ── Speed ──
// 1. Copy of the last loaded data on this device, per account: the app opens instantly with it and
//    refreshes in the background. Removed on sign-out.
// 2. Live updates are batched: confirming one payment changes ~10 rows, which used to reload whole
//    tables 20+ times. Now each changed table reloads once, 350 ms after the changes stop.
const CACHE_VERSION = 2
const CACHED = [...TABLES, 'landlords', 'owner']
const cacheKey = (userId) => `renta:data:v${CACHE_VERSION}:${userId}`
let cachedFor = null
let saveTimer = null
const pendingReloads = new Set()
let reloadTimer = null

export const useRentalStore = defineStore('rental', {
  state: () => ({
    properties: [],
    rentals: [],
    tenants: [],
    payments: [],
    notifications: [],
    payment_receipts: [],
    staff_notifications: [], // landlord / main admin inbox
    cash_payments: [],
    landlord_pay_accounts: [],
    move_out_requests: [],
    payment_issues: [],
    tenant_agreements: [],
    property_agreements: [],
    utilities: [],
    utility_payments: [],
    landlords: [], // main admin only
    audit: [], // main admin only: activity log
    owner: null, // tenant: their landlord's contact details
    loaded: false,
    error: '',
    updatedAt: null, // when everything was last read from the database
    refreshError: '', // the last refresh failed (what is on screen is from updatedAt)
    unavailable: [], // optional tables that could not be read
    live: false, // the database is telling us about changes
  }),

  getters: {
    // ── Indexes (see "Speed: indexes" above). Rebuilt only when their list changes. ──
    propertyIndex: (s) => indexBy(s.properties, 'id'),
    rentalIndex: (s) => indexBy(s.rentals, 'id'),
    tenantIndex: (s) => indexBy(s.tenants, 'id'),
    tenantByUser: (s) => indexBy(s.tenants, 'userId'),
    tenantByProperty: (s) => indexBy(s.tenants, 'propertyId'),
    tenantsByLandlord: (s) => groupBy(s.tenants, 'landlordId'),
    propertiesByLandlord: (s) => groupBy(s.properties, 'landlordId'),
    paymentIndex: (s) => indexBy(s.payments, 'id'),
    paymentsByTenant: (s) => groupBy(s.payments, 'tenantId'),
    paymentsByProperty: (s) => groupBy(s.payments, 'propertyId'),
    paymentsByLandlord: (s) => groupBy(s.payments, 'landlordId'),
    receiptsByTenant: (s) => groupBy(s.payment_receipts, 'tenantId'),
    receiptsByPayment: (s) => groupBy(s.payment_receipts, 'paymentId'),
    receiptIndex: (s) => indexBy(s.payment_receipts, 'id'),
    cashByTenant: (s) => groupBy(s.cash_payments, 'tenantId'),
    // A tenant's latest receipt time
    lastReceiptAt: (s) => {
      const m = new Map()
      for (const r of s.payment_receipts) {
        if (!r.receivedAt) continue
        const prev = m.get(r.tenantId)
        if (prev === undefined || r.receivedAt > prev) m.set(r.tenantId, r.receivedAt)
      }
      return m
    },
    // A tenant's notifications, newest first
    notificationsIndex: (s) => {
      const m = groupBy(s.notifications, 'tenantId')
      for (const [k, list] of m) m.set(k, newestFirst(list, 'createdAt'))
      return m
    },
    // Rooms of each rental, in natural order (Room 2 before Room 10)
    roomsIndex: (s) => {
      const m = groupBy(s.properties, 'rentalId')
      for (const list of m.values()) list.sort((a, b) => naturalCompare(a.name, b.name))
      return m
    },

    propertyById() {
      const m = this.propertyIndex
      return (id) => m.get(id)
    },
    rentalById() {
      const m = this.rentalIndex
      return (id) => m.get(id)
    },
    paymentById() {
      const m = this.paymentIndex
      return (id) => m.get(id)
    },
    // Rooms of a rental, in natural order (Room 2 before Room 10)
    roomsOf() {
      const m = this.roomsIndex
      return (rentalId) => (m.get(rentalId) ?? NONE).slice()
    },
    // "Room 3 · Kira Rentals" for rooms, the plain name for houses
    placeName() {
      const props = this.propertyIndex
      const rentals = this.rentalIndex
      return (id) => {
        const p = props.get(id)
        if (!p) return '—'
        const r = p.rentalId && rentals.get(p.rentalId)
        return r ? `${p.name} · ${r.name}` : p.name
      }
    },
    tenantById() {
      const m = this.tenantIndex
      return (id) => m.get(id)
    },
    tenantForUser() {
      const m = this.tenantByUser
      return (userId) => m.get(userId)
    },
    tenantForProperty() {
      const m = this.tenantByProperty
      return (propertyId) => m.get(propertyId)
    },
    currentTenants: (s) => s.tenants.filter((t) => t.propertyId),
    formerTenants: (s) =>
      s.tenants.filter((t) => !t.propertyId).sort((a, b) => (b.endedAt ?? '').localeCompare(a.endedAt ?? '')),

    // One entry per PERSON who has at least one ended stay; their stays newest first.
    // status 'active' = renting again right now.
    tenantRecords(s) {
      const byPerson = new Map()
      for (const t of s.tenants) {
        if (!byPerson.has(t.personId)) byPerson.set(t.personId, [])
        byPerson.get(t.personId).push(t)
      }
      const stayDate = (t) => t.endedAt ?? t.leaseStart ?? t.createdAt ?? ''
      return [...byPerson.values()]
        .filter((stays) => stays.some((t) => !t.propertyId))
        .map((stays) => {
          // current stay first, then most recent
          stays.sort((a, b) => Number(Boolean(b.propertyId)) - Number(Boolean(a.propertyId)) || stayDate(b).localeCompare(stayDate(a)))
          const current = stays.find((t) => t.propertyId) ?? null
          const latest = current ?? stays[0]
          return {
            personId: latest.personId,
            name: latest.name,
            email: latest.email,
            phone: latest.phone,
            status: current ? 'active' : 'former',
            current,
            latestEnded: stays.find((t) => !t.propertyId),
            stays,
          }
        })
        .sort((a, b) => stayDate(b.latestEnded).localeCompare(stayDate(a.latestEnded)))
    },

    paymentsForTenant() {
      const m = this.paymentsByTenant
      return (tenantId) => (m.get(tenantId) ?? NONE).slice().sort((a, b) => b.period.localeCompare(a.period))
    },
    duesForTenant() {
      const m = this.paymentsByTenant
      return (tenantId) => (m.get(tenantId) ?? NONE).filter((p) => p.status !== 'paid').sort((a, b) => a.dueDate.localeCompare(b.dueDate))
    },
    // Paid / Part paid / Not paid: the same answer on every page (utils/payState.js)
    payStateFor() {
      const tenants = this.tenantIndex
      const props = this.propertyIndex
      const pays = this.paymentsByTenant
      return (tenantId) => {
        const t = tenants.get(tenantId)
        if (!t) return null
        const rent = Number(props.get(t.propertyId)?.rent ?? 0)
        return payState(t, pays.get(tenantId) ?? NONE, rent, timeNow())
      }
    },
    // Every unpaid month of every tenant: { tenantId, landlordId, propertyId, amount, from }. Adding the amounts up
    // gives the unpaid rent shown everywhere. Someone who moved out: the months charged to them and never paid.
    unpaidMonths(s) {
      const stateOf = this.payStateFor
      const pays = this.paymentsByTenant
      return s.tenants.flatMap((t) => {
        const months = t.propertyId
          ? stateOf(t.id).months
          : (pays.get(t.id) ?? NONE).filter((p) => p.status !== 'paid' && p.balance > 0).map((p) => ({ amount: p.balance, from: p.dueDate, propertyId: p.propertyId }))
        return months.map((m) => ({ tenantId: t.id, landlordId: t.landlordId, propertyId: m.propertyId ?? t.propertyId, amount: m.amount, from: m.from }))
      })
    },
    cashForTenant() {
      const m = this.cashByTenant
      return (tenantId) => (m.get(tenantId) ?? NONE).slice().sort(byNewest('createdAt'))
    },
    pendingMoveOuts: (s) => s.move_out_requests.filter((r) => r.status === 'pending').sort(byNewest('createdAt')),
    // Tenant: their latest request to leave
    myMoveOut: (s) => (userId) => s.move_out_requests.filter((r) => r.userId === userId).sort(byNewest('createdAt'))[0] ?? null,
    pendingCash: (s) => s.cash_payments.filter((c) => c.status === 'pending').sort(byNewest('createdAt')),

    // ── Utilities (database/79) ──
    utilityIndex: (s) => indexBy(s.utilities, 'id'),
    utilityPaymentIndex: (s) => indexBy(s.utility_payments, 'id'),
    utilityPaymentsByUtility: (s) => groupBy(s.utility_payments, 'utilityId'),
    utilityPaymentsByTenant: (s) => groupBy(s.utility_payments, 'tenantId'),
    utilitiesByLandlord: (s) => groupBy(s.utilities, 'landlordId'),
    utilityById() {
      const m = this.utilityIndex
      return (id) => m.get(id)
    },
    // A landlord's utilities (tenant: the ones they pay): on first, then A–Z
    utilitiesOf() {
      const m = this.utilitiesByLandlord
      return (landlordId) =>
        (landlordId ? (m.get(landlordId) ?? NONE) : this.utilities)
          .slice()
          .sort((a, b) => Number(b.active) - Number(a.active) || naturalCompare(a.name, b.name))
    },
    // Payments of a utility, newest first (only one tenant's when tenantId is given)
    utilityPaymentsFor() {
      const m = this.utilityPaymentsByUtility
      return (utilityId, tenantId = null) =>
        newestFirst((m.get(utilityId) ?? NONE).filter((p) => !tenantId || p.tenantId === tenantId), 'createdAt')
    },
    // The tenants renting now who pay a utility, by house name
    payersOf() {
      const props = this.propertyIndex
      const byLandlord = this.tenantsByLandlord
      const place = this.placeName
      return (u) =>
        u
          ? (byLandlord.get(u.landlordId) ?? NONE)
              .filter((t) => t.propertyId && utilityApplies(u, props.get(t.propertyId)))
              .sort((a, b) => naturalCompare(place(a.propertyId), place(b.propertyId)))
          : []
    },
    // Tenant payments of utilities the landlord has not checked yet, newest first
    pendingUtilityPayments: (s) => newestFirst(s.utility_payments.filter((p) => p.status === 'pending'), 'createdAt'),
    // Day of a tenant's latest payment received ('YYYY-MM-DD')
    lastPaidOn() {
      const m = this.lastReceiptAt
      return (tenantId) => {
        const last = m.get(tenantId)
        return last ? isoDay(last) : null
      }
    },
    // ── Tenancy agreements of whole properties (database/81) ──
    // The rows of a place's own agreement: { propertyId } a house, { rentalId } a rental business (every room)
    placeAgreementRows: (s) => (place) =>
      place?.rentalId
        ? s.property_agreements.filter((a) => a.rentalId === place.rentalId)
        : place?.propertyId
          ? s.property_agreements.filter((a) => a.propertyId === place.propertyId)
          : [],
    // The place whose agreement a tenant living there sees: the rental of their room, or their house. null: not
    // living anywhere now. { propertyId } | { rentalId }, with its name.
    agreementPlaceOf() {
      return (tenantId) => {
        const t = this.tenantById(tenantId)
        const p = t?.propertyId ? this.propertyById(t.propertyId) : null
        if (!t?.propertyId) return null
        if (p?.rentalId) return { rentalId: p.rentalId, name: this.rentalById(p.rentalId)?.name ?? 'the rental' }
        return { propertyId: t.propertyId, name: p?.name ?? 'the house' }
      }
    },
    // Their current rent month: end, days left, debt days, days paid for (see utils/rentCycle.js)
    cycleFor() {
      return (tenantId) => rentCycle(this.tenantById(tenantId), this.lastPaidOn(tenantId), timeNow())
    },
    // Mobile money numbers of a landlord (tenant: their landlord's), MTN first, then Airtel
    payAccountsOf: (s) => (landlordId) =>
      s.landlord_pay_accounts
        .filter((a) => !BANK_SLOTS.includes(a.network) && (!landlordId || a.landlordId === landlordId))
        .sort((a, b) => ['mtn', 'airtel'].indexOf(a.network) - ['mtn', 'airtel'].indexOf(b.network)),
    // A landlord's bank accounts (tenant: their landlord's): none to four, the first first (database/69, 83)
    bankAccountsOf: (s) => (landlordId) =>
      s.landlord_pay_accounts
        .filter((a) => BANK_SLOTS.includes(a.network) && (!landlordId || a.landlordId === landlordId))
        .sort((a, b) => BANK_SLOTS.indexOf(a.network) - BANK_SLOTS.indexOf(b.network)),
    // A landlord's first bank account, or null
    bankAccountOf() {
      return (landlordId) => this.bankAccountsOf(landlordId)[0] ?? null
    },
    notificationsForTenant() {
      const m = this.notificationsIndex
      return (tenantId) => (m.get(tenantId) ?? NONE).slice()
    },

    stats(s) {
      const occupied = new Set(s.tenants.map((t) => t.propertyId).filter(Boolean))
      const month = today().slice(0, 7)
      const thisMonth = s.payments.filter((p) => p.period === month)
      return {
        properties: s.properties.length,
        occupied: s.properties.filter((p) => occupied.has(p.id)).length,
        vacant: s.properties.filter((p) => !occupied.has(p.id)).length,
        collected: thisMonth.reduce((sum, p) => sum + p.amountPaid, 0),
        expected: thisMonth.reduce((sum, p) => sum + p.amount, 0),
        outstanding: this.unpaidMonths.reduce((sum, m) => sum + m.amount, 0),
        overdue: s.payments.filter((p) => p.status === 'overdue').length,
      }
    },
  },

  actions: {
    // ── Loading ──────────────────────────────────────────────
    async load() {
      this.error = ''
      const auth = useAuthStore()
      if (auth.isSuperadmin) {
        try {
          localStorage.removeItem(cacheKey(auth.user?.id)) // a copy an earlier version saved here
        } catch {
          /* storage blocked */
        }
      }
      // Show this device's last copy straight away (if any), then refresh it below. Never for the main admin:
      // every number on their pages comes from the database.
      if (!this.loaded && !auth.isSuperadmin && this.hydrate(auth.user?.id)) this.loaded = true
      try {
        // Newer, optional tables (receipts, inbox) must never stop the app from loading
        const OPTIONAL = new Set(['payment_receipts', 'staff_notifications', 'cash_payments', 'rentals', 'move_out_requests', 'landlord_pay_accounts', 'payment_issues', 'tenant_agreements', 'property_agreements', 'utilities', 'utility_payments'])
        const missing = []
        const loadTable = (t) =>
          OPTIONAL.has(t)
            ? this.reload(t).catch((e) => {
                console.warn(`[renta] ${t} unavailable (database update not run yet?): ${e.message}`)
                missing.push(TABLE_NAMES[t] ?? t)
              })
            : this.reload(t)
        await Promise.all([
          ...TABLES.map(loadTable),
          auth.isSuperadmin && this.loadLandlords(),
          auth.isSuperadmin &&
            this.loadAudit().catch((e) => {
              console.warn(`[renta] activity log unavailable: ${e.message}`)
              missing.push('the activity log')
            }),
        ])
        this.unavailable = missing
        this.updatedAt = Date.now()
        this.refreshError = ''
        if (auth.isTenant) await this.loadOwner()
        this.loaded = true
        this.saveCache()
      } catch (e) {
        // Already showing this device's copy (e.g. weak signal): keep it on screen instead of an error
        if (cachedFor && this.loaded) console.warn(`[renta] refresh failed, showing saved data: ${e.message}`)
        else this.error = e.message
      }
    },

    // Main admin: read everything again. If that fails, what is on screen stays, and says how old it is.
    async refresh() {
      if (!this.loaded) return this.load()
      await this.load()
      if (this.error) {
        this.refreshError = this.error
        this.error = ''
      }
    },

    async reload(table) {
      const rows = await fetchAll(() => supabase.from(table).select('*').order('created_at', { ascending: false }).order('id'), NEWEST[table])
      this[table] = rows.map(map[table])
      this.saveCache()
    },

    // Reload a table once after a burst of live changes (see "Speed" above)
    queueReload(...tables) {
      tables.forEach((t) => pendingReloads.add(t))
      clearTimeout(reloadTimer)
      reloadTimer = setTimeout(() => {
        const list = [...pendingReloads]
        pendingReloads.clear()
        list.forEach((t) => (t === 'admin_audit' ? this.loadAudit() : this.reload(t)).catch(() => {}))
      }, 350)
    },

    // This device's saved copy for the signed-in account
    hydrate(userId) {
      if (!userId) return false
      try {
        const saved = JSON.parse(localStorage.getItem(cacheKey(userId)) || 'null')
        if (!saved || saved.role !== useAuthStore().role) return false
        for (const k of CACHED) if (k in saved.data) this[k] = saved.data[k]
        cachedFor = userId
        return true
      } catch {
        return false
      }
    },
    saveCache() {
      const auth = useAuthStore()
      const userId = auth.user?.id
      if (!userId || !this.loaded || auth.isSuperadmin) return
      clearTimeout(saveTimer)
      saveTimer = setTimeout(() => {
        try {
          const data = Object.fromEntries(CACHED.map((k) => [k, this[k]]))
          localStorage.setItem(cacheKey(userId), JSON.stringify({ role: auth.role, at: Date.now(), data }))
          cachedFor = userId
        } catch {
          /* storage full or blocked: the app still works, it just loads from the network */
        }
      }, 800)
    },
    forgetCache() {
      clearTimeout(saveTimer)
      try {
        if (cachedFor) localStorage.removeItem(cacheKey(cachedFor))
        // Any other account's copy on this device goes too (shared phones)
        for (const k of Object.keys(localStorage)) if (k.startsWith('renta:data:')) localStorage.removeItem(k)
      } catch {
        /* storage blocked */
      }
      cachedFor = null
    },

    // Tenant: contact details of the landlord they're connected to.
    async loadOwner() {
      const landlordId = this.tenantForUser(useAuthStore().user?.id)?.landlordId
      this.owner = landlordId
        ? must(await supabase.from('profiles').select('full_name, email, phone').eq('id', landlordId).maybeSingle())
        : null
    },

    // ── Main admin ───────────────────────────────────────────
    async loadLandlords() {
      const rows = await fetchAll(() => supabase.from('profiles').select('*').eq('role', 'landlord').order('created_at', { ascending: false }).order('id'))
      // The permanent free account (ngumisiriza@gmail.com) is always listed first
      const permanent = (r) => r.subscription_exempt === true || String(r.email ?? '').toLowerCase() === 'ngumisiriza@gmail.com'
      this.landlords = rows
        .map((r) => ({
          id: r.id,
          name: r.full_name,
          email: r.email,
          phone: r.phone,
          active: r.active,
          createdAt: r.created_at,
          subscriptionUntil: r.subscription_until ?? null,
          subscriptionClock: r.subscription_clock ?? null, // for counting only, never shown
          subscriptionPlan: r.subscription_plan ?? null,
          subscriptionTier: r.subscription_tier ?? null,
          subscriptionExempt: permanent(r),
          plannedUnits: r.planned_units ?? null, // business size given at first sign-in
          billingCode: r.billing_code ?? null,
        }))
        .sort((a, b) => Number(b.subscriptionExempt) - Number(a.subscriptionExempt))
    },

    // Returns { id }. The landlord's first sign-in needs only their email or phone (no code).
    async createLandlord({ name, email, phone }) {
      const res = await api('/api/admin/landlords', { name: titleCase(name), email, phone })
      await this.loadLandlords()
      return res
    },

    // Tenant accounts that aren't renting anything right now (deletable by the main admin)
    async loadInactiveTenantAccounts() {
      const rows = await fetchAll(() => supabase.from('profiles').select('id, email, full_name, phone, created_at').eq('role', 'tenant').order('created_at', { ascending: false }).order('id'))
      const renting = new Set(this.tenants.filter((t) => t.userId && t.propertyId).map((t) => t.userId))
      return rows
        .filter((r) => !renting.has(r.id))
        .map((r) => ({
          id: r.id,
          email: r.email,
          name: r.full_name,
          phone: r.phone,
          createdAt: r.created_at,
          formerTenant: this.tenants.some((t) => t.userId === r.id),
        }))
    },

    // Main admin: permanently delete an inactive account (suspended landlord or tenant without a rental)
    // opts.force: Danger zone, delete ANY landlord / tenant account (typed confirmation in the page)
    async deleteUser(id, opts = {}) {
      await api(`/api/admin/users/${id}`, opts, 'DELETE')
      await this.load()
    },

    // changes: { name?, phone?, resetPassword?, active? }
    // With resetPassword: their next sign-in is a first sign-in again (email or phone, then a new password)
    async updateLandlord(id, changes) {
      const res = await api(`/api/admin/landlords/${id}`, changes, 'PATCH')
      await this.loadLandlords()
      return res
    },

    // ── Main admin console: every change is checked + logged by the database ──
    async loadAudit() {
      const rows = must(await supabase.from('admin_audit').select('*').order('created_at', { ascending: false }).limit(300))
      this.audit = rows.map((r) => ({
        id: r.id,
        action: r.action,
        targetType: r.target_type,
        targetId: r.target_id,
        summary: r.summary,
        createdAt: r.created_at,
      }))
    },
    async adminRpc(fn, args, reload = []) {
      const { data, error } = await supabase.rpc(fn, args)
      if (error) {
        if (/could not find the function|does not exist/i.test(error.message)) throw new Error(NEEDS_DB_UPDATE)
        throw new Error(error.message)
      }
      await Promise.all([...reload.map((t) => this.reload(t).catch(() => {})), this.loadAudit().catch(() => {})])
      return data
    },
    // Logs something done through the server (register / suspend / delete a landlord…)
    adminNote(action, type, id, summary) {
      return this.adminRpc('admin_note', { p_action: action, p_type: type, p_id: id ?? null, p_summary: summary }).catch(() => {})
    },
    adminUpdateProperty(id, { name, location, rent }) {
      return this.adminRpc('admin_update_property', { p_id: id, p_name: titleCase(name), p_location: location ?? '', p_rent: Math.round(Number(rent) || 0) }, ['properties'])
    },
    adminDeleteProperty(id) {
      return this.adminRpc('admin_delete_property', { p_id: id }, ['properties'])
    },
    adminUpdateTenant(id, { name, phone, email }) {
      return this.adminRpc('admin_update_tenant', { p_id: id, p_name: titleCase(name), p_phone: phone ?? '', p_email: email ?? '' }, ['tenants'])
    },
    adminEndTenancy(id, reason) {
      return this.adminRpc('admin_end_tenancy', { p_id: id, p_reason: reason ?? '' }, ['tenants', 'move_out_requests', 'notifications'])
    },
    // Archive everything, then delete every landlord + tenant (the server checks it's the main admin)
    async clearPlatform({ confirm, note }) {
      const res = await api('/api/admin/clear', { confirm, note })
      await this.load()
      return res
    },
    // Archives: list (without the big data), and one archive's full copy
    async loadArchives() {
      const { data, error } = await supabase.from('platform_archives').select('id, note, counts, created_at').order('created_at', { ascending: false })
      if (error) throw new Error(/does not exist|schema cache/i.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      return data.map((r) => ({ id: r.id, note: r.note, counts: r.counts ?? {}, createdAt: r.created_at }))
    },
    async loadArchive(id) {
      return must(await supabase.from('platform_archives').select('*').eq('id', id).maybeSingle())
    },
    adminBroadcast({ audience, landlordId, message }) {
      return this.adminRpc('admin_broadcast', { p_audience: audience, p_landlord: landlordId || null, p_message: message.trim() }, ['notifications'])
    },

    subscribe() {
      if (channel) return
      channel = supabase.channel('renta-live')
      for (const table of ['notifications', 'payments', 'tenants', 'staff_notifications', 'cash_payments', 'properties', 'rentals', 'move_out_requests', 'landlord_pay_accounts', 'payment_issues', 'tenant_agreements', 'property_agreements', 'utilities', 'utility_payments']) {
        channel.on('postgres_changes', { event: '*', schema: 'public', table }, () => {
          this.queueReload(table)
          if (table === 'payments') this.queueReload('payment_receipts') // receipts change with payments
          if (table === 'payments' || table === 'cash_payments') this.queueReload('tenants') // rental time moves with payments
          // A tenant moved to another room (database/86): their room, its rental, utilities and agreement come with it
          if (table === 'tenants' && useAuthStore().isTenant) this.queueReload('properties', 'rentals', 'utilities', 'property_agreements')
        })
      }
      if (useAuthStore().isSuperadmin) {
        channel.on('postgres_changes', { event: '*', schema: 'public', table: 'admin_audit' }, () => this.queueReload('admin_audit'))
      }
      channel.subscribe((status) => {
        const was = this.live
        this.live = status === 'SUBSCRIBED'
        if (this.live && !was && this.loaded && useAuthStore().isSuperadmin) this.refresh() // what changed while not connected
      })
    },

    clear() {
      if (channel) supabase.removeChannel(channel)
      channel = null
      clearTimeout(reloadTimer)
      pendingReloads.clear()
      this.forgetCache()
      this.$reset()
    },

    // ── Tenant actions ───────────────────────────────────────
    // Marked read straight away on screen; put back if the database refuses.
    async markNotificationRead(id) {
      const n = this.notifications.find((x) => x.id === id)
      if (!n || n.read) return
      n.read = true
      const { error } = await supabase.from('notifications').update({ read: true }).eq('id', id)
      if (error) {
        n.read = false
        throw error
      }
    },

    // Tenant opened the app: rent status notification (the database sends at most one a day).
    async checkRentStatus() {
      try {
        const { error } = await supabase.rpc('check_rent_status')
        if (error) throw error
        await this.reload('notifications')
      } catch (e) {
        console.warn('[renta] rent status check skipped:', e.message)
      }
    },

    // Tenant deletes a notification: hidden for them only.
    hideNotification(id) {
      return this.hideNotifications([id])
    },
    // Several at once (chosen by press and hold), 100 per request; each part leaves the screen once saved
    async hideNotifications(ids) {
      for (let i = 0; i < ids.length; i += 100) {
        const part = ids.slice(i, i + 100)
        const { error } = await supabase.from('notifications').update({ tenant_hidden: true, read: true }).in('id', part)
        if (error) throw new Error(hideError(error))
        const gone = new Set(part)
        this.notifications = this.notifications.filter((x) => !gone.has(x.id))
      }
      this.saveCache()
    },
    // Every notification of this stay, up to the newest one on screen (one that arrives meanwhile is kept)
    async hideAllNotifications(tenantId) {
      const before = newestAt(this.notifications.filter((n) => n.tenantId === tenantId && !n.tenantHidden))
      if (!before) return
      const { error } = await supabase
        .from('notifications')
        .update({ tenant_hidden: true, read: true })
        .eq('tenant_id', tenantId)
        .eq('tenant_hidden', false)
        .lte('created_at', before)
      if (error) throw new Error(hideError(error))
      this.notifications = this.notifications.filter((n) => !(n.tenantId === tenantId && n.createdAt <= before))
      this.saveCache()
    },

    async markAllRead(tenantId) {
      must(await supabase.from('notifications').update({ read: true }).eq('tenant_id', tenantId).eq('read', false))
      this.notifications.filter((n) => n.tenantId === tenantId).forEach((n) => (n.read = true))
    },


    // ── Owner actions ────────────────────────────────────────
    // The landlord's package limits how many houses + rooms they can have (the database checks it too)
    checkUnitLimit(adding = 1) {
      const limit = useBillingStore().unitLimit
      if (limit == null) return
      const have = this.properties.length
      if (have + adding > limit) {
        const left = Math.max(0, limit - have)
        throw new Error(
          `Your Small scale package covers up to ${limit} houses and rooms. You have ${have}` +
            `${left ? `, so you can add ${left} more` : ''}. Upgrade to Big scale on the Subscription page to add more.`,
        )
      }
    },

    async addProperty(data) {
      this.checkUnitLimit(1)
      const row = must(
        await supabase.from('properties').insert({ ...data, name: titleCase(data.name), location: titleCase(data.location) }).select().single(),
      )
      this.properties.unshift(map.properties(row))
    },

    async deleteProperty(id) {
      const files = this.property_agreements.filter((a) => a.propertyId === id).map((a) => a.filePath)
      must(await supabase.from('properties').delete().eq('id', id))
      // Its agreement's rows went with it (database/81); its file goes too
      if (files.length) await supabase.storage.from('agreements').remove(files).catch(() => {})
      await this.load()
    },

    // Rename a house / room or change its rent: changes { name?, rent?, type?, bedrooms?, bathrooms?, location? }
    async updateProperty(id, changes) {
      if (changes.name) changes = { ...changes, name: titleCase(changes.name) }
      if (changes.location) changes = { ...changes, location: titleCase(changes.location) }
      const row = must(await supabase.from('properties').update(changes).eq('id', id).select().single())
      const p = this.properties.find((x) => x.id === id)
      if (p) Object.assign(p, map.properties(row))
    },

    // ── Rentals (a business with several rooms) ──
    // rooms: [{ name, rent }] — each becomes a property linked to the rental
    async addRental({ name, location, type, rooms }) {
      if (!rooms?.length) throw new Error('Add at least one room.')
      this.checkUnitLimit(rooms.length)
      const { data, error } = await supabase
        .from('rentals')
        .insert({ name: titleCase(name), location: titleCase(location), type })
        .select()
        .single()
      if (error) throw new Error(/rentals|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      const rental = map.rentals(data)
      try {
        await this.addRooms(rental.id, rooms, { location, type })
      } catch (e) {
        await supabase.from('rentals').delete().eq('id', rental.id) // don't leave an empty rental behind
        throw e
      }
      this.rentals.unshift(rental)
      return rental
    },

    async addRooms(rentalId, rooms, defaults = null) {
      if (!defaults) this.checkUnitLimit(rooms.length) // addRental already checked
      const r = defaults ?? this.rentalById(rentalId)
      const rows = must(
        await supabase
          .from('properties')
          .insert(
            rooms.map((x) => ({
              rental_id: rentalId,
              name: titleCase(x.name),
              rent: Math.round(Number(x.rent) || 0),
              location: titleCase(r?.location) || '—',
              type: r?.type || 'Rooms',
              bedrooms: 1,
              bathrooms: 1,
            })),
          )
          .select(),
      )
      this.properties.push(...rows.map(map.properties))
    },

    async updateRental(id, changes) {
      if (changes.name) changes = { ...changes, name: titleCase(changes.name) }
      if (changes.location) changes = { ...changes, location: titleCase(changes.location) }
      const row = must(await supabase.from('rentals').update(changes).eq('id', id).select().single())
      const r = this.rentals.find((x) => x.id === id)
      if (r) Object.assign(r, map.rentals(row))
      // keep the rooms' location in step with the rental
      if (changes.location !== undefined) {
        must(await supabase.from('properties').update({ location: changes.location }).eq('rental_id', id))
        this.properties.filter((p) => p.rentalId === id).forEach((p) => (p.location = changes.location))
      }
    },

    // Same rent for every room
    async setRentalRent(id, rent) {
      must(await supabase.from('properties').update({ rent: Math.round(Number(rent)) }).eq('rental_id', id))
      this.properties.filter((p) => p.rentalId === id).forEach((p) => (p.rent = Math.round(Number(rent))))
    },

    async deleteRental(id) {
      if (this.roomsOf(id).some((p) => this.tenantForProperty(p.id))) {
        throw new Error('Some rooms still have tenants. End those tenancies first.')
      }
      const rooms = new Set(this.roomsOf(id).map((p) => p.id))
      const files = this.property_agreements.filter((a) => a.rentalId === id || rooms.has(a.propertyId)).map((a) => a.filePath)
      must(await supabase.from('rentals').delete().eq('id', id))
      // Its agreement's rows went with it (database/81); its file goes too
      if (files.length) await supabase.storage.from('agreements').remove(files).catch(() => {})
      await this.load()
    },

    async addTenant({ name, email, phone, propertyId, managedByLandlord = false }) {
      const row = must(
        await supabase
          .from('tenants')
          .insert({
            full_name: titleCase(name),
            email: email?.trim().toLowerCase() || null,
            phone: phone || null,
            property_id: propertyId || null,
            // Rental time (lease dates) is set by the database when rent is paid, never from the browser
            ...(managedByLandlord ? { managed_by_landlord: true } : {}),
          })
          .select()
          .single(),
      )
      const tenant = map.tenants(row)
      this.tenants.unshift(tenant)
      return tenant
    },

    // Owner: new 6-character code (valid 20 min) the tenant enters to connect their account.
    async newConnectCode(tenantId) {
      const { code, expires_at } = must(await supabase.rpc('new_connect_code', { p_tenant_id: tenantId }))
      const t = this.tenants.find((x) => x.id === tenantId)
      if (t) Object.assign(t, { connectCode: code, connectCodeExpiresAt: expires_at })
      return { code, expiresAt: expires_at }
    },

    // Tenant: connect this account to the landlord's tenant record.
    async redeemConnectCode(code) {
      must(await supabase.rpc('redeem_connect_code', { p_code: code })) // the database also sends a welcome
      await this.load()
      await this.checkRentStatus()
    },

    // Tenant: move into the room whose QR code / 8-digit code this is. Answers { status } (see claimProblem in
    // lib/roomCode.js); 'ok' → their home is loaded. The database sends the welcome and tells the landlord.
    async claimRoom(code) {
      const { data, error } = await supabase.rpc('claim_room', { p_code: String(code) })
      if (error) throw new Error(/claim_room|schema cache|function/i.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      if (data?.status === 'ok') {
        await this.load()
        await this.checkRentStatus()
      }
      return data ?? { status: 'error' }
    },

    // ── Main admin: QR stickers (database/71) ──
    // Every batch and sticker: { batches: [{ id, size, createdAt, used }], stickers: Map(code → { batch, seq, propertyId, … }) }
    async loadStickers() {
      const [batches, stickers] = await Promise.all([
        fetchAll(() => supabase.from('room_sticker_batches').select('id, size, created_at').order('id')),
        fetchAll(() => supabase.from('room_stickers').select('id:code, batch_id, seq, property_id, assigned_at, retired_at').order('code')),
      ]).catch((e) => {
        throw new Error(/room_sticker|schema cache|does not exist/i.test(e.message) ? NEEDS_DB_UPDATE : e.message)
      })
      const used = new Map()
      for (const s of stickers) if (s.property_id || s.retired_at) used.set(s.batch_id, (used.get(s.batch_id) ?? 0) + 1)
      return {
        batches: batches.map((b) => ({ id: b.id, size: b.size, createdAt: b.created_at, used: used.get(b.id) ?? 0 })).reverse(),
        stickers: new Map(stickers.map((s) => [s.id, { code: s.id, batch: s.batch_id, seq: s.seq, propertyId: s.property_id, assignedAt: s.assigned_at, retiredAt: s.retired_at }])),
      }
    },
    // One sticker by its code (scanned), or null when the code isn't a sticker
    async stickerByCode(code) {
      const { data, error } = await supabase.from('room_stickers').select('code, batch_id, seq, property_id, assigned_at, retired_at').eq('code', code).maybeSingle()
      if (error) throw new Error(/room_sticker|schema cache|does not exist/i.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      return data && { code: data.code, batch: data.batch_id, seq: data.seq, propertyId: data.property_id, assignedAt: data.assigned_at, retiredAt: data.retired_at }
    },
    async batchCodes(batchId) {
      const rows = await fetchAll(() => supabase.from('room_stickers').select('id:code, seq').eq('batch_id', batchId).order('seq'))
      return rows.map((r) => r.id)
    },
    // Give a blank sticker its room. After this the sticker is locked to that room.
    async setSticker(code, propertyId) {
      const { data, error } = await supabase.rpc('admin_set_sticker', { p_code: code, p_property_id: propertyId })
      if (error) throw new Error(/admin_set_sticker|schema cache|function/i.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      this.setRoomCode(propertyId, data.roomCode, data.roomCodeAt)
      return data
    },
    async refreshRoomCodes() {
      const rows = await fetchAll(() => supabase.from('properties').select('id, room_code, room_code_at').order('id'))
      for (const r of rows) this.setRoomCode(r.id, r.room_code, r.room_code_at)
    },
    setRoomCode(propertyId, code, at) {
      const p = this.propertyIndex.get(propertyId)
      if (p) Object.assign(p, { roomCode: code ?? null, roomCodeAt: at ?? null })
    },

    // Moves the tenant to Records: frees the house, remembers it, keeps all their history.
    // Landlord: delete a tenant for good: the tenant record and everything recorded for it (rent months,
    // payments, receipts, notices, requests to leave). The tenant's own app login, if any, is not deleted:
    // it is simply no longer linked to this landlord. (To keep the history, end the tenancy instead.)
    async deleteTenant(tenantId) {
      const rows = must(await supabase.from('tenants').delete().eq('id', tenantId).select('id'))
      if (!rows?.length) throw new Error('This tenant could not be deleted. Refresh the page and try again.')
      this.tenants = this.tenants.filter((x) => x.id !== tenantId)
      for (const table of ['payments', 'payment_receipts', 'cash_payments', 'notifications', 'move_out_requests']) {
        if (Array.isArray(this[table])) this[table] = this[table].filter((x) => x.tenantId !== tenantId)
      }
      this.saveCache()
    },

    async endTenancy(tenantId) {
      const t = this.tenants.find((x) => x.id === tenantId)
      const row = must(
        await supabase
          .from('tenants')
          .update({ property_id: null, last_property_id: t?.propertyId ?? null, ended_at: new Date().toISOString() })
          .eq('id', tenantId)
          .select()
          .single(),
      )
      if (t) Object.assign(t, map.tenants(row))
    },

    // Landlord (or the main admin): move a current tenant to another empty house or room of the same landlord
    // (database/86). The same tenancy: paid time, rent months, receipts and payments stay. The tenant is told.
    // → { from, to, rent }
    async moveTenant(tenantId, propertyId) {
      const { data, error } = await supabase.rpc('move_tenant', { p_tenant_id: tenantId, p_property_id: propertyId })
      if (error) throw new Error(/move_tenant|could not find the function|schema cache/i.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      const t = this.tenants.find((x) => x.id === tenantId)
      if (t) t.propertyId = propertyId
      this.saveCache()
      this.queueReload('tenants', 'notifications')
      if (useAuthStore().isSuperadmin) this.queueReload('admin_audit')
      return data
    },

    // Brings a former tenant back as a NEW stay (fresh history). Old stays remain in Records.
    async readdTenant(formerId, { email, name, phone, propertyId, leaseStart, leaseEnd }) {
      const newId = must(
        await supabase.rpc('readd_tenant', {
          p_former_id: formerId,
          p_property_id: propertyId,
          p_full_name: titleCase(name),
          p_email: email ?? '',
          p_phone: phone ?? '',
          p_lease_start: leaseStart || null,
          p_lease_end: leaseEnd || null,
        }),
      )
      await this.reload('tenants')
      return this.tenantById(newId)
    },

    // tenantIds: array of tenant ids, or 'all'. Every notification is titled "Renta UG";
    // the stored title is the sender line, e.g. "From John Mukasa (Landlord)".
    async sendNotification({ tenantIds, body }) {
      const ids = tenantIds === 'all' ? this.tenants.filter((t) => t.propertyId).map((t) => t.id) : tenantIds
      if (!ids.length) throw new Error('No tenants to notify.')
      if (!body?.trim()) throw new Error('Write a message first.')
      const title = landlordSenderLine()
      const type = 'general'
      must(await supabase.from('notifications').insert(ids.map((tenant_id) => ({ tenant_id, type, title, body }))))
      await this.reload('notifications')
    },

    // Landlord records cash. The database applies it to the oldest unpaid rent first and confirms
    // to the tenant only when a month's rent is fully paid. Returns { applied, balance_after, parts }.
    async recordCashPayment({ tenantId, amount, receivedAt, note }) {
      const result = must(
        await supabase.rpc('record_cash_payment', {
          p_tenant_id: tenantId,
          p_amount: Math.round(Number(amount)),
          p_received_at: receivedAt ? new Date(`${receivedAt}T12:00:00`).toISOString() : new Date().toISOString(),
          p_note: note || null,
        }),
      )
      await Promise.all([this.reload('payments'), this.reload('payment_receipts'), this.reload('notifications')])
      return result
    },

    // Landlord: correct a payment of a tenant without a smartphone (amount, date, method, note).
    // The database recalculates the rent month and the rental time (database/55).
    async editReceipt({ id, amount, receivedAt, method, note }) {
      const { data, error } = await supabase.rpc('edit_receipt', {
        p_receipt_id: id,
        p_amount: Math.round(Number(amount)),
        p_received_at: new Date(`${receivedAt}T12:00:00`).toISOString(),
        p_method: method,
        p_note: note || null,
      })
      if (error) throw new Error(/edit_receipt|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      await Promise.all(['payments', 'payment_receipts', 'cash_payments', 'tenants'].map((t) => this.reload(t).catch(() => {})))
      return data
    },

    // Landlord (or the main admin): take back a whole payment, given any one of its receipts (database/63). Every rent
    // month it paid, the rental time it gave and its record go back to how they were without it; the tenant is told.
    // → { reversed, months, removed_months, days_back, paid_to }
    // Landlord: take back a tenant's app access; they are a tenant without a smartphone again (database/64)
    async removeAppAccess(tenantId) {
      const { error } = await supabase.rpc('remove_app_access', { p_tenant_id: tenantId })
      if (error) throw new Error(/remove_app_access|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      await this.reload('tenants')
    },

    async reversePayment(receiptId) {
      const { data, error } = await supabase.rpc('reverse_payment', { p_receipt_id: receiptId })
      if (error) throw new Error(/reverse_payment|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      await Promise.all(['payments', 'payment_receipts', 'cash_payments', 'tenants', 'notifications'].map((t) => this.reload(t).catch(() => {})))
      return data
    },

    // The receipt of a payment was downloaded (database/77): the landlord's one-time button in the Payments list,
    // or the tenant's dashboard card, goes away. Marks the whole payment (every receipt saved with it), on this
    // side only. Shown here at once; the database is told after. Never stops a download: errors are only logged.
    async markReceiptSaved(receiptId) {
      const auth = useAuthStore()
      const field = auth.isLandlord ? 'landlordSavedAt' : auth.isTenant ? 'tenantSavedAt' : null // main admin: nothing
      const r = receiptId && field ? this.receiptIndex.get(receiptId) : null
      if (!r) return
      const key = paymentKey(r)
      const now = new Date().toISOString()
      if (this.payment_receipts.some((x) => paymentKey(x) === key && x[field] === null)) {
        this.payment_receipts = this.payment_receipts.map((x) => (paymentKey(x) === key && x[field] === null ? { ...x, [field]: now } : x))
      }
      const { error } = await supabase.rpc('mark_receipt_saved', { p_receipt_id: receiptId })
      if (error && !/mark_receipt_saved|schema cache/.test(error.message)) console.warn('Receipt download not saved:', error.message)
    },

    // Landlord: change a tenant's own details (name, email, phone)
    async updateTenantDetails(id, { name, email, phone }) {
      const row = must(
        await supabase
          .from('tenants')
          .update({ full_name: titleCase(name), email: email?.trim().toLowerCase() || null, phone: phone || null })
          .eq('id', id)
          .select()
          .single(),
      )
      const t = this.tenants.find((x) => x.id === id)
      if (t) Object.assign(t, map.tenants(row))
      this.saveCache()
      return t
    },

    // Landlord: a one-time link for a tenant they gave app access. → { url, expiresAt }
    async createInvite(tenantId) {
      let res
      try {
        res = await api(`/api/landlord/tenants/${tenantId}/invite-link`, {})
      } catch (e) {
        // The page is newer than the server it is talking to
        throw new Error(e.message === 'Not found' ? 'The Renta server is running an older version. Restart it, or deploy the latest version.' : e.message)
      }
      const base = import.meta.env.DEV ? window.location.origin : SITE.url
      return { expiresAt: res.expiresAt, url: `${base}/i/${res.token}` }
    },

    // Landlord: the number a tenant without a smartphone signs in with, when their login exists but was never used
    async changeManagedPhone(id, phone) {
      const { error } = await supabase.rpc('change_managed_phone', { p_tenant_id: id, p_phone: phone })
      if (error) throw new Error(/change_managed_phone|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      await this.reload('tenants')
    },

    // Tenant: their dashboard is open for the first time → from now on they count as a smartphone tenant
    async markDashboardOpened() {
      try {
        const { data, error } = await supabase.rpc('mark_dashboard_opened')
        if (!error && data) await this.reload('tenants')
      } catch {
        /* offline: the next visit does it */
      }
    },

    // Landlord: tenant without a smartphone, managed by the landlord (or back to using the app)
    async setManagedByLandlord(tenantId, managed) {
      const { error } = await supabase.from('tenants').update({ managed_by_landlord: managed }).eq('id', tenantId)
      if (error) throw new Error(/managed_by_landlord/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      const t = this.tenants.find((x) => x.id === tenantId)
      if (t) Object.assign(t, { managedByLandlord: managed, usesApp: Boolean(t.userId) && !managed })
    },

    // Landlord: tenant got a smartphone → create their login. They sign in with their phone number
    // (no connection code); on first sign-in they add an email and choose a password.
    async giveAppAccess(tenantId) {
      const res = await api(`/api/landlord/tenants/${tenantId}/app-access`, {})
      await this.reload('tenants')
      return res
    },

    // ── Payments to the landlord: cash, mobile money or bank (confirmed by the landlord before they count) ──
    // Tenant: tenantId null = their own, waits for the landlord. Landlord: any of their tenants (with the app or
    // without a smartphone), counts at once. method: 'cash' | 'mobile_money' | 'bank'; network: 'mtn' | 'airtel'
    // (mobile money)
    async submitPayment({ tenantId = null, amount, paidOn, note, method = 'cash', network = null }) {
      const { data, error } = await supabase.rpc('submit_payment', {
        p_tenant_id: tenantId,
        p_amount: Math.round(Number(amount)),
        p_paid_on: paidOn || null,
        p_note: note || null,
        p_method: method,
        p_network: network,
      })
      if (error) throw new Error(/submit_payment|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      await Promise.all(
        ['cash_payments', 'notifications', 'payments', 'payment_receipts', 'tenants'].map((t) => this.reload(t).catch(() => {})),
      )
      return data
    },
    // Tenant: mobile money they sent from their phone (database/62). Waits for the landlord to approve it.
    async submitMobilePayment({ amount, network, payerPhone, payerName }) {
      const { data, error } = await supabase.rpc('submit_mobile_payment', {
        p_amount: Math.round(Number(amount)),
        p_network: network,
        p_payer_phone: payerPhone,
        p_payer_name: payerName,
      })
      if (error) throw new Error(/submit_mobile_payment|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      await Promise.all(['cash_payments', 'notifications'].map((t) => this.reload(t).catch(() => {})))
      return data
    },

    // Tenant: a bank payment, with what the landlord needs to check it (database/68). Waits for the landlord.
    async submitBankPayment({ amount, paidOn, payerBank, payerName, reference }) {
      const { data, error } = await supabase.rpc('submit_bank_payment', {
        p_amount: Math.round(Number(amount)),
        p_paid_on: paidOn || null,
        p_payer_bank: payerBank,
        p_payer_name: payerName,
        p_reference: reference,
      })
      if (error) throw new Error(/submit_bank_payment|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      await Promise.all(['cash_payments', 'notifications'].map((t) => this.reload(t).catch(() => {})))
      return data
    },

    // Tenant withdraws a payment request the landlord has not checked yet (database/66)
    async cancelPaymentRequest(id) {
      const { error } = await supabase.rpc('cancel_payment_request', { p_id: id })
      if (error) throw new Error(/cancel_payment_request|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      await Promise.all(['cash_payments', 'notifications'].map((t) => this.reload(t).catch(() => {})))
    },

    // ── Payment problems (database/65) ──
    async reportPaymentIssue({ receiptId = null, cashPaymentId = null, message }) {
      const { error } = await supabase.rpc('report_payment_issue', { p_receipt_id: receiptId, p_cash_payment_id: cashPaymentId, p_message: message })
      if (error) throw new Error(/report_payment_issue|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      await this.reload('payment_issues').catch(() => {})
    },
    async resolvePaymentIssue(id, reply) {
      const { error } = await supabase.rpc('resolve_payment_issue', { p_id: id, p_reply: reply })
      if (error) throw new Error(/resolve_payment_issue|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      await Promise.all(['payment_issues', 'notifications'].map((t) => this.reload(t).catch(() => {})))
    },

    // ── Files: tenancy agreements and house photos (private buckets, database/65) ──
    // Opens a private file for a short while (1 hour)
    async fileUrl(bucket, path) {
      if (!path) return null
      const { data, error } = await supabase.storage.from(bucket).createSignedUrl(path, 3600)
      return error ? null : data.signedUrl
    },
    // A tenancy agreement (database/65, 77, 80, 81): one PDF, made in the app from photos of its pages
    // (lib/agreement.js), uploaded as it is. It runs for the stay: no dates are typed. Whose it is:
    //   tenantId    one tenant's own (only this landlord and this tenant can open it)
    //   propertyId  a house's: every tenant living there sees it, unless they have their own
    //   rentalId    a rental business's: every tenant in its rooms sees it, unless they have their own
    // It replaces the agreement there was: the new files are saved first, and only then are the old ones deleted, so
    // a failed upload (weak signal…) keeps the old agreement and leaves nothing half-done. onProgress(done, total).
    async uploadAgreementFiles({ tenantId, propertyId, rentalId, files, onProgress }) {
      const target = agreementTarget({ tenantId, propertyId, rentalId })
      if (!files?.length) throw new Error('Add the pages of the agreement first.')
      if (files.length > 1) throw new Error('The agreement is uploaded as one PDF.')
      checkFile(files[0], AGREEMENT_TYPES, AGREEMENT_MAX_MB, 'a PDF')
      const auth = useAuthStore()
      const batch = Date.now()
      const saved = [] // { path, id }: undone if a later file fails
      try {
        for (const [i, file] of files.entries()) {
          onProgress?.(i, files.length)
          const path = `${auth.user.id}/${target.folder}/${batch}-p${String(i + 1).padStart(2, '0')}-${safeName(file.name)}`
          const up = await supabase.storage.from('agreements').upload(path, file, { contentType: file.type, upsert: false })
          if (up.error) throw new Error(agreementUploadError(up.error, file))
          saved.push({ path, id: null })
          const { data, error } = await supabase
            .from(target.table)
            .insert({ [target.column]: target.id, file_path: path, file_name: file.name.slice(0, 120) })
            .select('id')
            .single()
          if (error) throw new Error(/tenant_agreements|property_agreements|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
          saved.at(-1).id = data.id
        }
      } catch (e) {
        const ids = saved.map((s) => s.id).filter(Boolean)
        try {
          if (ids.length) await supabase.from(target.table).delete().in('id', ids)
          if (saved.length) await supabase.storage.from('agreements').remove(saved.map((s) => s.path))
        } catch {
          /* offline: the half-saved files are not shown (lib/agreement.js) and go with the next upload */
        }
        throw e instanceof Error && e.message ? e : new Error('The upload stopped. Check your internet and try again.')
      }
      onProgress?.(files.length, files.length)
      // The old agreement goes: every other file of this tenant or place (also any left over from an earlier change)
      try {
        const newPaths = new Set(saved.map((s) => s.path))
        const { data: rows } = await supabase.from(target.table).select('id, file_path').eq(target.column, target.id)
        const old = (rows ?? []).filter((r) => !newPaths.has(r.file_path))
        if (old.length) {
          const { error } = await supabase.from(target.table).delete().in('id', old.map((r) => r.id))
          if (!error) await supabase.storage.from('agreements').remove(old.map((r) => r.file_path))
        }
      } catch {
        /* the new agreement is saved and shown; what is left of the old one goes with the next change */
      }
      await this.reload(target.table)
    },
    // The whole agreement of a tenant (every page) is deleted
    async deleteTenantAgreement(tenantId) {
      const list = this.tenant_agreements.filter((a) => a.tenantId === tenantId)
      if (!list.length) return
      must(await supabase.from('tenant_agreements').delete().in('id', list.map((a) => a.id)))
      await supabase.storage.from('agreements').remove(list.map((a) => a.filePath)).catch(() => {})
      await this.reload('tenant_agreements')
    },
    // The agreement of a house ({ propertyId }) or a rental ({ rentalId }) is deleted. Tenants with their own keep it.
    async deletePlaceAgreement(place) {
      const list = this.placeAgreementRows(place)
      if (!list.length) return
      must(await supabase.from('property_agreements').delete().in('id', list.map((a) => a.id)))
      await supabase.storage.from('agreements').remove(list.map((a) => a.filePath)).catch(() => {})
      await this.reload('property_agreements')
    },
    async uploadPropertyPhoto(propertyId, file) {
      checkFile(file, PHOTO_TYPES, 5, 'a photo (JPG, PNG or WebP)')
      const auth = useAuthStore()
      const old = this.propertyById(propertyId)?.photoPath
      const path = `${auth.user.id}/${propertyId}/${Date.now()}-${safeName(file.name)}`
      const up = await supabase.storage.from('property-photos').upload(path, file, { contentType: file.type, upsert: false })
      if (up.error) throw new Error(/bucket not found/i.test(up.error.message) ? NEEDS_DB_UPDATE : up.error.message)
      const { error } = await supabase.from('properties').update({ photo_path: path }).eq('id', propertyId)
      if (error) {
        await supabase.storage.from('property-photos').remove([path]).catch(() => {})
        throw new Error(/photo_path|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      }
      if (old) await supabase.storage.from('property-photos').remove([old]).catch(() => {})
      await this.reload('properties')
    },
    async removePropertyPhoto(propertyId) {
      const old = this.propertyById(propertyId)?.photoPath
      must(await supabase.from('properties').update({ photo_path: null }).eq('id', propertyId))
      if (old) await supabase.storage.from('property-photos').remove([old]).catch(() => {})
      await this.reload('properties')
    },
    submitCash(args) {
      return this.submitPayment({ ...args, method: 'cash' })
    },

    async confirmCash(id, amount) {
      const result = must(await supabase.rpc('confirm_cash_payment', { p_id: id, p_amount: amount ? Math.round(Number(amount)) : null }))
      await Promise.all(['cash_payments', 'payments', 'payment_receipts', 'notifications', 'tenants'].map((t) => this.reload(t).catch(() => {})))
      return result
    },

    // ── Landlord: numbers they receive mobile money on ──
    async savePayAccount({ network, phone, accountName, dialCode, bankName }) {
      const isBank = BANK_SLOTS.includes(network)
      const row = {
        landlord_id: useAuthStore().user?.id,
        network,
        phone: phone.trim(),
        account_name: isBank ? accountName.trim().replace(/\s+/g, ' ').toUpperCase() : titleCase(accountName),
        dial_code: isBank ? null : dialCode?.trim() || null,
        ...(isBank ? { bank_name: bankName?.trim().replace(/\s+/g, ' ') || null } : {}),
        updated_at: new Date().toISOString(),
      }
      const { error } = await supabase.from('landlord_pay_accounts').upsert(row, { onConflict: 'landlord_id,network' })
      if (error) throw new Error(/landlord_pay_accounts|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      await this.reload('landlord_pay_accounts')
    },
    async deletePayAccount(id) {
      const gone = this.landlord_pay_accounts.find((a) => a.id === id)
      must(await supabase.from('landlord_pay_accounts').delete().eq('id', id))
      this.landlord_pay_accounts = this.landlord_pay_accounts.filter((a) => a.id !== id)
      // A bank account removed: the ones after it move up a place, so 'bank' is always the first (tenants can still pay
      // by bank while any is left) and there are no gaps. Lowest first, so each place is free before one moves in.
      if (!gone || !BANK_SLOTS.includes(gone.network)) return
      const left = this.bankAccountsOf(gone.landlordId)
      let moved = false
      try {
        for (const [i, a] of left.entries()) {
          if (a.network === BANK_SLOTS[i]) continue
          must(await supabase.from('landlord_pay_accounts').update({ network: BANK_SLOTS[i], updated_at: new Date().toISOString() }).eq('id', a.id))
          moved = true
        }
      } finally {
        if (moved) await this.reload('landlord_pay_accounts')
      }
    },

    async rejectCash(id, reason) {
      must(await supabase.rpc('reject_cash_payment', { p_id: id, p_reason: reason || null }))
      await Promise.all(['cash_payments', 'notifications'].map((t) => this.reload(t).catch(() => {})))
    },

    // ── Utilities (database/79): every change goes through the database functions ──
    // Calls one of them; an older database (79 not run yet) gets the "run the update" message
    async utilityRpc(fn, args, tables) {
      const { data, error } = await supabase.rpc(fn, args)
      if (error) throw new Error(error.message.includes(fn) || /schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      await Promise.all(tables.map((t) => this.reload(t).catch(() => {})))
      return data
    },
    // Landlord: add (id null) or change a utility → its id. Tenants it applies to are told.
    saveUtility({ id = null, name, amount, frequency = 'monthly', methods, rentalIds = [], propertyIds = [], note = '', active = true }) {
      return this.utilityRpc(
        'save_utility',
        {
          p_id: id,
          p_name: String(name ?? '').trim(),
          p_amount: Math.round(Number(amount)),
          p_methods: methods,
          p_rental_ids: rentalIds,
          p_property_ids: propertyIds,
          p_note: note?.trim() || null,
          p_active: active,
          p_frequency: frequency || 'monthly',
        },
        ['utilities'],
      )
    },
    // Landlord: only a utility nobody has paid can go (one with payments is paused instead)
    deleteUtility(id) {
      return this.utilityRpc('delete_utility', { p_id: id }, ['utilities', 'utility_payments'])
    },
    // Pay any amount of a utility: it pays for whole days, the oldest not paid first. Tenant: waits for the landlord.
    // Landlord: records what a tenant paid (tenantId), which counts at once. → { id, covers, days, periods, amount, status }
    submitUtilityPayment({ utilityId, amount, method, network = null, payerPhone = null, note = null, tenantId = null }) {
      return this.utilityRpc(
        'submit_utility_payment',
        {
          p_utility_id: utilityId,
          p_amount: Math.floor(Number(amount)),
          p_method: method,
          p_network: network,
          p_payer_phone: payerPhone,
          p_note: note?.trim() || null,
          p_tenant_id: tenantId,
        },
        ['utility_payments', 'notifications', 'staff_notifications'],
      )
    },
    confirmUtilityPayment(id) {
      return this.utilityRpc('confirm_utility_payment', { p_id: id }, ['utility_payments', 'notifications'])
    },
    rejectUtilityPayment(id, reason) {
      return this.utilityRpc('reject_utility_payment', { p_id: id, p_reason: reason?.trim() || null }, ['utility_payments', 'notifications'])
    },
    // Tenant: take back a payment the landlord has not checked yet
    cancelUtilityPayment(id) {
      return this.utilityRpc('cancel_utility_payment', { p_id: id }, ['utility_payments', 'notifications'])
    },
    // A utility receipt was downloaded: the one-time button goes (this side only). Never stops a download.
    async markUtilityReceiptSaved(id) {
      const auth = useAuthStore()
      const field = auth.isLandlord ? 'landlordSavedAt' : auth.isTenant ? 'tenantSavedAt' : null
      const p = id && field ? this.utilityPaymentIndex.get(id) : null
      if (!p) return
      if (p[field] === null) {
        const now = new Date().toISOString()
        this.utility_payments = this.utility_payments.map((x) => (x.id === id ? { ...x, [field]: now } : x))
      }
      const { error } = await supabase.rpc('mark_utility_receipt_saved', { p_id: id })
      if (error && !/mark_utility_receipt_saved|schema cache/.test(error.message)) console.warn('Receipt download not saved:', error.message)
    },

    // ── Move-out requests ──
    async requestMoveOut({ rating, review, reason, details }) {
      const { error } = await supabase.rpc('request_move_out', { p_rating: rating || null, p_review: review || null, p_reason: reason, p_details: details || null })
      if (error) throw new Error(/request_move_out|schema cache/.test(error.message) ? NEEDS_DB_UPDATE : error.message)
      await this.reload('move_out_requests')
    },
    async cancelMoveOut() {
      must(await supabase.rpc('cancel_move_out'))
      await this.reload('move_out_requests')
    },
    // After the goodbye: unlink this account from the old stay, so it starts fresh next sign-in
    async finishMoveOut() {
      const { error } = await supabase.rpc('finish_move_out')
      if (error) console.warn('[renta] finish_move_out:', error.message)
    },
    async decideMoveOut(id, approve, note) {
      must(await supabase.rpc('decide_move_out', { p_id: id, p_approve: approve, p_note: note || null }))
      await Promise.all(['move_out_requests', 'tenants', 'notifications'].map((t) => this.reload(t).catch(() => {})))
    },

    // ── Staff inbox (landlords + main admin) ──
    async markStaffRead(id) {
      must(await supabase.from('staff_notifications').update({ read: true }).eq('id', id))
      const n = this.staff_notifications.find((x) => x.id === id)
      if (n) n.read = true
    },

    // Delete one message from their own inbox (the server checks it is theirs)
    async deleteStaff(id) {
      await api('/api/inbox/delete', { id })
      this.staff_notifications = this.staff_notifications.filter((x) => x.id !== id)
      this.saveCache()
    },
    // Several (chosen by press and hold), 100 per request; each part leaves the screen once deleted
    async deleteStaffMany(ids) {
      for (let i = 0; i < ids.length; i += 100) {
        const part = ids.slice(i, i + 100)
        await api('/api/inbox/delete', { ids: part })
        const gone = new Set(part)
        this.staff_notifications = this.staff_notifications.filter((x) => !gone.has(x.id))
      }
      this.saveCache()
    },
    // Empty the inbox: every message up to the newest one on screen (one that arrives meanwhile is kept)
    async deleteAllStaff() {
      const before = newestAt(this.staff_notifications)
      if (!before) return
      await api('/api/inbox/delete', { all: true, before })
      this.staff_notifications = this.staff_notifications.filter((x) => x.createdAt > before)
      this.saveCache()
    },

    // Delete notices the landlord wrote: for everyone they were sent to
    async deleteNotices(ids) {
      const rows = must(await supabase.from('notifications').delete().in('id', ids).in('type', ['general', 'maintenance']).select('id'))
      if (!rows?.length) throw new Error('This notice could not be deleted. Refresh the page and try again.')
      const gone = new Set(rows.map((r) => r.id))
      this.notifications = this.notifications.filter((x) => !gone.has(x.id))
      this.saveCache()
    },

    async markAllStaffRead() {
      const ids = this.staff_notifications.filter((n) => !n.read).map((n) => n.id)
      if (!ids.length) return
      must(await supabase.from('staff_notifications').update({ read: true }).in('id', ids))
      this.staff_notifications.forEach((n) => (n.read = true))
    },
  },
})

// Dev only: when this file changes, reload the whole page. Without this, hot reload keeps the OLD store in
// memory (Pinia reuses it by id), so new getters such as paymentById are missing and pages crash. Pinia's
// acceptHMRUpdate is not used: it would reset the module's own variables (live channel, cachedFor, timers).
if (import.meta.hot) import.meta.hot.accept(() => window.location.reload())
