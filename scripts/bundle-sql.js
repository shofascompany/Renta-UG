// Builds database/setup_all.sql from the numbered files so it can be run in one go.
// Usage: npm run db:bundle
import { readdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { fileURLToPath } from 'node:url'

const dir = fileURLToPath(new URL('../database/', import.meta.url))
const SKIP = new Set()

const files = readdirSync(dir)
  .filter((f) => /^\d{2}_.+\.sql$/.test(f) && !SKIP.has(f))
  .sort()

const header = `-- ============================================================================
-- Renta UG · full database setup (GENERATED, do not edit, run \`npm run db:bundle\`)
--
-- ⚠ Starts by DELETING all existing Renta tables and data, then recreates everything.
-- Paste the whole file into Supabase → SQL Editor → Run.
-- It also creates the main admin login (12_main_admin.sql); sign in at /admin2026.
--
-- Includes: ${files.join(', ')}
-- ============================================================================
`

const body = files
  .map((f) => `\n-- ────────────── ${f} ──────────────\n\n${readFileSync(join(dir, f), 'utf8').trim()}\n`)
  .join('')

writeFileSync(join(dir, 'setup_all.sql'), header + body)
console.log(`Wrote database/setup_all.sql from ${files.length} files`)

// Non-destructive update for a database that already has the tables: re-runnable files only.
// Column additions first, then the policies (which may reference the new columns).
// Every file here must be safe to run again on a database that already has it.
const UPDATE = [
  '07_functions.sql', // helper functions + sign-up trigger (replaced in place)
  '11_backfill_profiles.sql', // profiles for any account that lacks one
  '13_first_login_password.sql',
  '14_tenant_records.sql',
  '15_tenant_stays.sql',
  '08_policies.sql', // after 14 (uses last_property_id); before 16/17, which set their own tighter access
  '09_realtime.sql',
  '16_reminders_push_momo.sql',
  '17_cash_receipts_inbox.sql',
  '18_smart_notifications.sql',
  '19_login_email_check.sql',
  '20_login_phone_check.sql',
  '21_recharge.sql',
  '22_month_start_notices.sql',
  '23_notification_delete.sql',
  '24_cash_confirmation.sql',
  '25_tenant_phone_first_login.sql',
  '26_rentals.sql',
  '27_one_house_per_tenant.sql',
  '28_cash_any_time.sql',
  '29_paid_rental_time.sql',
  '30_move_out_requests.sql',
  '31_calm_notifications.sql',
  '32_admin_console.sql',
  '33_landlord_owns_issues.sql',
  '34_archive_and_clear.sql',
  '35_consistency.sql',
  '36_part_payments.sql',
  '37_email_verification.sql',
  '40_app_installs.sql',
  '41_manual_mobile_money.sql',
  '42_tenant_own_details.sql',
  '43_heard_from.sql',
  '44_security_hardening.sql',
  '45_landlord_subscriptions.sql',
  '46_subscription_tiers.sql',
  '47_no_free_trial.sql',
  '48_no_reason_codes.sql',
  '49_protected_account.sql',
  '50_permanent_account.sql',
  '51_capacity_and_cash_subscriptions.sql',
  '52_part_payment_days.sql',
  '53_subscription_30_day_months.sql',
  '54_browser_write_limits.sql',
  '55_edit_payment.sql',
  '56_phone_any_country.sql',
  '57_smartphone_after_first_open.sql',
  '58_visits_downloads_ratings.sql',
  '59_live_visits_and_app_downloads.sql',
  '60_signed_in_accounts.sql',
  '61_exact_time.sql',
  '62_tenant_payment_details.sql',
  '63_reverse_payment.sql',
  '64_remove_app_access.sql',
  '65_refs_issues_agreements_photos_sms.sql',
  '66_cancel_payment_request.sql',
  '67_notification_timing.sql',
  '68_bank_preferred_30day.sql',
  '69_second_bank.sql',
  '70_room_codes.sql',
  '71_room_stickers.sql',
  '72_stickers_fresh_start.sql',
  '73_sticker_download_and_move.sql',
  '74_sticker_unassign.sql',
  '75_google_sign_in.sql',
  '76_sticker_remove_reason.sql',
  '77_receipt_saved_agreement_photos.sql',
  '78_report_reminders.sql',
  '79_utilities.sql',
  '80_agreement_pages_pdf.sql',
  '81_property_agreements.sql',
  '82_calendar_rent_months.sql', // after 52, 55, 63 and 68: replaces their rent-time functions
  '83_four_banks.sql', // after 41, 68 and 69: up to four bank accounts
  '84_utility_reminders.sql', // after 79: a daily reminder while a utility is not paid
  '85_month_31_days.sql', // after 61, 68, 79 and 82, whose month functions it replaces (a month is 31 days)
  '86_change_room.sql', // after 32 and 45 (admin_log, landlord_subscribed): move a tenant to another room
  '87_landlord_alerts.sql', // after 63, 68, 79 and 85: important things reach the landlord's inbox and phone
  '88_tenant_email_first_login.sql', // after 19: a tenant added with their email signs in the first time with it
  '89_rent_calendar_months.sql', // after 82 and 85: rent months are calendar months again (30 Nov → 30 Dec), every tenant's dates counted again, once
  '90_february_month_30_days.sql', // after 89: a month is never shorter than 30 days (through February: into March), every tenant's dates counted again, once
  '91_paid_ahead_start_notice.sql', // after 82 and 90: replaces confirm_cash_payment; a payment made ahead tells the tenant when it starts
]
const updateHeader = `-- ============================================================================
-- Renta UG · update an EXISTING database (GENERATED, do not edit, run \`npm run db:bundle\`)
--
-- Keeps all data. Re-applies the security policies and newer additions.
-- Paste the whole file into Supabase → SQL Editor → Run. Safe to run more than once.
--
-- Includes: ${UPDATE.join(', ')}
-- ============================================================================

-- Safety check: stop right away if this isn't the Renta database
do $$
begin
  if to_regclass('public.tenants') is null or to_regclass('public.profiles') is null then
    raise exception 'This is not the Renta UG database (no tenants table here). Open the SQL Editor of the project whose URL is in your .env file (VITE_SUPABASE_URL) and run this file there.';
  end if;
end $$;
`
const updateBody = UPDATE.map(
  (f) => `\n-- ────────────── ${f} ──────────────\n\n${readFileSync(join(dir, f), 'utf8').trim()}\n`,
).join('')
writeFileSync(join(dir, 'update_existing.sql'), updateHeader + updateBody)
console.log(`Wrote database/update_existing.sql from ${UPDATE.length} files`)
