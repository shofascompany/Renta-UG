-- ============================================================================
-- Renta UG · full database setup (GENERATED, do not edit, run `npm run db:bundle`)
--
-- ⚠ Starts by DELETING all existing Renta tables and data, then recreates everything.
-- Paste the whole file into Supabase → SQL Editor → Run.
-- It also creates the main admin login (12_main_admin.sql); sign in at /admin2026.
--
-- Includes: 00_reset.sql, 01_profiles.sql, 02_properties.sql, 03_tenants.sql, 04_payments.sql, 05_notifications.sql, 07_functions.sql, 08_policies.sql, 09_realtime.sql, 11_backfill_profiles.sql, 12_main_admin.sql, 13_first_login_password.sql, 14_tenant_records.sql, 15_tenant_stays.sql, 16_reminders_push_momo.sql, 17_cash_receipts_inbox.sql, 18_smart_notifications.sql, 19_login_email_check.sql, 20_login_phone_check.sql, 21_recharge.sql, 22_month_start_notices.sql, 23_notification_delete.sql, 24_cash_confirmation.sql, 25_tenant_phone_first_login.sql, 26_rentals.sql, 27_one_house_per_tenant.sql, 28_cash_any_time.sql, 29_paid_rental_time.sql, 30_move_out_requests.sql, 31_calm_notifications.sql, 32_admin_console.sql, 33_landlord_owns_issues.sql, 34_archive_and_clear.sql, 35_consistency.sql, 36_part_payments.sql, 37_email_verification.sql, 38_app_downloads.sql, 40_app_installs.sql, 41_manual_mobile_money.sql, 42_tenant_own_details.sql, 43_heard_from.sql, 44_security_hardening.sql, 45_landlord_subscriptions.sql, 46_subscription_tiers.sql, 47_no_free_trial.sql, 48_no_reason_codes.sql, 49_protected_account.sql, 50_permanent_account.sql, 51_capacity_and_cash_subscriptions.sql, 52_part_payment_days.sql, 53_subscription_30_day_months.sql, 54_browser_write_limits.sql, 55_edit_payment.sql, 56_phone_any_country.sql, 57_smartphone_after_first_open.sql, 58_visits_downloads_ratings.sql, 59_live_visits_and_app_downloads.sql, 60_signed_in_accounts.sql, 61_exact_time.sql, 62_tenant_payment_details.sql, 63_reverse_payment.sql, 64_remove_app_access.sql, 65_refs_issues_agreements_photos_sms.sql, 66_cancel_payment_request.sql, 67_notification_timing.sql, 68_bank_preferred_30day.sql, 69_second_bank.sql, 70_room_codes.sql, 71_room_stickers.sql, 72_stickers_fresh_start.sql, 73_sticker_download_and_move.sql, 74_sticker_unassign.sql, 75_google_sign_in.sql, 76_sticker_remove_reason.sql, 77_receipt_saved_agreement_photos.sql, 78_report_reminders.sql, 79_utilities.sql, 80_agreement_pages_pdf.sql, 81_property_agreements.sql, 82_calendar_rent_months.sql, 83_four_banks.sql, 84_utility_reminders.sql, 85_month_31_days.sql, 86_change_room.sql, 87_landlord_alerts.sql, 88_tenant_email_first_login.sql, 89_rent_calendar_months.sql, 90_february_month_30_days.sql, 91_paid_ahead_start_notice.sql
-- ============================================================================

-- ────────────── 00_reset.sql ──────────────

-- 00 · reset
-- ⚠ Deletes ALL Renta tables and their data (properties, tenants, payments, notifications,
-- alerts, profiles). Login accounts in Supabase Auth are kept.

drop trigger if exists on_auth_user_created on auth.users;

drop table if exists
  public.utility_payments,
  public.utilities,
  public.platform_archives,
  public.admin_audit,
  public.move_out_requests,
  public.staff_notifications,
  public.payment_receipts,
  public.momo_attempts,
  public.push_subscriptions,
  public.alerts,
  public.notifications,
  public.payments,
  public.tenants,
  public.properties,
  public.rentals,
  public.profiles
cascade;

drop function if exists public.handle_new_user() cascade;
drop function if exists public.link_tenant_user() cascade;
drop function if exists public.new_connect_code(uuid) cascade;
drop function if exists public.redeem_connect_code(text) cascade;
drop function if exists public.complete_password_setup() cascade;
drop function if exists public.send_lease_reminders() cascade;
drop function if exists public.record_cash_payment(uuid, bigint, timestamptz, text) cascade;
drop function if exists public.save_push_subscription(text, text, text) cascade;
drop function if exists public.delete_push_subscription(text) cascade;
drop function if exists public.readd_tenant(uuid, uuid, text, text, text, date, date) cascade;
drop function if exists public.set_tenant_person_id() cascade;
drop function if exists public.my_property_id() cascade;
drop function if exists public.my_landlord_id() cascade;
drop function if exists public.owns_property(uuid) cascade;
drop function if exists public.owns_tenant(uuid) cascade;
drop function if exists public.is_admin() cascade;
drop function if exists public.is_superadmin() cascade;
drop function if exists public.is_landlord() cascade;
drop function if exists public.my_tenant_id() cascade;
drop function if exists public.check_one_house_per_tenant() cascade;
drop function if exists public.my_rental_id() cascade;
drop function if exists public.next_rent_period(uuid) cascade;
drop function if exists public.extend_rental_time() cascade;
drop function if exists public.request_move_out(int, text, text, text) cascade;
drop function if exists public.cancel_move_out() cascade;
drop function if exists public.decide_move_out(uuid, boolean, text) cascade;
drop function if exists public.finish_move_out() cascade;
drop function if exists public.admin_require() cascade;
drop function if exists public.admin_log(text, text, uuid, text) cascade;
drop function if exists public.admin_update_property(uuid, text, text, bigint) cascade;
drop function if exists public.admin_delete_property(uuid) cascade;
drop function if exists public.admin_update_tenant(uuid, text, text, text) cascade;
drop function if exists public.admin_end_tenancy(uuid, text) cascade;
drop function if exists public.admin_broadcast(text, uuid, text) cascade;
drop function if exists public.admin_note(text, text, uuid, text) cascade;
drop function if exists public.admin_archive_and_clear(uuid, text) cascade;
drop table if exists public.email_verifications cascade;
drop table if exists public.signup_sources cascade;
drop table if exists public.web_installs, public.site_visitors, public.site_visit_days, public.app_ratings, public.app_rating_asks, public.app_devices, public.site_visits cascade;
drop table if exists public.room_code_changes, public.room_stickers, public.room_sticker_batches, public.room_sticker_requests, public.room_sticker_checks, public.room_codes_retired, public.renta_once cascade;

-- ────────────── 01_profiles.sql ──────────────

-- 01 · profiles
-- One row per login account (created automatically on sign-up, see 07_functions.sql).
-- role:
--   superadmin → the main admin from .env (ADMIN_*), signs in at /admin2026, monitors everything
--   landlord   → registered by the main admin, manages their own properties and tenants
--   tenant     → signs up themselves, connects to a landlord with a code

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null,
  full_name text,
  phone text,
  role text not null default 'tenant' check (role in ('superadmin', 'landlord', 'tenant')),
  active boolean not null default true, -- false = landlord suspended by the main admin
  created_at timestamptz not null default now()
);

-- ────────────── 02_properties.sql ──────────────

-- 02 · properties
-- Houses/units, each owned by a landlord.

create table public.properties (
  id uuid primary key default gen_random_uuid(),
  landlord_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null,
  location text not null,
  type text not null default 'Apartment',
  bedrooms int not null default 1,
  bathrooms int not null default 1,
  rent bigint not null check (rent >= 0), -- monthly rent in whole UGX
  created_at timestamptz not null default now()
);

create index properties_landlord_id_idx on public.properties (landlord_id);

-- ────────────── 03_tenants.sql ──────────────

-- 03 · tenants
-- People renting a property, added by their landlord.
-- The tenant creates their own account, then enters a connection code (valid 20 minutes)
-- that the landlord generates; that fills in `user_id` (see 07_functions.sql).
-- `property_id` is null for former tenants (history is kept).

create table public.tenants (
  id uuid primary key default gen_random_uuid(),
  landlord_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  user_id uuid unique references auth.users (id) on delete set null,
  property_id uuid references public.properties (id) on delete set null,
  full_name text not null,
  email text,
  phone text,
  lease_start date,
  lease_end date,
  connect_code text unique,              -- 6-character code shared with the tenant
  connect_code_expires_at timestamptz,   -- code stops working after this
  last_property_id uuid references public.properties (id) on delete set null, -- house before the tenancy ended
  ended_at timestamptz,                  -- when the tenancy ended (null = current tenant)
  created_at timestamptz not null default now()
);

create unique index tenants_landlord_email_key on public.tenants (landlord_id, lower(email));
create index tenants_landlord_id_idx on public.tenants (landlord_id);
create index tenants_property_id_idx on public.tenants (property_id);

-- ────────────── 04_payments.sql ──────────────

-- 04 · payments
-- One rent charge per tenant per month. Starts as 'pending'; becomes 'paid' when fully paid by mobile
-- money (verified by the server) or cash recorded by the landlord (part payments: see 17).
-- "Overdue" is not stored: the app derives it from due_date.

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  landlord_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  property_id uuid references public.properties (id) on delete set null,
  period text not null check (period ~ '^\d{4}-\d{2}$'), -- YYYY-MM
  amount bigint not null check (amount > 0),             -- whole UGX
  due_date date not null,
  status text not null default 'pending' check (status in ('pending', 'paid')),
  paid_at timestamptz,
  method text,     -- MTN Mobile Money, Airtel Money, Cash
  reference text,  -- mobile money transaction reference
  created_at timestamptz not null default now(),
  unique (tenant_id, period)
);

create index payments_landlord_id_idx on public.payments (landlord_id);
create index payments_tenant_id_idx on public.payments (tenant_id);

-- ────────────── 05_notifications.sql ──────────────

-- 05 · notifications
-- Messages from a landlord (or the system) to one of their tenants.

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  landlord_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  type text not null default 'general' check (type in ('general', 'maintenance', 'payment')),
  title text not null,
  body text not null,
  read boolean not null default false,
  created_at timestamptz not null default now()
);

create index notifications_landlord_id_idx on public.notifications (landlord_id);
create index notifications_tenant_id_idx on public.notifications (tenant_id);

-- ────────────── 07_functions.sql ──────────────

-- 07 · helper functions and triggers
-- Requires tables 01–05. Safe to run again (replaces the functions, recreates the trigger).

-- Current user's role checks (security definer so RLS policies don't recurse)
create or replace function public.is_superadmin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'superadmin');
$$;

create or replace function public.is_landlord() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'landlord' and active);
$$;

-- The tenant record belonging to the current user, if any.
create or replace function public.my_tenant_id() returns uuid
language sql stable security definer set search_path = '' as $$
  select id from public.tenants where user_id = auth.uid();
$$;

-- New sign-up → create a profile. Everyone starts as a tenant; landlords are promoted
-- by the server when the main admin registers them, the main admin by 12_main_admin.sql.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, email, full_name)
  values (new.id, new.email, coalesce(new.raw_user_meta_data ->> 'full_name', split_part(new.email, '@', 1)))
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Landlord: create a fresh 6-character connection code for one of their tenants, valid 20 minutes.
-- Returns {"code": "...", "expires_at": "..."}.
create or replace function public.new_connect_code(p_tenant_id uuid) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; -- no 0/O/1/I
  c text;
  expires timestamptz := now() + interval '20 minutes';
begin
  if not public.is_landlord() then
    raise exception 'Only landlords can create connection codes.';
  end if;

  loop
    c := '';
    for i in 1..6 loop
      c := c || substr(alphabet, 1 + get_byte(extensions.gen_random_bytes(1), 0) % 32, 1);
    end loop;
    exit when not exists (select 1 from public.tenants where connect_code = c);
  end loop;

  update public.tenants
  set connect_code = c, connect_code_expires_at = expires
  where id = p_tenant_id and landlord_id = auth.uid() and user_id is null;

  if not found then
    raise exception 'Tenant not found, or already connected to an account.';
  end if;

  return json_build_object('code', c, 'expires_at', expires);
end $$;

-- Tenant: enter a code to connect your account to the landlord who issued it.
create or replace function public.redeem_connect_code(p_code text) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  t_id uuid;
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'Please sign in first.';
  end if;
  if not exists (select 1 from public.profiles where id = me and role = 'tenant') then
    raise exception 'Only tenant accounts can use a connection code.';
  end if;
  if exists (select 1 from public.tenants where user_id = me and property_id is not null) then
    raise exception 'Your account is already connected to a rental.';
  end if;

  select id into t_id
  from public.tenants
  where connect_code = upper(trim(p_code))
    and connect_code_expires_at > now()
    and user_id is null
  for update;

  if t_id is null then
    raise exception 'This code is invalid or has expired. Ask your landlord for a new one.';
  end if;

  -- Detach any former-tenant record so user_id stays unique
  update public.tenants set user_id = null where user_id = me;

  update public.tenants
  set user_id = me,
      email = coalesce(email, (select email from auth.users where id = me)),
      connect_code = null,
      connect_code_expires_at = null
  where id = t_id;

  return t_id;
end $$;

revoke execute on function public.new_connect_code(uuid) from public, anon;
revoke execute on function public.redeem_connect_code(text) from public, anon;
grant execute on function public.new_connect_code(uuid) to authenticated;
grant execute on function public.redeem_connect_code(text) to authenticated;

-- ────────────── 08_policies.sql ──────────────

-- 08 · row level security
--   superadmin → can READ everything (monitoring); landlords are created via the server
--   landlord   → full control of rows where landlord_id = their id
--   tenant     → reads their own records; may only mark notifications as read
-- Payments are marked paid by the server (service role), never by tenants.
--
-- Safe to run again on an existing database (drops and recreates the policies, keeps data).
-- Requires 07_functions.sql.

-- ── Helper lookups ──
-- Policies must not query another table whose own policies query back (tenants ↔ properties,
-- profiles → tenants), or Postgres reports "infinite recursion detected in policy".
-- These security definer functions read the tables directly, bypassing RLS, so there's no loop.

create or replace function public.my_property_id() returns uuid
language sql stable security definer set search_path = '' as $$
  select property_id from public.tenants where user_id = auth.uid();
$$;

create or replace function public.my_landlord_id() returns uuid
language sql stable security definer set search_path = '' as $$
  select landlord_id from public.tenants where user_id = auth.uid();
$$;

create or replace function public.owns_property(p_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.properties where id = p_id and landlord_id = auth.uid());
$$;

create or replace function public.owns_tenant(t_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.tenants where id = t_id and landlord_id = auth.uid());
$$;

-- ── Table access ──
-- Newer Supabase projects don't grant this automatically. The policies below still restrict
-- which rows each user can touch.
grant usage on schema public to anon, authenticated, service_role;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant all on all tables in schema public to service_role;
grant execute on function
  public.is_superadmin(), public.is_landlord(), public.my_tenant_id(),
  public.my_property_id(), public.my_landlord_id(), public.owns_property(uuid), public.owns_tenant(uuid)
to authenticated;

alter table public.profiles enable row level security;
alter table public.properties enable row level security;
alter table public.tenants enable row level security;
alter table public.payments enable row level security;
alter table public.notifications enable row level security;

-- ── profiles ──
drop policy if exists "profiles read" on public.profiles;
drop policy if exists "profiles update own" on public.profiles;

create policy "profiles read" on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_superadmin() or id = public.my_landlord_id()); -- tenant sees their landlord's contact
create policy "profiles update own" on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());
revoke insert, update, delete on public.profiles from anon, authenticated;
grant update (full_name, phone) on public.profiles to authenticated; -- users can't change their own role

-- ── properties ──
drop policy if exists "properties landlord" on public.properties;
drop policy if exists "properties superadmin read" on public.properties;
drop policy if exists "properties tenant read" on public.properties;

create policy "properties landlord" on public.properties for all to authenticated
  using (public.is_landlord() and landlord_id = auth.uid())
  with check (public.is_landlord() and landlord_id = auth.uid());
create policy "properties superadmin read" on public.properties for select to authenticated
  using (public.is_superadmin());
create policy "properties tenant read" on public.properties for select to authenticated
  using (id = public.my_property_id());

-- ── tenants ──
drop policy if exists "tenants landlord" on public.tenants;
drop policy if exists "tenants superadmin read" on public.tenants;
drop policy if exists "tenants read own" on public.tenants;

create policy "tenants landlord" on public.tenants for all to authenticated
  using (public.is_landlord() and landlord_id = auth.uid())
  with check (
    public.is_landlord() and landlord_id = auth.uid()
    and (property_id is null or public.owns_property(property_id))
    and (last_property_id is null or public.owns_property(last_property_id))
  );
create policy "tenants superadmin read" on public.tenants for select to authenticated
  using (public.is_superadmin());
create policy "tenants read own" on public.tenants for select to authenticated
  using (user_id = auth.uid());

-- ── payments ──
drop policy if exists "payments landlord" on public.payments;
drop policy if exists "payments superadmin read" on public.payments;
drop policy if exists "payments read own" on public.payments;

create policy "payments landlord" on public.payments for all to authenticated
  using (public.is_landlord() and landlord_id = auth.uid())
  with check (public.is_landlord() and landlord_id = auth.uid() and public.owns_tenant(tenant_id));
create policy "payments superadmin read" on public.payments for select to authenticated
  using (public.is_superadmin());
create policy "payments read own" on public.payments for select to authenticated
  using (tenant_id = public.my_tenant_id());

-- ── notifications (tenants may only flip `read`) ──
drop policy if exists "notifications landlord" on public.notifications;
drop policy if exists "notifications superadmin read" on public.notifications;
drop policy if exists "notifications read own" on public.notifications;
drop policy if exists "notifications mark read" on public.notifications;

create policy "notifications landlord" on public.notifications for all to authenticated
  using (public.is_landlord() and landlord_id = auth.uid())
  with check (public.is_landlord() and landlord_id = auth.uid() and public.owns_tenant(tenant_id));
create policy "notifications superadmin read" on public.notifications for select to authenticated
  using (public.is_superadmin());
create policy "notifications read own" on public.notifications for select to authenticated
  using (tenant_id = public.my_tenant_id());
create policy "notifications mark read" on public.notifications for update to authenticated
  using (tenant_id = public.my_tenant_id() or (public.is_landlord() and landlord_id = auth.uid()))
  with check (tenant_id = public.my_tenant_id() or (public.is_landlord() and landlord_id = auth.uid()));
revoke update on public.notifications from anon, authenticated;
grant update (read) on public.notifications to authenticated;

-- ────────────── 09_realtime.sql ──────────────

-- 09 · realtime
-- Lets the app receive live updates: notifications, payments, and tenants
-- (so the landlord sees the moment a tenant connects with their code).
-- Safe to run again (skips tables that are already added).

do $$
declare
  t text;
begin
  foreach t in array array['notifications', 'payments', 'tenants'] loop
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception when duplicate_object then
      null; -- already added
    end;
  end loop;
end $$;

-- ────────────── 11_backfill_profiles.sql ──────────────

-- 11 · backfill profiles
-- Gives a profile to any login account that existed before the tables were (re)created,
-- so people who already signed up can still sign in. Safe to run any time.

insert into public.profiles (id, email, full_name)
select u.id, u.email, coalesce(u.raw_user_meta_data ->> 'full_name', split_part(u.email, '@', 1))
from auth.users u
on conflict (id) do nothing;

-- ────────────── 12_main_admin.sql ──────────────

-- 12 · main admin (superadmin)
-- Creates the main admin login directly in the database, or resets it if it already exists.
-- The main admin signs in at /admin2026.
--
-- To change any detail: edit the values below and run this file again
-- (it is also included in setup_all.sql). Safe to run any time.
--
-- SECURITY: never commit a real password here. Type it into the SQL Editor just before you run
-- the file, then don't save it. The script refuses a missing or weak password
-- (at least 12 characters, with letters and numbers).

do $$
declare
  v_email    text := 'manyaabraham123@gmail.com';
  v_password text := 'TYPE-A-STRONG-PASSWORD-HERE';
  v_name     text := 'Abraham';
  v_phone    text := '0703089488';
  v_id       uuid;
begin
  if v_password = 'TYPE-A-STRONG-PASSWORD-HERE' or length(v_password) < 12
     or v_password !~ '[A-Za-z]' or v_password !~ '[0-9]' then
    raise exception 'Set a strong main admin password in 12_main_admin.sql first (12+ characters, letters and numbers).';
  end if;
  v_email := lower(trim(v_email));
  select id into v_id from auth.users where lower(email) = v_email;

  if v_id is null then
    -- New login account, already email-confirmed
    v_id := gen_random_uuid();
    insert into auth.users (
      instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change, email_change_token_new,
      email_change_token_current, phone_change, phone_change_token, reauthentication_token
    ) values (
      '00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated', v_email,
      extensions.crypt(v_password, extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', jsonb_build_object('full_name', v_name), now(), now(),
      '', '', '', '', '', '', '', ''
    );
  else
    -- Existing account: force the password, confirm the email, lift any suspension
    update auth.users
    set encrypted_password = extensions.crypt(v_password, extensions.gen_salt('bf')),
        email_confirmed_at = coalesce(email_confirmed_at, now()),
        banned_until = null,
        raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('full_name', v_name),
        updated_at = now()
    where id = v_id;
  end if;

  -- Email/password identity (needed for sign-in)
  insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (
    gen_random_uuid(), v_id, v_id::text,
    jsonb_build_object('sub', v_id::text, 'email', v_email, 'email_verified', true),
    'email', now(), now(), now()
  )
  on conflict (provider_id, provider) do nothing;

  -- Make it a main admin. Other main admin accounts are kept (several main admins are allowed).
  insert into public.profiles (id, email, full_name, phone, role, active)
  values (v_id, v_email, v_name, v_phone, 'superadmin', true)
  on conflict (id) do update
    set email = excluded.email, full_name = excluded.full_name, phone = excluded.phone,
        role = 'superadmin', active = true;
end $$;

-- ────────────── 13_first_login_password.sql ──────────────

-- 13 · first-login password
-- Landlords get a temporary password from the main admin. On their first sign-in they must
-- choose their own password; after that they go straight to their dashboard.
-- Safe to run on its own on an existing database (no data is deleted).

alter table public.profiles
  add column if not exists must_change_password boolean not null default false;

-- Called by the app right after the user has set their new password.
create or replace function public.complete_password_setup() returns void
language sql volatile security definer set search_path = '' as $$
  update public.profiles set must_change_password = false where id = auth.uid();
$$;

revoke execute on function public.complete_password_setup() from public, anon;
grant execute on function public.complete_password_setup() to authenticated;

-- ────────────── 14_tenant_records.sql ──────────────

-- 14 · tenant records
-- When a landlord ends a tenancy, the tenant moves to "Records": property_id becomes null,
-- and we remember which house they were in and when they left. All their payments,
-- notifications and alerts are kept. They can be added back later with history intact.
-- Safe to run on its own on an existing database (no data is deleted).

alter table public.tenants
  add column if not exists last_property_id uuid references public.properties (id) on delete set null,
  add column if not exists ended_at timestamptz;

-- Existing former tenants: work out their last house from their latest rent charge.
update public.tenants t
set last_property_id = (
  select p.property_id from public.payments p
  where p.tenant_id = t.id and p.property_id is not null
  order by p.period desc
  limit 1
)
where t.property_id is null and t.last_property_id is null;

-- ────────────── 15_tenant_stays.sql ──────────────

-- 15 · tenant stays
-- Each row in `tenants` is one STAY: one person in one house for one period, with its own
-- payments, notifications and alerts. When a landlord adds a former tenant back, a NEW stay
-- is created (fresh history) and linked to the same person via `person_id`. Old stays stay in
-- Records, separated per house and period.
-- Safe to run on its own on an existing database (no data is deleted).

alter table public.tenants add column if not exists person_id uuid;
update public.tenants set person_id = id where person_id is null;
alter table public.tenants alter column person_id set not null;
create index if not exists tenants_person_id_idx on public.tenants (person_id);

-- A new person's first stay: person_id = its own id
create or replace function public.set_tenant_person_id() returns trigger
language plpgsql as $$
begin
  new.person_id := coalesce(new.person_id, new.id);
  return new;
end $$;

drop trigger if exists tenants_person_id on public.tenants;
create trigger tenants_person_id
  before insert on public.tenants
  for each row execute function public.set_tenant_person_id();

-- The same email may now appear on several (past) stays; only CURRENT tenants must be unique.
drop index if exists public.tenants_landlord_email_key;
create unique index if not exists tenants_current_email_key
  on public.tenants (landlord_id, lower(email))
  where property_id is not null;

-- Landlord: add a former tenant back into a house as a NEW stay.
-- Their app account (if any) moves to the new stay, so their dashboard starts fresh.
create or replace function public.readd_tenant(
  p_former_id uuid,
  p_property_id uuid,
  p_full_name text,
  p_email text,
  p_phone text,
  p_lease_start date,
  p_lease_end date
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_person uuid;
  v_email text;
  v_user uuid;
  v_new uuid;
begin
  if not public.is_landlord() then
    raise exception 'Only landlords can add tenants.';
  end if;

  select person_id, email into v_person, v_email
  from public.tenants
  where id = p_former_id and landlord_id = auth.uid();
  if v_person is null then
    raise exception 'Former tenant not found.';
  end if;

  if exists (select 1 from public.tenants where person_id = v_person and property_id is not null) then
    raise exception 'This tenant is already renting one of your houses.';
  end if;
  if not public.owns_property(p_property_id) then
    raise exception 'House not found.';
  end if;
  if exists (select 1 from public.tenants where property_id = p_property_id) then
    raise exception 'That house already has a tenant.';
  end if;

  -- Move the app account link from the old stay(s) to the new one
  select user_id into v_user from public.tenants where person_id = v_person and user_id is not null limit 1;
  update public.tenants set user_id = null where person_id = v_person and user_id is not null;

  insert into public.tenants (landlord_id, person_id, user_id, property_id, full_name, email, phone, lease_start, lease_end)
  values (
    auth.uid(), v_person, v_user, p_property_id,
    p_full_name, coalesce(nullif(lower(trim(p_email)), ''), v_email), nullif(trim(p_phone), ''),
    p_lease_start, p_lease_end
  )
  returning id into v_new;

  return v_new;
end $$;

revoke execute on function public.readd_tenant(uuid, uuid, text, text, text, date, date) from public, anon;
grant execute on function public.readd_tenant(uuid, uuid, text, text, text, date, date) to authenticated;

-- ────────────── 16_reminders_push_momo.sql ──────────────

-- 16 · reminders, phone notifications and mobile money
--   • removes the old "alerts" feature (the app now uses notifications only)
--   • automatic end-of-stay reminders: every day in the last 7 days of a lease (pg_cron)
--   • push subscriptions: which phones get notifications in their notification panel
--   • mobile money attempts: MTN / Airtel payments, verified automatically by the server
-- Safe to run more than once. ⚠ Deletes the alerts table and its data.

-- ── Remove alerts ──
drop table if exists public.alerts cascade;

-- ── Notifications: reminder type, de-duplication, push tracking ──
alter table public.notifications drop constraint if exists notifications_type_check;
-- Full list (incl. the types added in 18 and 79), so re-running this on a newer database doesn't fail
alter table public.notifications
  add constraint notifications_type_check
  check (type in ('general', 'maintenance', 'payment', 'reminder', 'security', 'welcome', 'status', 'rent_due', 'utility'));
alter table public.notifications add column if not exists dedupe_key text;
alter table public.notifications add column if not exists pushed_at timestamptz;
create unique index if not exists notifications_dedupe_key on public.notifications (dedupe_key);
-- Don't push old notifications when phone notifications are first switched on
update public.notifications set pushed_at = coalesce(pushed_at, created_at) where pushed_at is null and created_at < now() - interval '10 minutes';

-- ── End-of-stay reminders ──
-- One notification per tenant per day while 0–7 days remain on the lease (Uganda time).
create or replace function public.send_lease_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Africa/Kampala')::date;
  n integer;
begin
  insert into public.notifications (landlord_id, tenant_id, type, title, body, dedupe_key)
  select
    t.landlord_id,
    t.id,
    'reminder',
    'Tenancy reminder', -- sender line; the notification title is always "Renta UG"
    case
      when d.days_left = 0 then format(
        'Your current rental period for %s ends today. Please settle any outstanding rent and confirm your plans with your landlord.', p.name)
      when d.days_left = 1 then format(
        'Your current rental period for %s ends tomorrow, %s. Please arrange your next payment or inform your landlord of your plans.',
        p.name, to_char(t.lease_end, 'FMDD Mon YYYY'))
      else format(
        'Your current rental period for %s ends in %s days, on %s. Please arrange your next payment or inform your landlord of your plans.',
        p.name, d.days_left, to_char(t.lease_end, 'FMDD Mon YYYY'))
    end,
    format('lease_end:%s:%s', t.id, today)
  from public.tenants t
  join public.properties p on p.id = t.property_id
  cross join lateral (select (t.lease_end - today) as days_left) d
  where t.property_id is not null
    and t.lease_end is not null
    and d.days_left between 0 and 7
  on conflict (dedupe_key) do nothing;

  get diagnostics n = row_count;
  return n;
end $$;

revoke execute on function public.send_lease_reminders() from public, anon, authenticated;

-- Run every day at 06:00 UTC = 09:00 in Kampala
create extension if not exists pg_cron;
select cron.schedule('renta-lease-reminders', '0 6 * * *', 'select public.send_lease_reminders()');
-- …and once now, so anyone already in their last week is reminded today
select public.send_lease_reminders();

-- ── Phones registered for notifications ──
create table if not exists public.push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  endpoint text not null unique,
  p256dh text not null,
  auth text not null,
  created_at timestamptz not null default now()
);
create index if not exists push_subscriptions_user_id_idx on public.push_subscriptions (user_id);
alter table public.push_subscriptions enable row level security;

drop policy if exists "push read own" on public.push_subscriptions;
create policy "push read own" on public.push_subscriptions for select to authenticated using (user_id = auth.uid());

-- Save / remove this device for the signed-in user (a phone may change hands between accounts)
create or replace function public.save_push_subscription(p_endpoint text, p_p256dh text, p_auth text) returns void
language sql volatile security definer set search_path = '' as $$
  insert into public.push_subscriptions (user_id, endpoint, p256dh, auth)
  values (auth.uid(), p_endpoint, p_p256dh, p_auth)
  on conflict (endpoint) do update set user_id = auth.uid(), p256dh = excluded.p256dh, auth = excluded.auth;
$$;

create or replace function public.delete_push_subscription(p_endpoint text) returns void
language sql volatile security definer set search_path = '' as $$
  delete from public.push_subscriptions where endpoint = p_endpoint and user_id = auth.uid();
$$;

revoke execute on function public.save_push_subscription(text, text, text) from public, anon;
revoke execute on function public.delete_push_subscription(text) from public, anon;
grant execute on function public.save_push_subscription(text, text, text) to authenticated;
grant execute on function public.delete_push_subscription(text) to authenticated;

-- ── Mobile money payment attempts (written only by the server) ──
create table if not exists public.momo_attempts (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.payments (id) on delete cascade,
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  landlord_id uuid not null references auth.users (id) on delete cascade,
  network text not null check (network in ('MTN', 'AIRTEL')),
  phone text not null,
  amount bigint not null,
  tx_ref text not null unique,
  provider text not null,              -- 'flutterwave' or 'test'
  provider_ref text,
  status text not null default 'pending' check (status in ('pending', 'successful', 'failed')),
  failure_reason text,
  redirect_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists momo_attempts_payment_id_idx on public.momo_attempts (payment_id);
create index if not exists momo_attempts_pending_idx on public.momo_attempts (status) where status = 'pending';
alter table public.momo_attempts enable row level security;

-- Table access: read only for signed-in users (writes go through the functions / the server)
revoke all on public.push_subscriptions, public.momo_attempts from anon, authenticated;
grant select on public.push_subscriptions, public.momo_attempts to authenticated;
grant all on public.push_subscriptions, public.momo_attempts to service_role;

drop policy if exists "momo tenant read" on public.momo_attempts;
drop policy if exists "momo landlord read" on public.momo_attempts;
create policy "momo tenant read" on public.momo_attempts for select to authenticated using (tenant_id = public.my_tenant_id());
create policy "momo landlord read" on public.momo_attempts for select to authenticated
  using (public.is_landlord() and landlord_id = auth.uid());

-- ────────────── 17_cash_receipts_inbox.sql ──────────────

-- 17 · cash payments, receipts and staff inbox
--   • payments can be paid in parts: amount_paid tracks how much of each rent charge is paid
--   • payment_receipts: every amount received (cash or mobile money), kept for the records
--   • record_cash_payment(): landlord records cash; it's applied to the oldest unpaid rent first.
--     The tenant gets a confirmation only when a month's rent is fully paid
--   • staff_notifications: inbox for landlords and the main admin (e.g. "payment received")
-- Safe to run more than once. No data is deleted.

-- ── Part payments ──
alter table public.payments add column if not exists amount_paid bigint not null default 0;
update public.payments set amount_paid = amount where status = 'paid' and amount_paid = 0;

-- ── Receipts ──
create table if not exists public.payment_receipts (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.payments (id) on delete cascade,
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  landlord_id uuid not null references auth.users (id) on delete cascade,
  amount bigint not null check (amount > 0),
  method text not null,             -- Cash, MTN Mobile Money, Airtel Money, Bank transfer
  reference text,
  note text,
  received_at timestamptz not null default now(),
  recorded_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists payment_receipts_payment_id_idx on public.payment_receipts (payment_id);
create index if not exists payment_receipts_landlord_id_idx on public.payment_receipts (landlord_id);
alter table public.payment_receipts enable row level security;

drop policy if exists "receipts landlord read" on public.payment_receipts;
drop policy if exists "receipts tenant read" on public.payment_receipts;
drop policy if exists "receipts superadmin read" on public.payment_receipts;
create policy "receipts landlord read" on public.payment_receipts for select to authenticated
  using (public.is_landlord() and landlord_id = auth.uid());
create policy "receipts tenant read" on public.payment_receipts for select to authenticated
  using (tenant_id = public.my_tenant_id());
create policy "receipts superadmin read" on public.payment_receipts for select to authenticated
  using (public.is_superadmin());

-- ── Staff inbox (landlords + main admin) ──
create table if not exists public.staff_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  type text not null default 'payment',
  title text not null,
  body text not null,
  url text,
  read boolean not null default false,
  pushed_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists staff_notifications_user_id_idx on public.staff_notifications (user_id);
alter table public.staff_notifications enable row level security;

drop policy if exists "staff inbox read own" on public.staff_notifications;
drop policy if exists "staff inbox mark read" on public.staff_notifications;
create policy "staff inbox read own" on public.staff_notifications for select to authenticated using (user_id = auth.uid());
create policy "staff inbox mark read" on public.staff_notifications for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Table access: read only for signed-in users (writes go through the functions / the server)
revoke all on public.payment_receipts, public.staff_notifications from anon, authenticated;
grant select on public.payment_receipts, public.staff_notifications to authenticated;
grant update (read) on public.staff_notifications to authenticated;
grant all on public.payment_receipts, public.staff_notifications to service_role;

do $$ begin
  alter publication supabase_realtime add table public.staff_notifications;
exception when duplicate_object then null; end $$;

-- ── Record a cash payment ──
-- Applies the amount to the tenant's unpaid rent, oldest first. Returns what happened.
create or replace function public.record_cash_payment(
  p_tenant_id uuid,
  p_amount bigint,
  p_received_at timestamptz default now(),
  p_note text default null
) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_landlord uuid := auth.uid();
  v_outstanding bigint;
  v_left bigint := p_amount;
  v_take bigint;
  v_completed text[] := '{}';
  v_parts json[] := '{}';
  v_balance_after bigint;
  v_house text;
  c record;
begin
  if not public.is_landlord() then
    raise exception 'Only landlords can record payments.';
  end if;
  if not exists (select 1 from public.tenants where id = p_tenant_id and landlord_id = v_landlord) then
    raise exception 'Tenant not found.';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter an amount greater than zero.';
  end if;

  select coalesce(sum(amount - amount_paid), 0) into v_outstanding
  from public.payments where tenant_id = p_tenant_id and status = 'pending';

  if v_outstanding = 0 then
    raise exception 'This tenant has no unpaid rent. Create a rent charge first.';
  end if;
  if p_amount > v_outstanding then
    raise exception 'That is more than the balance of UGX %.', to_char(v_outstanding, 'FM999,999,999,999');
  end if;

  for c in
    select * from public.payments
    where tenant_id = p_tenant_id and status = 'pending'
    order by due_date, period
    for update
  loop
    exit when v_left <= 0;
    v_take := least(v_left, c.amount - c.amount_paid);
    v_left := v_left - v_take;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, note, received_at, recorded_by)
    values (c.id, p_tenant_id, v_landlord, v_take, 'Cash', nullif(trim(p_note), ''), coalesce(p_received_at, now()), v_landlord);

    update public.payments
    set amount_paid = amount_paid + v_take,
        status = case when amount_paid + v_take >= amount then 'paid' else 'pending' end,
        paid_at = case when amount_paid + v_take >= amount then coalesce(p_received_at, now()) else paid_at end,
        method = 'Cash'
    where id = c.id;

    if c.amount_paid + v_take >= c.amount then
      v_completed := v_completed || to_char(to_date(c.period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
    v_parts := v_parts || json_build_object('period', c.period, 'applied', v_take, 'paid_in_full', c.amount_paid + v_take >= c.amount);
  end loop;

  select coalesce(sum(amount - amount_paid), 0) into v_balance_after
  from public.payments where tenant_id = p_tenant_id and status = 'pending';

  -- Confirmation only for rent that is now fully paid
  if array_length(v_completed, 1) > 0 then
    select p.name into v_house from public.tenants t left join public.properties p on p.id = t.property_id where t.id = p_tenant_id;
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (
      v_landlord, p_tenant_id, 'payment',
      'Payment confirmation', -- sender line; the notification title is always "Renta UG"
      format('Your cash payment for %s%s has been received and recorded. Rent for this period is paid in full. %s',
        array_to_string(v_completed, ', '),
        coalesce(' at ' || v_house, ''),
        case when v_balance_after = 0 then 'You have no outstanding balance. Thank you.'
             else format('Outstanding balance: UGX %s.', to_char(v_balance_after, 'FM999,999,999,999')) end)
    );
  end if;

  return json_build_object('applied', p_amount, 'balance_after', v_balance_after, 'parts', array_to_json(v_parts));
end $$;

revoke execute on function public.record_cash_payment(uuid, bigint, timestamptz, text) from public, anon;
grant execute on function public.record_cash_payment(uuid, bigint, timestamptz, text) to authenticated;

-- ────────────── 18_smart_notifications.sql ──────────────

-- 18 · smart notifications
--   • new types: security (sign-in alerts), welcome (connected to landlord), status (rent check), rent_due (overdue reminder)
--   • sign-in alert: device and time, for tenants, landlords and the main admin
--   • welcome: when a tenant connects to their landlord (+ a note in the landlord's inbox)
--   • rent status: on sign-in and the first time the app is opened each day
--   • overdue reminders: every 5 hours (07:00–22:00 Kampala) while rent is overdue or the paid period has ended
--   • landlords can't see their tenants' sign-in alerts
-- Every notification's TITLE is shown as "Renta UG"; the `title` column holds the sender line
-- (e.g. "Rent reminder", "Account security"), followed by the message in `body`.
-- Safe to run more than once. No data is deleted.

-- ── Types ── (full list, incl. 'utility' from 79, so re-running this on a newer database doesn't fail)
alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications add constraint notifications_type_check
  check (type in ('general', 'maintenance', 'payment', 'reminder', 'security', 'welcome', 'status', 'rent_due', 'utility'));

create index if not exists notifications_tenant_type_created_idx on public.notifications (tenant_id, type, created_at desc);

-- ── Landlords: everything for their tenants EXCEPT the tenant's private sign-in alerts ──
drop policy if exists "notifications landlord" on public.notifications;
create policy "notifications landlord" on public.notifications for all to authenticated
  using (public.is_landlord() and landlord_id = auth.uid() and type <> 'security')
  with check (public.is_landlord() and landlord_id = auth.uid() and public.owns_tenant(tenant_id));

-- ── Helpers ──
create or replace function public.ugx(p_amount bigint) returns text
language sql immutable set search_path = '' as $$
  select 'UGX ' || to_char(coalesce(p_amount, 0), 'FM999,999,999,999');
$$;

create or replace function public.kampala_today() returns date
language sql stable set search_path = '' as $$
  select (now() at time zone 'Africa/Kampala')::date;
$$;

create or replace function public.days_text(p_days integer) returns text
language sql immutable set search_path = '' as $$
  select case when p_days = 1 then '1 day' else p_days || ' days' end;
$$;

-- ── Rent status for one tenant (internal) ──
-- p_force = true  → always send (sign-in)
-- p_force = false → at most once per day (opening the app)
create or replace function public.send_rent_status(p_tenant_id uuid, p_force boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  t record;
  today date := public.kampala_today();
  v_key text := format('status:%s:%s', p_tenant_id, public.kampala_today());
  v_owed bigint;
  v_overdue bigint;
  v_oldest_overdue date;
  v_next_due date;
  v_next_amount bigint;
  v_days_left integer;
  v_body text;
begin
  select tn.*, p.name as house into t
  from public.tenants tn join public.properties p on p.id = tn.property_id
  where tn.id = p_tenant_id and tn.property_id is not null;
  if not found then return; end if;

  if not p_force and exists (select 1 from public.notifications where dedupe_key = v_key) then
    return;
  end if;

  select coalesce(sum(amount - amount_paid), 0),
         coalesce(sum(amount - amount_paid) filter (where due_date < today), 0),
         min(due_date) filter (where due_date < today)
    into v_owed, v_overdue, v_oldest_overdue
  from public.payments where tenant_id = t.id and status = 'pending';

  select due_date, amount - amount_paid into v_next_due, v_next_amount
  from public.payments where tenant_id = t.id and status = 'pending' and due_date >= today
  order by due_date limit 1;

  v_days_left := case when t.lease_end is not null then t.lease_end - today end;

  if v_overdue > 0 then
    v_body := format('Your rent of %s for %s was due on %s and is now %s overdue. Please make payment through the Payments page at your earliest convenience.',
      public.ugx(v_overdue), t.house, to_char(v_oldest_overdue, 'FMDD Mon YYYY'), public.days_text(today - v_oldest_overdue));
  elsif v_days_left is not null and v_days_left < 0 then
    v_body := format('Your paid rental period for %s ended on %s. Please make a payment to renew your tenancy, or contact your landlord to discuss your plans.',
      t.house, to_char(t.lease_end, 'FMDD Mon YYYY'));
  elsif v_next_due = today then
    v_body := format('Your rent of %s for %s is due today. You can pay securely via MTN Mobile Money or Airtel Money on the Payments page.',
      public.ugx(v_next_amount), t.house);
  elsif v_next_due is not null and v_next_due - today <= 7 then
    v_body := format('Your rent of %s for %s is due on %s (in %s). You can pay securely via MTN Mobile Money or Airtel Money on the Payments page.',
      public.ugx(v_next_amount), t.house, to_char(v_next_due, 'FMDay, FMDD Mon'), public.days_text(v_next_due - today));
  elsif v_days_left is not null and v_days_left <= 7 then
    v_body := format('Your current rental period for %s ends %s. Please arrange your next payment or inform your landlord of your plans.',
      t.house,
      case when v_days_left = 0 then 'today'
           when v_days_left = 1 then 'tomorrow, ' || to_char(t.lease_end, 'FMDD Mon YYYY')
           else format('on %s (in %s)', to_char(t.lease_end, 'FMDD Mon YYYY'), public.days_text(v_days_left)) end);
  elsif v_owed > 0 then
    v_body := format('Your next rent payment of %s for %s is due on %s. No action is required at this time.',
      public.ugx(v_next_amount), t.house, to_char(v_next_due, 'FMDD Mon YYYY'));
  else
    v_body := 'Your rent is fully paid.' ||
      case when v_days_left is not null
        then format(' Your current rental period for %s runs until %s (%s remaining).', t.house, to_char(t.lease_end, 'FMDD Mon YYYY'), public.days_text(v_days_left))
        else '' end || ' Thank you.';
  end if;

  insert into public.notifications (landlord_id, tenant_id, type, title, body, dedupe_key)
  values (t.landlord_id, t.id, 'status', 'Rent status', v_body,
          case when exists (select 1 from public.notifications where dedupe_key = v_key) then null else v_key end)
  on conflict (dedupe_key) do nothing;
end $$;

revoke execute on function public.send_rent_status(uuid, boolean) from public, anon, authenticated;

-- ── Tenant opens the app: rent status at most once a day ──
create or replace function public.check_rent_status() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_tenant uuid;
begin
  select id into v_tenant from public.tenants where user_id = auth.uid() and property_id is not null;
  if v_tenant is not null then
    perform public.send_rent_status(v_tenant, false);
  end if;
end $$;

-- ── Anyone signs in: security alert (+ rent status for tenants) ──
create or replace function public.notify_sign_in(p_device text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
  v_device text := left(coalesce(nullif(trim(p_device), ''), 'an unknown device'), 80);
  v_when text := to_char(now() at time zone 'Africa/Kampala', 'FMHH12:MI AM "on" FMDD Mon YYYY');
  v_body text;
  t record;
begin
  if me is null then return; end if;
  select role into v_role from public.profiles where id = me;
  v_body := format('A new sign-in to your account was detected on %s at %s (EAT). If this was not you, please change your password immediately under Settings > Change password.', v_device, v_when);

  if v_role in ('landlord', 'superadmin') then
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (me, 'security', 'Account security', v_body, case when v_role = 'landlord' then '/landlord/inbox' else '/admin2026/inbox' end);
    return;
  end if;

  -- Tenants: notifications belong to a tenant record (none yet = not connected, nothing to store)
  select id, landlord_id, property_id into t from public.tenants where user_id = me;
  if not found then return; end if;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (t.landlord_id, t.id, 'security', 'Account security', v_body);

  if t.property_id is not null then
    perform public.send_rent_status(t.id, true);
  end if;
end $$;

revoke execute on function public.check_rent_status() from public, anon;
revoke execute on function public.notify_sign_in(text) from public, anon;
grant execute on function public.check_rent_status() to authenticated;
grant execute on function public.notify_sign_in(text) to authenticated;

-- ── Tenant connects to their landlord: welcome + note to the landlord ──
create or replace function public.notify_tenant_connected() returns trigger
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_house text;
  v_landlord text;
begin
  if new.user_id is null or new.property_id is null or old.user_id is not distinct from new.user_id then
    return new;
  end if;
  select name into v_house from public.properties where id = new.property_id;
  select nullif(full_name, '') into v_landlord from public.profiles where id = new.landlord_id;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (new.landlord_id, new.id, 'welcome', 'Account connected',
    format('Your account is now connected to %s%s. Rent charges, payment receipts and notices from your landlord will appear here.',
      coalesce(v_house, 'your rental'), coalesce(', managed by ' || v_landlord, '')));

  insert into public.staff_notifications (user_id, type, title, body, url)
  values (new.landlord_id, 'tenant', 'Tenant connected',
    format('%s has connected their Renta account for %s and will now receive your notifications.', new.full_name, coalesce(v_house, 'their rental')),
    '/landlord/tenants');
  return new;
end $$;

drop trigger if exists tenants_notify_connected on public.tenants;
create trigger tenants_notify_connected after update of user_id on public.tenants
  for each row execute function public.notify_tenant_connected();

-- ── Every 5 hours while rent is overdue or the paid period has ended ──
create or replace function public.send_overdue_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  today date := public.kampala_today();
  v_hour integer := extract(hour from now() at time zone 'Africa/Kampala');
  n integer;
begin
  if v_hour < 7 or v_hour >= 22 then return 0; end if; -- quiet hours: no reminders at night

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  select t.landlord_id, t.id, 'rent_due', 'Rent reminder',
    case when o.amount > 0
      then format('This is a reminder that %s for %s has been outstanding since %s. Please make payment through the Payments page as soon as possible.',
             public.ugx(o.amount), p.name, to_char(o.since, 'FMDD Mon YYYY'))
      else format('Your paid rental period for %s ended on %s. Please make a payment to renew your tenancy, or contact your landlord to discuss your plans.',
             p.name, to_char(t.lease_end, 'FMDD Mon YYYY')) end
  from public.tenants t
  join public.properties p on p.id = t.property_id
  cross join lateral (
    select coalesce(sum(amount - amount_paid), 0) as amount, min(due_date) as since
    from public.payments where tenant_id = t.id and status = 'pending' and due_date < today
  ) o
  where t.property_id is not null
    and t.user_id is not null
    and (o.amount > 0 or (t.lease_end is not null and t.lease_end < today))
    and not exists (
      select 1 from public.notifications x
      where x.tenant_id = t.id and x.type = 'rent_due' and x.created_at > now() - interval '4 hours 50 minutes'
    );

  get diagnostics n = row_count;
  return n;
end $$;

revoke execute on function public.send_overdue_reminders() from public, anon, authenticated;

-- Checked every hour; each tenant gets one at most every 5 hours
create extension if not exists pg_cron;
select cron.schedule('renta-overdue-reminders', '0 * * * *', 'select public.send_overdue_reminders()');

-- ────────────── 19_login_email_check.sql ──────────────

-- 19 · login email check
-- The sign-in page checks the email while it's typed and shows ✓ / ✗ and the account type.
-- Returns one of:
--   'first_login' → landlord who hasn't set a password yet (password box is hidden; they set one next)
--   'landlord'    → landlord account
--   'tenant'      → tenant account
--   'suspended'   → landlord account suspended by the main admin
--   'not_found'   → no account (the main admin is also reported as not found: it signs in at /admin2026)
-- Safe to run more than once.

create or replace function public.login_email_status(p_email text) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select case
       when p.role = 'landlord' and not p.active then 'suspended'
       when p.role = 'landlord' and p.must_change_password then 'first_login'
       when p.role = 'landlord' then 'landlord'
       when p.role = 'tenant' then 'tenant'
       else 'not_found'
     end
     from public.profiles p
     where lower(p.email) = lower(trim(p_email))
     limit 1),
    'not_found');
$$;

revoke execute on function public.login_email_status(text) from public;
grant execute on function public.login_email_status(text) to anon, authenticated;

-- ────────────── 20_login_phone_check.sql ──────────────

-- 20 · login phone check
-- The sign-in page accepts an email OR a phone number in the same box.
-- When a phone number is typed, this tells the page what kind of account it belongs to
-- (same answers as login_email_status), WITHOUT revealing the account's email.
-- Numbers match on their last 9 digits, so 0772 123456, +256772123456 and 256 772 123 456 are the same.
-- Safe to run more than once.

create or replace function public.login_phone_status(p_phone text) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select case
       when p.role = 'landlord' and not p.active then 'suspended'
       when p.role = 'landlord' and p.must_change_password then 'first_login'
       when p.role = 'landlord' then 'landlord'
       when p.role = 'tenant' then 'tenant'
       else 'not_found'
     end
     from public.profiles p
     where length(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g')) >= 9
       and right(regexp_replace(coalesce(p.phone, ''), '\D', '', 'g'), 9)
         = right(regexp_replace(p_phone, '\D', '', 'g'), 9)
     order by p.created_at desc nulls last
     limit 1),
    'not_found');
$$;

revoke execute on function public.login_phone_status(text) from public;
grant execute on function public.login_phone_status(text) to anon, authenticated;

-- ────────────── 21_recharge.sql ──────────────

-- 21 · recharge (pay rent in advance)
-- A tenant can pay any unpaid rent PLUS 1–12 months ahead in ONE mobile money payment.
-- The server records it as one momo attempt with `advance_months` set. Only after the payment
-- is verified does it create the rent charges for the months ahead and pay everything off,
-- oldest first. A failed or cancelled payment leaves nothing behind.
-- Safe to run more than once.

-- A recharge may not be tied to one existing rent charge (there may be none yet)
alter table public.momo_attempts alter column payment_id drop not null;

alter table public.momo_attempts add column if not exists advance_months int;
alter table public.momo_attempts drop constraint if exists momo_attempts_advance_months_check;
alter table public.momo_attempts add constraint momo_attempts_advance_months_check
  check (advance_months is null or advance_months between 1 and 12);

create index if not exists momo_attempts_tenant_pending_idx on public.momo_attempts (tenant_id) where status = 'pending';

-- ────────────── 22_month_start_notices.sql ──────────────

-- 22 · new paid month notices
-- When a month the tenant has ALREADY paid for begins (e.g. recharged in advance), they get a
-- notification: "Your December rent is already paid… runs 1 Dec – 31 Dec… paid up to …".
-- Runs every morning; each tenant gets it once per month (dedupe_key), only if that month's
-- rent was fully paid before the month started.
-- Safe to run more than once.

create or replace function public.send_month_start_notices() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  today date := (now() at time zone 'Africa/Kampala')::date;
  v_period text := to_char(today, 'YYYY-MM');
  v_start date := date_trunc('month', today)::date;
  v_end date := (date_trunc('month', today) + interval '1 month - 1 day')::date;
  n integer;
begin
  insert into public.notifications (landlord_id, tenant_id, type, title, body, dedupe_key)
  select
    t.landlord_id,
    t.id,
    'reminder',
    'New month started', -- sender line; the notification title is always "Renta UG"
    format('Your %s rent for %s is already paid. This month runs from %s to %s (%s days).%s',
      to_char(v_start, 'FMMonth YYYY'),
      pr.name,
      to_char(v_start, 'FMDD Mon'),
      to_char(v_end, 'FMDD Mon YYYY'),
      v_end - v_start + 1,
      case when ahead.until is not null and ahead.until > v_period
        then format(' You are paid up to the end of %s.', to_char(to_date(ahead.until || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY'))
        else ' Remember to recharge before the month ends.' end),
    format('month_start:%s:%s', t.id, v_period)
  from public.tenants t
  join public.properties pr on pr.id = t.property_id
  join public.payments p on p.tenant_id = t.id and p.period = v_period and p.status = 'paid'
  cross join lateral (
    -- latest month paid from this one onwards
    select max(x.period) as until
    from public.payments x
    where x.tenant_id = t.id and x.status = 'paid' and x.period >= v_period
  ) ahead
  where t.property_id is not null
    and t.user_id is not null
    and p.paid_at is not null
    and (p.paid_at at time zone 'Africa/Kampala')::date < v_start + 1 -- paid before (or on) the 1st
    and today - v_start <= 2 -- only in the first days of the month
  on conflict (dedupe_key) do nothing;

  get diagnostics n = row_count;
  return n;
end $$;

revoke execute on function public.send_month_start_notices() from public, anon, authenticated;

-- Every day at 05:00 UTC = 08:00 in Kampala
create extension if not exists pg_cron;
select cron.schedule('renta-month-start-notices', '0 5 * * *', 'select public.send_month_start_notices()');

-- ────────────── 23_notification_delete.sql ──────────────

-- 23 · tenants can delete notifications
-- "Delete" hides the notification for the TENANT only (tenant_hidden = true). The landlord keeps
-- their record of what was sent. Tenants may only change `read` and `tenant_hidden` on their own
-- notifications (the "notifications mark read" policy from 08 limits it to their own rows).
-- Safe to run more than once.

alter table public.notifications add column if not exists tenant_hidden boolean not null default false;

revoke update on public.notifications from anon, authenticated;
grant update (read, tenant_hidden) on public.notifications to authenticated;

-- ────────────── 24_cash_confirmation.sql ──────────────

-- 24 · cash payments with confirmation + tenants managed by their landlord
--
--  Tenants without a smartphone
--   • tenants.managed_by_landlord: the landlord registered this tenant and manages them (no app account).
--     Shown only to the tenant's landlord and the main admin. Notices, charges and payments are still
--     recorded for them as usual.
--
--  Cash payments ("I paid my landlord in cash")
--   • Anyone can REPORT cash: the tenant in the app, or the landlord for any of their tenants.
--   • It waits in cash_payments as 'pending' until it is CONFIRMED (amount can be corrected) or REJECTED:
--       reported by the tenant   → confirmed by their landlord OR the main admin
--       recorded by the landlord → confirmed by the main admin (nobody confirms their own entry)
--   • On confirmation the amount is credited to the tenant's oldest unpaid rent first, a receipt is
--     kept, and the tenant is notified. Landlord and main admin get a note in their inbox.
--   • Landlords can no longer credit cash directly (record_cash_payment is switched off for the app).
-- Safe to run more than once. No data is deleted.

-- ── Tenants managed by the landlord ──
alter table public.tenants add column if not exists managed_by_landlord boolean not null default false;

-- ── Cash payments queue ──
create table if not exists public.cash_payments (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  landlord_id uuid not null references auth.users (id) on delete cascade,
  amount bigint not null check (amount > 0),              -- amount reported
  paid_on date not null,                                  -- day the cash was handed over
  note text,
  submitted_by uuid references auth.users (id) on delete set null,
  submitted_role text not null check (submitted_role in ('tenant', 'landlord')),
  status text not null default 'pending' check (status in ('pending', 'confirmed', 'rejected')),
  confirmed_amount bigint,                                -- amount actually credited
  reviewed_by uuid references auth.users (id) on delete set null,
  reviewed_role text check (reviewed_role in ('landlord', 'superadmin')),
  reviewed_at timestamptz,
  reject_reason text,
  created_at timestamptz not null default now()
);
create index if not exists cash_payments_tenant_id_idx on public.cash_payments (tenant_id);
create index if not exists cash_payments_landlord_id_idx on public.cash_payments (landlord_id);
create index if not exists cash_payments_pending_idx on public.cash_payments (status) where status = 'pending';
alter table public.cash_payments enable row level security;

drop policy if exists "cash tenant read" on public.cash_payments;
drop policy if exists "cash landlord read" on public.cash_payments;
drop policy if exists "cash superadmin read" on public.cash_payments;
create policy "cash tenant read" on public.cash_payments for select to authenticated using (tenant_id = public.my_tenant_id());
create policy "cash landlord read" on public.cash_payments for select to authenticated
  using (public.is_landlord() and landlord_id = auth.uid());
create policy "cash superadmin read" on public.cash_payments for select to authenticated using (public.is_superadmin());

-- Read only for signed-in users; every change goes through the functions below
revoke all on public.cash_payments from anon, authenticated;
grant select on public.cash_payments to authenticated;
grant all on public.cash_payments to service_role;

do $$ begin
  alter publication supabase_realtime add table public.cash_payments;
exception when duplicate_object then null; end $$;

-- ── Helpers ──
create or replace function public.tenant_outstanding(p_tenant_id uuid) returns bigint
language sql stable security definer set search_path = '' as $$
  select coalesce(sum(amount - amount_paid), 0) from public.payments where tenant_id = p_tenant_id and status = 'pending';
$$;
revoke execute on function public.tenant_outstanding(uuid) from public, anon, authenticated;

-- Inbox note for every main admin
create or replace function public.notify_admins(p_type text, p_title text, p_body text) returns void
language sql volatile security definer set search_path = '' as $$
  insert into public.staff_notifications (user_id, type, title, body, url)
  select id, p_type, p_title, p_body, '/admin2026/cash' from public.profiles where role = 'superadmin';
$$;
revoke execute on function public.notify_admins(text, text, text) from public, anon, authenticated;

-- ── Report / record cash ──
-- Tenant: p_tenant_id may be null (their own record is used). Landlord: one of their tenants.
create or replace function public.submit_cash_payment(
  p_tenant_id uuid,
  p_amount bigint,
  p_paid_on date default null,
  p_note text default null
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
  v_tenant record;
  v_house text;
  v_landlord_name text;
  v_outstanding bigint;
  v_pending bigint;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_id uuid;
begin
  select role into v_role from public.profiles where id = me;

  if v_role = 'tenant' then
    select * into v_tenant from public.tenants where id = coalesce(p_tenant_id, public.my_tenant_id()) and user_id = me;
    if not found or v_tenant.property_id is null then
      raise exception 'You are not connected to a house.';
    end if;
  elsif public.is_landlord() then
    select * into v_tenant from public.tenants where id = p_tenant_id and landlord_id = me;
    if not found then raise exception 'Tenant not found.'; end if;
    v_role := 'landlord';
  else
    raise exception 'Only tenants and landlords can record cash payments.';
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter an amount greater than zero.';
  end if;
  if v_paid_on > public.kampala_today() then
    raise exception 'The payment date cannot be in the future.';
  end if;

  v_outstanding := public.tenant_outstanding(v_tenant.id);
  select coalesce(sum(amount), 0) into v_pending from public.cash_payments where tenant_id = v_tenant.id and status = 'pending';
  if v_outstanding = 0 then
    raise exception 'There is no unpaid rent to pay. Ask the landlord to create a rent charge first.';
  end if;
  if p_amount + v_pending > v_outstanding then
    raise exception '%', format('That is more than the unpaid rent of %s%s.',
      public.ugx(v_outstanding),
      case when v_pending > 0 then format(' (%s is already waiting for confirmation)', public.ugx(v_pending)) else '' end);
  end if;

  insert into public.cash_payments (tenant_id, landlord_id, amount, paid_on, note, submitted_by, submitted_role)
  values (v_tenant.id, v_tenant.landlord_id, p_amount, v_paid_on, nullif(trim(p_note), ''), me, v_role)
  returning id into v_id;

  select name into v_house from public.properties where id = v_tenant.property_id;
  select nullif(full_name, '') into v_landlord_name from public.profiles where id = v_tenant.landlord_id;

  if v_role = 'tenant' then
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (v_tenant.landlord_id, 'cash', 'Cash payment to confirm',
      format('%s says they paid you %s in cash on %s%s. Please confirm the amount you received.',
        v_tenant.full_name, public.ugx(p_amount), to_char(v_paid_on, 'FMDD Mon YYYY'), coalesce(' for ' || v_house, '')),
      '/landlord/payments');
    perform public.notify_admins('cash', 'Cash payment reported',
      format('%s (%s) reported paying %s in cash on %s. Waiting for confirmation.',
        v_tenant.full_name, coalesce(v_house, 'no house'), public.ugx(p_amount), to_char(v_paid_on, 'FMDD Mon YYYY')));
  else
    perform public.notify_admins('cash', 'Cash payment to confirm',
      format('%s recorded %s in cash from %s (%s) on %s. Please confirm.',
        coalesce(v_landlord_name, 'A landlord'), public.ugx(p_amount), v_tenant.full_name, coalesce(v_house, 'no house'),
        to_char(v_paid_on, 'FMDD Mon YYYY')));
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (v_tenant.landlord_id, v_tenant.id, 'payment', 'Cash payment received',
      format('Your landlord recorded a cash payment of %s from you on %s. It will be added to your rent as soon as Renta UG confirms it.',
        public.ugx(p_amount), to_char(v_paid_on, 'FMDD Mon YYYY')));
  end if;

  return v_id;
end $$;

-- ── Who may review a cash entry ──
create or replace function public.can_review_cash(c public.cash_payments) returns text
language plpgsql stable security definer set search_path = '' as $$
begin
  if public.is_superadmin() then return 'superadmin'; end if;
  if public.is_landlord() and c.landlord_id = auth.uid() then
    if c.submitted_role = 'landlord' then
      raise exception 'Cash you recorded is confirmed by Renta UG (the main admin).';
    end if;
    return 'landlord';
  end if;
  raise exception 'You cannot review this payment.';
end $$;
revoke execute on function public.can_review_cash(public.cash_payments) from public, anon, authenticated;

-- ── Confirm: credit the (possibly corrected) amount to the tenant, oldest rent first ──
create or replace function public.confirm_cash_payment(p_id uuid, p_amount bigint default null) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.cash_payments;
  v_reviewer text;
  v_amount bigint;
  v_outstanding bigint;
  v_left bigint;
  v_take bigint;
  v_completed text[] := '{}';
  v_balance_after bigint;
  v_tenant record;
  v_house text;
  v_landlord_name text;
  r record;
begin
  select * into c from public.cash_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment has already been %.', c.status; end if;
  v_reviewer := public.can_review_cash(c);

  v_amount := coalesce(p_amount, c.amount);
  if v_amount <= 0 then raise exception 'Enter an amount greater than zero.'; end if;
  v_outstanding := public.tenant_outstanding(c.tenant_id);
  if v_amount > v_outstanding then
    raise exception 'That is more than the unpaid rent of %.', public.ugx(v_outstanding);
  end if;

  v_left := v_amount;
  for r in
    select * from public.payments
    where tenant_id = c.tenant_id and status = 'pending'
    order by due_date, period
    for update
  loop
    exit when v_left <= 0;
    v_take := least(v_left, r.amount - r.amount_paid);
    v_left := v_left - v_take;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, note, received_at, recorded_by)
    values (r.id, c.tenant_id, c.landlord_id, v_take, 'Cash', c.note, c.paid_on::timestamptz + interval '12 hours', me);

    update public.payments
    set amount_paid = amount_paid + v_take,
        status = case when amount_paid + v_take >= amount then 'paid' else 'pending' end,
        paid_at = case when amount_paid + v_take >= amount then now() else paid_at end,
        method = 'Cash'
    where id = r.id;

    if r.amount_paid + v_take >= r.amount then
      v_completed := v_completed || to_char(to_date(r.period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
  end loop;

  update public.cash_payments
  set status = 'confirmed', confirmed_amount = v_amount, reviewed_by = me, reviewed_role = v_reviewer, reviewed_at = now()
  where id = c.id;

  v_balance_after := public.tenant_outstanding(c.tenant_id);
  select * into v_tenant from public.tenants where id = c.tenant_id;
  select name into v_house from public.properties where id = coalesce(v_tenant.property_id, v_tenant.last_property_id);
  select nullif(full_name, '') into v_landlord_name from public.profiles where id = c.landlord_id;

  -- Tenant
  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'payment', 'Payment confirmation',
    format('Your cash payment of %s made on %s has been confirmed by %s%s.%s %s',
      public.ugx(v_amount),
      to_char(c.paid_on, 'FMDD Mon YYYY'),
      case when v_reviewer = 'superadmin' then 'Renta UG' else 'your landlord' end,
      case when v_amount <> c.amount then format(' (you reported %s)', public.ugx(c.amount)) else '' end,
      case when array_length(v_completed, 1) > 0
        then format(' Rent for %s is now paid in full.', array_to_string(v_completed, ', ')) else '' end,
      case when v_balance_after = 0 then 'You have no outstanding balance. Thank you.'
           else format('Outstanding balance: %s.', public.ugx(v_balance_after)) end));

  -- The other side
  if v_reviewer = 'superadmin' then
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (c.landlord_id, 'cash', 'Cash payment confirmed',
      format('Renta UG confirmed %s in cash from %s%s. It has been added to their rent.',
        public.ugx(v_amount), v_tenant.full_name, coalesce(' (' || v_house || ')', '')),
      '/landlord/payments');
  else
    perform public.notify_admins('cash', 'Cash payment confirmed',
      format('%s confirmed %s in cash from %s%s.',
        coalesce(v_landlord_name, 'A landlord'), public.ugx(v_amount), v_tenant.full_name, coalesce(' (' || v_house || ')', '')));
  end if;

  return json_build_object('applied', v_amount, 'balance_after', v_balance_after, 'completed', array_to_json(v_completed));
end $$;

-- ── Reject ──
create or replace function public.reject_cash_payment(p_id uuid, p_reason text default null) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.cash_payments;
  v_reviewer text;
  v_reason text := nullif(trim(p_reason), '');
  v_tenant_name text;
begin
  select * into c from public.cash_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment has already been %.', c.status; end if;
  v_reviewer := public.can_review_cash(c);

  update public.cash_payments
  set status = 'rejected', reject_reason = v_reason, reviewed_by = me, reviewed_role = v_reviewer, reviewed_at = now()
  where id = c.id;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'payment', 'Cash payment not confirmed',
    format('The cash payment of %s recorded for %s could not be confirmed%s. Please contact your landlord.',
      public.ugx(c.amount), to_char(c.paid_on, 'FMDD Mon YYYY'), coalesce(': ' || v_reason, '')));

  if v_reviewer = 'superadmin' and c.submitted_role = 'landlord' then
    select full_name into v_tenant_name from public.tenants where id = c.tenant_id;
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (c.landlord_id, 'cash', 'Cash payment not confirmed',
      format('Renta UG did not confirm the %s cash you recorded from %s%s.',
        public.ugx(c.amount), v_tenant_name, coalesce(': ' || v_reason, '')),
      '/landlord/payments');
  end if;
end $$;

revoke execute on function public.submit_cash_payment(uuid, bigint, date, text) from public, anon;
revoke execute on function public.confirm_cash_payment(uuid, bigint) from public, anon;
revoke execute on function public.reject_cash_payment(uuid, text) from public, anon;
grant execute on function public.submit_cash_payment(uuid, bigint, date, text) to authenticated;
grant execute on function public.confirm_cash_payment(uuid, bigint) to authenticated;
grant execute on function public.reject_cash_payment(uuid, text) to authenticated;

-- Cash now always goes through confirmation
do $$ begin
  revoke execute on function public.record_cash_payment(uuid, bigint, timestamptz, text) from authenticated;
exception when undefined_function then null; end $$;

-- ────────────── 25_tenant_phone_first_login.sql ──────────────

-- 25 · tenant first sign-in by phone
-- A tenant without a smartphone is managed by their landlord. When they get one, the landlord gives
-- them app access (the server creates their login with must_change_password = true). The sign-in
-- page then recognises their phone number as 'tenant_first_login': no password needed, and they go
-- straight to adding their email and choosing a password.
-- Safe to run more than once.

create or replace function public.login_phone_status(p_phone text) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select case
       when p.role = 'landlord' and not p.active then 'suspended'
       when p.role = 'landlord' and p.must_change_password then 'first_login'
       when p.role = 'landlord' then 'landlord'
       when p.role = 'tenant' and p.must_change_password then 'tenant_first_login'
       when p.role = 'tenant' then 'tenant'
       else 'not_found'
     end
     from public.profiles p
     where length(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g')) >= 9
       and right(regexp_replace(coalesce(p.phone, ''), '\D', '', 'g'), 9)
         = right(regexp_replace(p_phone, '\D', '', 'g'), 9)
     order by p.created_at desc nulls last
     limit 1),
    'not_found');
$$;

revoke execute on function public.login_phone_status(text) from public;
grant execute on function public.login_phone_status(text) to anon, authenticated;

-- ────────────── 26_rentals.sql ──────────────

-- 26 · rentals (a business with several rooms / houses)
-- A landlord can own a rental (e.g. "Kira Rentals") and choose how many rooms it has.
-- Each room is an ordinary row in properties (so tenants, rent charges and payments work as before),
-- linked to its rental with properties.rental_id. Rooms can be renamed and each can have its own rent.
-- Safe to run more than once.

create table if not exists public.rentals (
  id uuid primary key default gen_random_uuid(),
  landlord_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null,
  location text not null default '',
  type text not null default 'Rooms',
  created_at timestamptz not null default now()
);

create index if not exists rentals_landlord_id_idx on public.rentals (landlord_id);

-- Deleting a rental deletes its rooms (the app blocks it while rooms still have tenants)
alter table public.properties add column if not exists rental_id uuid references public.rentals (id) on delete cascade;
create index if not exists properties_rental_id_idx on public.properties (rental_id);

alter table public.rentals enable row level security;

drop policy if exists "rentals landlord" on public.rentals;
drop policy if exists "rentals superadmin read" on public.rentals;

create policy "rentals landlord" on public.rentals for all to authenticated
  using (public.is_landlord() and landlord_id = auth.uid())
  with check (public.is_landlord() and landlord_id = auth.uid());
create policy "rentals superadmin read" on public.rentals for select to authenticated
  using (public.is_superadmin());

grant select, insert, update, delete on public.rentals to authenticated;
grant all on public.rentals to service_role; -- the server (notifications, app access) reads rental names

-- A tenant in a room can see the name of the rental it belongs to ("Room 3 · Kira Rentals")
create or replace function public.my_rental_id() returns uuid
language sql stable security definer set search_path = '' as $$
  select p.rental_id from public.tenants t join public.properties p on p.id = t.property_id where t.user_id = auth.uid();
$$;
revoke execute on function public.my_rental_id() from public, anon;
grant execute on function public.my_rental_id() to authenticated;

drop policy if exists "rentals tenant read" on public.rentals;
create policy "rentals tenant read" on public.rentals for select to authenticated
  using (id = public.my_rental_id());

-- Live updates when rooms / rentals change (another device of the same landlord, or the tenant's view)
do $$
declare t text;
begin
  foreach t in array array['properties', 'rentals'] loop
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception when duplicate_object then null;
    end;
  end loop;
end $$;

-- ────────────── 27_one_house_per_tenant.sql ──────────────

-- 27 · a tenant lives in ONE house / room at a time
-- Blocks adding (or moving) a tenant into a house while the same person — same app account,
-- same email or same phone number (last 9 digits) — is already renting another house or room,
-- with this landlord or any other. Former stays (property_id is null) don't count.
-- Safe to run more than once.

create or replace function public.check_one_house_per_tenant() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_phone text := right(regexp_replace(coalesce(new.phone, ''), '\D', '', 'g'), 9);
  v_other record;
begin
  if new.property_id is null then
    return new;
  end if;

  select t.full_name, p.name as house into v_other
  from public.tenants t
  left join public.properties p on p.id = t.property_id
  where t.id <> new.id
    and t.property_id is not null
    and (
      (new.user_id is not null and t.user_id = new.user_id)
      or (new.email is not null and new.email not like '%@phone-signin.example.com' and lower(t.email) = lower(new.email))
      or (length(v_phone) = 9 and right(regexp_replace(coalesce(t.phone, ''), '\D', '', 'g'), 9) = v_phone)
    )
  limit 1;

  if found then
    raise exception '%', format('%s already rents %s. A tenant can only be in one house or room at a time.',
      v_other.full_name, coalesce(v_other.house, 'another house'));
  end if;
  return new;
end $$;

drop trigger if exists tenants_one_house on public.tenants;
create trigger tenants_one_house
  before insert or update of property_id, email, phone, user_id on public.tenants
  for each row execute function public.check_one_house_per_tenant();

-- ────────────── 28_cash_any_time.sql ──────────────

-- 28 · cash at any time
-- Cash can be recorded for any current tenant, whether rent is due or not.
-- When it's confirmed it pays unpaid rent first (oldest first); anything left pays the NEXT months
-- ahead at the house's monthly rent (rent charges are created for those months, like a recharge).
-- Up to 24 months ahead. Replaces submit_cash_payment / confirm_cash_payment from 24.
-- Safe to run more than once. No data is deleted.

-- Next rent month for a tenant: the month after their latest charge, or this month if that's later
create or replace function public.next_rent_period(p_tenant_id uuid) returns text
language sql stable security definer set search_path = '' as $$
  select greatest(
    coalesce(to_char((to_date(max(period) || '-01', 'YYYY-MM-DD') + interval '1 month'), 'YYYY-MM'), '0000-00'),
    to_char(public.kampala_today(), 'YYYY-MM'))
  from public.payments where tenant_id = p_tenant_id;
$$;
revoke execute on function public.next_rent_period(uuid) from public, anon, authenticated;

-- ── Report / record cash ──
create or replace function public.submit_cash_payment(
  p_tenant_id uuid,
  p_amount bigint,
  p_paid_on date default null,
  p_note text default null
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
  v_tenant record;
  v_house text;
  v_rent bigint;
  v_landlord_name text;
  v_outstanding bigint;
  v_pending bigint;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_id uuid;
begin
  select role into v_role from public.profiles where id = me;

  if v_role = 'tenant' then
    select * into v_tenant from public.tenants where id = coalesce(p_tenant_id, public.my_tenant_id()) and user_id = me;
    if not found or v_tenant.property_id is null then
      raise exception 'You are not connected to a house.';
    end if;
  elsif public.is_landlord() then
    select * into v_tenant from public.tenants where id = p_tenant_id and landlord_id = me;
    if not found then raise exception 'Tenant not found.'; end if;
    if v_tenant.property_id is null then raise exception 'This tenant no longer rents from you.'; end if;
    v_role := 'landlord';
  else
    raise exception 'Only tenants and landlords can record cash payments.';
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter an amount greater than zero.';
  end if;
  if v_paid_on > public.kampala_today() then
    raise exception 'The payment date cannot be in the future.';
  end if;

  select name, rent into v_house, v_rent from public.properties where id = v_tenant.property_id;
  v_outstanding := public.tenant_outstanding(v_tenant.id);
  select coalesce(sum(amount), 0) into v_pending from public.cash_payments where tenant_id = v_tenant.id and status = 'pending';

  -- Beyond what's owed, the rest pays months ahead: needs a monthly rent, at most 24 months
  if p_amount + v_pending > v_outstanding then
    if coalesce(v_rent, 0) <= 0 then
      raise exception 'This house has no monthly rent set, so cash beyond what is owed cannot be recorded.';
    end if;
    if p_amount + v_pending - v_outstanding > v_rent * 24 then
      raise exception '%', format('That pays more than 2 years ahead (rent is %s a month).', public.ugx(v_rent));
    end if;
  end if;

  insert into public.cash_payments (tenant_id, landlord_id, amount, paid_on, note, submitted_by, submitted_role)
  values (v_tenant.id, v_tenant.landlord_id, p_amount, v_paid_on, nullif(trim(p_note), ''), me, v_role)
  returning id into v_id;

  select nullif(full_name, '') into v_landlord_name from public.profiles where id = v_tenant.landlord_id;

  if v_role = 'tenant' then
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (v_tenant.landlord_id, 'cash', 'Cash payment to confirm',
      format('%s says they paid you %s in cash on %s%s. Please confirm the amount you received.',
        v_tenant.full_name, public.ugx(p_amount), to_char(v_paid_on, 'FMDD Mon YYYY'), coalesce(' for ' || v_house, '')),
      '/landlord/payments');
    perform public.notify_admins('cash', 'Cash payment reported',
      format('%s (%s) reported paying %s in cash on %s. Waiting for confirmation.',
        v_tenant.full_name, coalesce(v_house, 'no house'), public.ugx(p_amount), to_char(v_paid_on, 'FMDD Mon YYYY')));
  else
    perform public.notify_admins('cash', 'Cash payment to confirm',
      format('%s recorded %s in cash from %s (%s) on %s. Please confirm.',
        coalesce(v_landlord_name, 'A landlord'), public.ugx(p_amount), v_tenant.full_name, coalesce(v_house, 'no house'),
        to_char(v_paid_on, 'FMDD Mon YYYY')));
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (v_tenant.landlord_id, v_tenant.id, 'payment', 'Cash payment received',
      format('Your landlord recorded a cash payment of %s from you on %s. It will be added to your rent as soon as Renta UG confirms it.',
        public.ugx(p_amount), to_char(v_paid_on, 'FMDD Mon YYYY')));
  end if;

  return v_id;
end $$;

-- ── Confirm: unpaid rent first, then months ahead ──
create or replace function public.confirm_cash_payment(p_id uuid, p_amount bigint default null) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.cash_payments;
  v_reviewer text;
  v_amount bigint;
  v_left bigint;
  v_take bigint;
  v_completed text[] := '{}';
  v_ahead int := 0;
  v_balance_after bigint;
  v_tenant record;
  v_rent bigint;
  v_house text;
  v_landlord_name text;
  v_period text;
  v_charge uuid;
  r record;
begin
  select * into c from public.cash_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment has already been %.', c.status; end if;
  v_reviewer := public.can_review_cash(c);

  v_amount := coalesce(p_amount, c.amount);
  if v_amount <= 0 then raise exception 'Enter an amount greater than zero.'; end if;

  select * into v_tenant from public.tenants where id = c.tenant_id;
  select rent into v_rent from public.properties where id = v_tenant.property_id;
  if v_amount > public.tenant_outstanding(c.tenant_id) then
    if v_tenant.property_id is null or coalesce(v_rent, 0) <= 0 then
      raise exception 'That is more than the unpaid rent of %, and there is no monthly rent to pay ahead.', public.ugx(public.tenant_outstanding(c.tenant_id));
    end if;
    if v_amount - public.tenant_outstanding(c.tenant_id) > v_rent * 24 then
      raise exception 'That pays more than 2 years ahead.';
    end if;
  end if;

  v_left := v_amount;

  -- 1. Unpaid rent, oldest first
  for r in
    select * from public.payments
    where tenant_id = c.tenant_id and status = 'pending'
    order by due_date, period
    for update
  loop
    exit when v_left <= 0;
    v_take := least(v_left, r.amount - r.amount_paid);
    v_left := v_left - v_take;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, note, received_at, recorded_by)
    values (r.id, c.tenant_id, c.landlord_id, v_take, 'Cash', c.note, c.paid_on::timestamptz + interval '12 hours', me);

    update public.payments
    set amount_paid = amount_paid + v_take,
        status = case when amount_paid + v_take >= amount then 'paid' else 'pending' end,
        paid_at = case when amount_paid + v_take >= amount then now() else paid_at end,
        method = 'Cash'
    where id = r.id;

    if r.amount_paid + v_take >= r.amount then
      v_completed := v_completed || to_char(to_date(r.period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
  end loop;

  -- 2. Whatever is left pays the next months ahead
  while v_left > 0 loop
    v_period := public.next_rent_period(c.tenant_id);
    v_take := least(v_left, v_rent);

    insert into public.payments (landlord_id, tenant_id, property_id, period, amount, amount_paid, due_date, status, paid_at, method)
    values (
      c.landlord_id, c.tenant_id, v_tenant.property_id, v_period, v_rent, v_take,
      to_date(v_period || '-05', 'YYYY-MM-DD'),
      case when v_take >= v_rent then 'paid' else 'pending' end,
      case when v_take >= v_rent then now() end,
      'Cash')
    returning id into v_charge;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, note, received_at, recorded_by)
    values (v_charge, c.tenant_id, c.landlord_id, v_take, 'Cash', c.note, c.paid_on::timestamptz + interval '12 hours', me);

    if v_take >= v_rent then
      v_completed := v_completed || to_char(to_date(v_period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
      v_ahead := v_ahead + 1;
    end if;
    v_left := v_left - v_take;
  end loop;

  update public.cash_payments
  set status = 'confirmed', confirmed_amount = v_amount, reviewed_by = me, reviewed_role = v_reviewer, reviewed_at = now()
  where id = c.id;

  v_balance_after := public.tenant_outstanding(c.tenant_id);
  select name into v_house from public.properties where id = coalesce(v_tenant.property_id, v_tenant.last_property_id);
  select nullif(full_name, '') into v_landlord_name from public.profiles where id = c.landlord_id;

  -- Tenant
  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'payment', 'Payment confirmation',
    format('Your cash payment of %s made on %s has been confirmed by %s%s.%s%s %s',
      public.ugx(v_amount),
      to_char(c.paid_on, 'FMDD Mon YYYY'),
      case when v_reviewer = 'superadmin' then 'Renta UG' else 'your landlord' end,
      case when v_amount <> c.amount then format(' (you reported %s)', public.ugx(c.amount)) else '' end,
      case when array_length(v_completed, 1) > 0
        then format(' Rent for %s is now paid in full.', array_to_string(v_completed, ', ')) else '' end,
      case when v_ahead > 0 then format(' That includes %s month%s paid ahead.', v_ahead, case when v_ahead = 1 then '' else 's' end) else '' end,
      case when v_balance_after = 0 then 'You have no outstanding balance. Thank you.'
           else format('Outstanding balance: %s.', public.ugx(v_balance_after)) end));

  -- The other side
  if v_reviewer = 'superadmin' then
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (c.landlord_id, 'cash', 'Cash payment confirmed',
      format('Renta UG confirmed %s in cash from %s%s. It has been added to their rent.',
        public.ugx(v_amount), v_tenant.full_name, coalesce(' (' || v_house || ')', '')),
      '/landlord/payments');
  else
    perform public.notify_admins('cash', 'Cash payment confirmed',
      format('%s confirmed %s in cash from %s%s.',
        coalesce(v_landlord_name, 'A landlord'), public.ugx(v_amount), v_tenant.full_name, coalesce(' (' || v_house || ')', '')));
  end if;

  return json_build_object('applied', v_amount, 'balance_after', v_balance_after, 'completed', array_to_json(v_completed), 'months_ahead', v_ahead);
end $$;

revoke execute on function public.submit_cash_payment(uuid, bigint, date, text) from public, anon;
revoke execute on function public.confirm_cash_payment(uuid, bigint) from public, anon;
grant execute on function public.submit_cash_payment(uuid, bigint, date, text) to authenticated;
grant execute on function public.confirm_cash_payment(uuid, bigint) to authenticated;

-- ────────────── 29_paid_rental_time.sql ──────────────

-- 29 · rental time comes from payments + connection codes only work for the right person
--
--  Rental time (tenants.lease_start / lease_end = "paid from" / "paid up to")
--   • Nobody types dates any more. Each time one month's rent becomes fully paid (mobile money,
--     recharge or confirmed cash), the tenant's rental time grows by exactly one month:
--       – new tenant (no rental time yet)     → starts on the day they pay, ends one month later
--       – tenant already in the room          → continues from where their paid time ended, even if
--                                               they pay late (the late days are not given back)
--   • Existing tenants are recalculated once from what they have already paid.
--
--  Connection codes
--   • A code only connects an account whose email OR phone number matches the tenant's record.
--
-- Safe to run more than once.

-- ── One-time recalculation for current tenants: paid up to = start + months fully paid ──
-- ONLY the very first time (before the function below exists). On a database that already has it this must
-- never run again: it would wipe part-payment days and replace 30-day months with calendar months (52).
do $$
begin
  if to_regprocedure('public.extend_rental_time()') is null then
    update public.tenants t
    set lease_start = s.start_day,
        lease_end = case when s.paid_months > 0 then (s.start_day + make_interval(months => s.paid_months))::date end
    from (
      select tn.id,
             coalesce(
               tn.lease_start,
               (select min((p.paid_at at time zone 'Africa/Kampala')::date) from public.payments p where p.tenant_id = tn.id and p.status = 'paid'),
               (tn.created_at at time zone 'Africa/Kampala')::date
             ) as start_day,
             (select count(*)::int from public.payments p where p.tenant_id = tn.id and p.status = 'paid') as paid_months
      from public.tenants tn
      where tn.property_id is not null
    ) s
    where t.id = s.id;

    -- New tenants start with no rental time until they pay
    update public.tenants set lease_start = null
    where property_id is not null and lease_end is null
      and not exists (select 1 from public.payments p where p.tenant_id = tenants.id and p.status = 'paid');
  end if;
end $$;

-- ── Rental time grows with every fully paid month ──
create or replace function public.extend_rental_time() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (coalesce(new.paid_at, now()) at time zone 'Africa/Kampala')::date;
begin
  if new.status <> 'paid' or (tg_op = 'UPDATE' and old.status = 'paid') then
    return new;
  end if;
  update public.tenants
  set lease_start = coalesce(lease_start, v_day),
      lease_end = (coalesce(lease_end, v_day) + interval '1 month')::date
  where id = new.tenant_id and property_id is not null;
  return new;
end $$;

drop trigger if exists payments_extend_rental_time on public.payments;
create trigger payments_extend_rental_time
  after insert or update of status on public.payments
  for each row execute function public.extend_rental_time();

-- ── Connection code: must match the account's email or phone ──
create or replace function public.redeem_connect_code(p_code text) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  t record;
  me uuid := auth.uid();
  v_email text;
  v_phone text;
  digits9 text;
begin
  if me is null then
    raise exception 'Please sign in first.';
  end if;
  if not exists (select 1 from public.profiles where id = me and role = 'tenant') then
    raise exception 'Only tenant accounts can use a connection code.';
  end if;
  if exists (select 1 from public.tenants where user_id = me and property_id is not null) then
    raise exception 'Your account is already connected to a rental.';
  end if;

  select * into t
  from public.tenants
  where connect_code = upper(trim(p_code))
    and connect_code_expires_at > now()
    and user_id is null
  for update;

  if t.id is null then
    raise exception 'This code is invalid or has expired. Ask your landlord for a new one.';
  end if;

  -- The signed-in account must be the person the landlord registered
  select lower(coalesce(u.email, '')), right(regexp_replace(coalesce(p.phone, u.phone, ''), '\D', '', 'g'), 9)
    into v_email, v_phone
  from auth.users u left join public.profiles p on p.id = u.id
  where u.id = me;
  digits9 := right(regexp_replace(coalesce(t.phone, ''), '\D', '', 'g'), 9);

  if not (
    (t.email is not null and lower(t.email) = v_email)
    or (length(digits9) = 9 and digits9 = v_phone)
  ) then
    raise exception 'This code is for a different account. Sign in with the email or phone number your landlord registered for you, or ask them to check your details.';
  end if;

  -- Detach any former-tenant record so user_id stays unique
  update public.tenants set user_id = null where user_id = me;

  update public.tenants
  set user_id = me,
      email = coalesce(email, nullif(v_email, '')),
      connect_code = null,
      connect_code_expires_at = null
  where id = t.id;

  return t.id;
end $$;

revoke execute on function public.redeem_connect_code(text) from public, anon;
grant execute on function public.redeem_connect_code(text) to authenticated;

-- ────────────── 30_move_out_requests.sql ──────────────

-- 30 · move-out requests
-- A tenant asks to leave their room: they rate the place, write a review and say why they're leaving.
-- The request waits for their landlord OR the main admin. Approved → the tenancy ends (the tenant moves
-- to Records with all history kept, the room becomes vacant) and the tenant's app signs them out.
-- Declined → the tenant is told why and keeps using the app as before.
-- Safe to run more than once. No data is deleted.

create table if not exists public.move_out_requests (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  landlord_id uuid not null references auth.users (id) on delete cascade,
  property_id uuid references public.properties (id) on delete set null,
  user_id uuid references auth.users (id) on delete set null,
  rating int check (rating between 1 and 5),
  review text,
  reason text not null,
  details text,
  status text not null default 'pending' check (status in ('pending', 'approved', 'declined', 'cancelled')),
  decided_by uuid references auth.users (id) on delete set null,
  decided_role text check (decided_role in ('landlord', 'superadmin')),
  decided_at timestamptz,
  decision_note text,
  created_at timestamptz not null default now()
);
create index if not exists move_out_requests_tenant_idx on public.move_out_requests (tenant_id);
create index if not exists move_out_requests_landlord_idx on public.move_out_requests (landlord_id);
create unique index if not exists move_out_requests_one_pending on public.move_out_requests (tenant_id) where status = 'pending';

alter table public.move_out_requests enable row level security;
drop policy if exists "move out tenant read" on public.move_out_requests;
drop policy if exists "move out landlord read" on public.move_out_requests;
drop policy if exists "move out superadmin read" on public.move_out_requests;
create policy "move out tenant read" on public.move_out_requests for select to authenticated using (user_id = auth.uid());
create policy "move out landlord read" on public.move_out_requests for select to authenticated
  using (public.is_landlord() and landlord_id = auth.uid());
create policy "move out superadmin read" on public.move_out_requests for select to authenticated using (public.is_superadmin());

-- Read only; every change goes through the functions below
revoke all on public.move_out_requests from anon, authenticated;
grant select on public.move_out_requests to authenticated;
grant all on public.move_out_requests to service_role;

do $$ begin
  alter publication supabase_realtime add table public.move_out_requests;
exception when duplicate_object then null; end $$;

-- ── Tenant: ask to leave ──
create or replace function public.request_move_out(p_rating int, p_review text, p_reason text, p_details text default null)
returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  t record;
  v_house text;
  v_id uuid;
begin
  select * into t from public.tenants where user_id = me and property_id is not null;
  if not found then raise exception 'You are not renting a room right now.'; end if;
  if exists (select 1 from public.move_out_requests where tenant_id = t.id and status = 'pending') then
    raise exception 'You already have a request waiting for approval.';
  end if;
  if nullif(trim(p_reason), '') is null then raise exception 'Tell us why you are leaving.'; end if;
  if p_rating is not null and (p_rating < 1 or p_rating > 5) then raise exception 'Choose a rating from 1 to 5.'; end if;

  insert into public.move_out_requests (tenant_id, landlord_id, property_id, user_id, rating, review, reason, details)
  values (t.id, t.landlord_id, t.property_id, me, p_rating, nullif(trim(p_review), ''), trim(p_reason), nullif(trim(p_details), ''))
  returning id into v_id;

  select name into v_house from public.properties where id = t.property_id;
  insert into public.staff_notifications (user_id, type, title, body, url)
  values (t.landlord_id, 'move_out', 'Request to leave',
    format('%s has asked to leave %s. Reason: %s. Please review and approve or decline.', t.full_name, coalesce(v_house, 'their room'), trim(p_reason)),
    '/landlord/move-outs');
  insert into public.staff_notifications (user_id, type, title, body, url)
  select id, 'move_out', 'Request to leave',
    format('%s (%s) has asked to leave. Reason: %s.', t.full_name, coalesce(v_house, 'no house'), trim(p_reason)),
    '/admin2026/move-outs'
  from public.profiles where role = 'superadmin';
  return v_id;
end $$;

-- ── Tenant: changed their mind ──
create or replace function public.cancel_move_out() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  r record;
begin
  update public.move_out_requests set status = 'cancelled', decided_at = now()
  where user_id = auth.uid() and status = 'pending'
  returning * into r;
  if r.id is null then raise exception 'There is no request to cancel.'; end if;
  insert into public.staff_notifications (user_id, type, title, body, url)
  select r.landlord_id, 'move_out', 'Request to leave cancelled',
    format('%s has cancelled their request to leave.', full_name), '/landlord/move-outs'
  from public.tenants where id = r.tenant_id;
end $$;

-- ── Landlord (own tenants) or main admin: approve or decline ──
create or replace function public.decide_move_out(p_id uuid, p_approve boolean, p_note text default null) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  r public.move_out_requests;
  v_role text;
  t record;
  v_house text;
begin
  select * into r from public.move_out_requests where id = p_id for update;
  if not found then raise exception 'Request not found.'; end if;
  if r.status <> 'pending' then raise exception 'This request has already been %.', r.status; end if;
  if public.is_superadmin() then v_role := 'superadmin';
  elsif public.is_landlord() and r.landlord_id = auth.uid() then v_role := 'landlord';
  else raise exception 'You cannot decide on this request.';
  end if;

  select * into t from public.tenants where id = r.tenant_id;
  select name into v_house from public.properties where id = coalesce(t.property_id, r.property_id);

  update public.move_out_requests
  set status = case when p_approve then 'approved' else 'declined' end,
      decided_by = auth.uid(), decided_role = v_role, decided_at = now(), decision_note = nullif(trim(p_note), '')
  where id = r.id;

  if p_approve then
    -- End the tenancy: history stays, the room becomes vacant
    if t.property_id is not null then
      update public.tenants
      set last_property_id = property_id, property_id = null, ended_at = now(), connect_code = null, connect_code_expires_at = null
      where id = t.id;
    end if;
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (r.landlord_id, r.tenant_id, 'general', 'Move-out approved',
      format('Your request to leave %s has been approved. Thank you for staying with us. Your payment history is kept safely.', coalesce(v_house, 'your room')));
  else
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (r.landlord_id, r.tenant_id, 'general', 'Move-out request declined',
      format('Your request to leave %s was not approved%s. Please talk to your landlord.', coalesce(v_house, 'your room'), coalesce(': ' || nullif(trim(p_note), ''), '')));
  end if;

  -- Tell the other side
  if v_role = 'superadmin' then
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (r.landlord_id, 'move_out', case when p_approve then 'Tenant moved out' else 'Move-out declined' end,
      format('Renta UG %s the request from %s to leave %s.', case when p_approve then 'approved' else 'declined' end, t.full_name, coalesce(v_house, 'their room')),
      '/landlord/move-outs');
  else
    insert into public.staff_notifications (user_id, type, title, body, url)
    select id, 'move_out', case when p_approve then 'Tenant moved out' else 'Move-out declined' end,
      format('A landlord %s the request from %s to leave %s.', case when p_approve then 'approved' else 'declined' end, t.full_name, coalesce(v_house, 'their room')),
      '/admin2026/move-outs'
    from public.profiles where role = 'superadmin';
  end if;
end $$;

-- ── Tenant saw the goodbye and signed out: free the account ──
-- Unlinks the app account from the old stay (the landlord keeps the tenant, payments and request in
-- Records). Next sign-in the account is fresh: no old data, and it can connect to a new landlord with
-- a new code the normal way.
create or replace function public.finish_move_out() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
begin
  if me is null then return; end if;
  -- Only once the move-out was approved and the tenancy has really ended
  if not exists (
    select 1 from public.move_out_requests r join public.tenants t on t.id = r.tenant_id
    where r.user_id = me and r.status = 'approved' and t.property_id is null
  ) then
    return;
  end if;
  update public.tenants set user_id = null where user_id = me and property_id is null;
  update public.move_out_requests set user_id = null where user_id = me and status <> 'pending';
end $$;

revoke execute on function public.finish_move_out() from public, anon;
grant execute on function public.finish_move_out() to authenticated;

revoke execute on function public.request_move_out(int, text, text, text) from public, anon;
revoke execute on function public.cancel_move_out() from public, anon;
revoke execute on function public.decide_move_out(uuid, boolean, text) from public, anon;
grant execute on function public.request_move_out(int, text, text, text) to authenticated;
grant execute on function public.cancel_move_out() to authenticated;
grant execute on function public.decide_move_out(uuid, boolean, text) to authenticated;

-- ────────────── 31_calm_notifications.sql ──────────────

-- 31 · calm, truthful notifications
-- Fewer messages, each one needed at that moment and true to the data:
--   • Sign-in alert: only when the account is used on a device it hasn't used in the last 60 days.
--   • No "rent status" on every sign-in / app open. Opening the app only sends ONE message, once ever:
--     "your rental time hasn't started, it starts the day you pay" for a new tenant who hasn't paid.
--     (The old status could wrongly say "Your rent is fully paid" to a tenant who had paid nothing.)
--   • Rental time ending: 3 days before, the day before and on the day only (was every day for a week).
--   • Overdue / rental time ended: once when it happens, then every 3 days (was every 5 hours), 08:00–20:00.
--   • "New month started" notices are switched off: rental time now runs from the day of payment,
--     so calendar-month messages no longer matched the truth.
--   • Welcome message says when the rental time starts.
-- Same function names and arguments as before, so the app needs no changes. Safe to run more than once.

-- ── Rent status (internal): only the "not started yet" note, once per tenant ──
create or replace function public.send_rent_status(p_tenant_id uuid, p_force boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  t record;
begin
  select tn.*, p.name as house, p.rent into t
  from public.tenants tn join public.properties p on p.id = tn.property_id
  where tn.id = p_tenant_id and tn.property_id is not null;
  if not found then return; end if;

  -- Paid at least once → their rental time is running; reminders come from the daily jobs below
  if t.lease_end is not null or exists (select 1 from public.payments where tenant_id = t.id and amount_paid > 0) then
    return;
  end if;

  insert into public.notifications (landlord_id, tenant_id, type, title, body, dedupe_key)
  values (t.landlord_id, t.id, 'status', 'Rental time',
    format('Your rental time for %s has not started yet. It starts on the day you pay your first rent%s, and runs one month for every month you pay.',
      t.house, coalesce(' of ' || public.ugx(nullif(t.rent, 0)), '')),
    format('not_started:%s', t.id))
  on conflict (dedupe_key) do nothing;
end $$;
revoke execute on function public.send_rent_status(uuid, boolean) from public, anon, authenticated;

create or replace function public.check_rent_status() returns void
language plpgsql volatile security definer set search_path = '' as $$
declare v_tenant uuid;
begin
  select id into v_tenant from public.tenants where user_id = auth.uid() and property_id is not null;
  if v_tenant is not null then perform public.send_rent_status(v_tenant, false); end if;
end $$;
revoke execute on function public.check_rent_status() from public, anon;
grant execute on function public.check_rent_status() to authenticated;

-- ── Sign-in alert: only for a device not used in the last 60 days ──
create or replace function public.notify_sign_in(p_device text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
  v_device text := left(coalesce(nullif(trim(p_device), ''), 'an unknown device'), 80);
  v_when text := to_char(now() at time zone 'Africa/Kampala', 'FMHH12:MI AM "on" FMDD Mon YYYY');
  v_needle text;
  v_body text;
  t record;
begin
  if me is null then return; end if;
  select role into v_role from public.profiles where id = me;
  v_needle := format('detected on %s at', v_device);
  v_body := format('A new sign-in to your account was detected on %s at %s (EAT). If this was not you, change your password now under Settings > Change password.', v_device, v_when);

  if v_role in ('landlord', 'superadmin') then
    if exists (select 1 from public.staff_notifications
               where user_id = me and type = 'security' and created_at > now() - interval '60 days'
                 and position(v_needle in body) > 0) then
      return; -- a device they already use
    end if;
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (me, 'security', 'Account security', v_body, case when v_role = 'landlord' then '/landlord/inbox' else '/admin2026/inbox' end);
    return;
  end if;

  select id, landlord_id, property_id into t from public.tenants where user_id = me;
  if not found then return; end if;

  if not exists (select 1 from public.notifications
                 where tenant_id = t.id and type = 'security' and created_at > now() - interval '60 days'
                   and position(v_needle in body) > 0) then
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (t.landlord_id, t.id, 'security', 'Account security', v_body);
  end if;

  if t.property_id is not null then perform public.send_rent_status(t.id, false); end if;
end $$;
revoke execute on function public.notify_sign_in(text) from public, anon;
grant execute on function public.notify_sign_in(text) to authenticated;

-- ── Rental time ending: 3 days before, the day before, and on the day ──
create or replace function public.send_lease_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  today date := public.kampala_today();
  n integer;
begin
  insert into public.notifications (landlord_id, tenant_id, type, title, body, dedupe_key)
  select t.landlord_id, t.id, 'reminder', 'Rental time',
    case d.days_left
      when 0 then format('Your paid rental time for %s ends today. Pay now to continue: your next month runs on from today.', p.name)
      when 1 then format('Your paid rental time for %s ends tomorrow, %s. Pay before then to continue without a gap.', p.name, to_char(t.lease_end, 'FMDD Mon YYYY'))
      else format('Your paid rental time for %s ends in 3 days, on %s. Recharge any time: the new month is added on top.', p.name, to_char(t.lease_end, 'FMDD Mon YYYY'))
    end,
    format('lease_end:%s:%s', t.id, today)
  from public.tenants t
  join public.properties p on p.id = t.property_id
  cross join lateral (select (t.lease_end - today) as days_left) d
  where t.property_id is not null
    and t.user_id is not null
    and t.lease_end is not null
    and d.days_left in (0, 1, 3)
  on conflict (dedupe_key) do nothing;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.send_lease_reminders() from public, anon, authenticated;

-- ── Overdue / rental time ended: once, then every 3 days, daytime only ──
create or replace function public.send_overdue_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  today date := public.kampala_today();
  v_hour integer := extract(hour from now() at time zone 'Africa/Kampala');
  n integer;
begin
  if v_hour < 8 or v_hour >= 20 then return 0; end if;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  select t.landlord_id, t.id, 'rent_due', 'Rent reminder',
    case when o.amount > 0
      then format('%s for %s has been unpaid since %s. Please pay on the Payments page.',
             public.ugx(o.amount), p.name, to_char(o.since, 'FMDD Mon YYYY'))
      else format('Your paid rental time for %s ended on %s. Pay to continue: the new month runs on from %s.',
             p.name, to_char(t.lease_end, 'FMDD Mon YYYY'), to_char(t.lease_end, 'FMDD Mon')) end
  from public.tenants t
  join public.properties p on p.id = t.property_id
  cross join lateral (
    select coalesce(sum(amount - amount_paid), 0) as amount, min(due_date) as since
    from public.payments where tenant_id = t.id and status = 'pending' and due_date < today
  ) o
  where t.property_id is not null
    and t.user_id is not null
    and (o.amount > 0 or (t.lease_end is not null and t.lease_end < today))
    and not exists (
      select 1 from public.notifications x
      where x.tenant_id = t.id and x.type = 'rent_due' and x.created_at > now() - interval '71 hours'
    );
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.send_overdue_reminders() from public, anon, authenticated;

-- ── Calendar "new month started" notices: off ──
create or replace function public.send_month_start_notices() returns integer
language sql volatile security definer set search_path = '' as $$ select 0; $$;
revoke execute on function public.send_month_start_notices() from public, anon, authenticated;
do $$ begin
  perform cron.unschedule('renta-month-start-notices');
exception when others then null; end $$;

-- ── Welcome: truthful about when the rental time starts ──
create or replace function public.notify_tenant_connected() returns trigger
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_house text;
  v_landlord text;
  v_started boolean;
begin
  if new.user_id is null or new.property_id is null or old.user_id is not distinct from new.user_id then
    return new;
  end if;
  select name into v_house from public.properties where id = new.property_id;
  select nullif(full_name, '') into v_landlord from public.profiles where id = new.landlord_id;
  v_started := new.lease_end is not null;

  insert into public.notifications (landlord_id, tenant_id, type, title, body, dedupe_key)
  values (new.landlord_id, new.id, 'welcome', 'Account connected',
    format('Welcome! Your account is connected to %s%s. %s',
      coalesce(v_house, 'your rental'), coalesce(', managed by ' || v_landlord, ''),
      case when v_started then format('You are paid up to %s.', to_char(new.lease_end, 'FMDD Mon YYYY'))
           else 'Your rental time starts on the day you pay your first rent.' end),
    format('not_started:%s', new.id)) -- also covers the "not started" note, so it isn't sent twice
  on conflict (dedupe_key) do nothing;

  insert into public.staff_notifications (user_id, type, title, body, url)
  values (new.landlord_id, 'tenant', 'Tenant connected',
    format('%s has connected their Renta account for %s.', new.full_name, coalesce(v_house, 'their rental')),
    '/landlord/tenants');
  return new;
end $$;

-- ────────────── 32_admin_console.sql ──────────────

-- 32 · main admin console
-- The main admin can now change things across the whole platform, not just read them. Every change
-- goes through a function below that checks the caller is the main admin and writes an entry to the
-- activity log (admin_audit), so there is always a record of who changed what.
--   • admin_update_property(id, name, location, rent)
--   • admin_delete_property(id)                 only an empty property with no history
--   • admin_update_tenant(id, name, phone, email)
--   • admin_end_tenancy(id, reason)             history kept; tenant + landlord are told
--   • admin_broadcast(audience, landlord, message)  announcement to tenants / landlords / everyone
--   • admin_note(action, summary)               log something done elsewhere (e.g. on the server)
-- Safe to run more than once. No data is deleted.

create table if not exists public.admin_audit (
  id uuid primary key default gen_random_uuid(),
  actor uuid references auth.users (id) on delete set null,
  action text not null,
  target_type text,
  target_id uuid,
  summary text not null,
  created_at timestamptz not null default now()
);
create index if not exists admin_audit_created_idx on public.admin_audit (created_at desc);
alter table public.admin_audit enable row level security;
drop policy if exists "audit superadmin read" on public.admin_audit;
create policy "audit superadmin read" on public.admin_audit for select to authenticated using (public.is_superadmin());
revoke all on public.admin_audit from anon, authenticated;
grant select on public.admin_audit to authenticated;
grant all on public.admin_audit to service_role;
do $$ begin
  alter publication supabase_realtime add table public.admin_audit;
exception when duplicate_object then null; end $$;

-- ── Internal helpers ──
create or replace function public.admin_require() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_superadmin() then raise exception 'Only the main admin can do this.'; end if;
end $$;
revoke execute on function public.admin_require() from public, anon, authenticated;

create or replace function public.admin_log(p_action text, p_type text, p_id uuid, p_summary text) returns void
language sql volatile security definer set search_path = '' as $$
  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (auth.uid(), p_action, p_type, p_id, p_summary);
$$;
revoke execute on function public.admin_log(text, text, uuid, text) from public, anon, authenticated;

-- ── Properties ──
create or replace function public.admin_update_property(p_id uuid, p_name text, p_location text, p_rent bigint) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  old record;
  v_changes text[] := '{}';
begin
  perform public.admin_require();
  select * into old from public.properties where id = p_id for update;
  if not found then raise exception 'Property not found.'; end if;
  if nullif(trim(p_name), '') is null then raise exception 'Enter a name.'; end if;
  if p_rent is null or p_rent < 0 then raise exception 'Enter a valid monthly rent.'; end if;

  update public.properties
  set name = trim(p_name), location = coalesce(nullif(trim(p_location), ''), location), rent = p_rent
  where id = p_id;

  if old.name is distinct from trim(p_name) then v_changes := v_changes || format('name "%s" → "%s"', old.name, trim(p_name)); end if;
  if nullif(trim(p_location), '') is not null and old.location is distinct from trim(p_location) then
    v_changes := v_changes || format('location → %s', trim(p_location));
  end if;
  if old.rent is distinct from p_rent then v_changes := v_changes || format('rent %s → %s', public.ugx(old.rent), public.ugx(p_rent)); end if;

  if array_length(v_changes, 1) > 0 then
    perform public.admin_log('property.update', 'property', p_id, format('Edited %s: %s', trim(p_name), array_to_string(v_changes, ', ')));
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (old.landlord_id, 'admin', 'Property updated by Renta UG',
      format('Renta UG updated %s: %s.', trim(p_name), array_to_string(v_changes, ', ')), '/landlord/properties');
  end if;
end $$;

create or replace function public.admin_delete_property(p_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare p record;
begin
  perform public.admin_require();
  select * into p from public.properties where id = p_id;
  if not found then raise exception 'Property not found.'; end if;
  if exists (select 1 from public.tenants where property_id = p_id or last_property_id = p_id)
     or exists (select 1 from public.payments where property_id = p_id) then
    raise exception 'This property has tenants or payment history, so it cannot be deleted. Edit it instead.';
  end if;
  delete from public.properties where id = p_id;
  perform public.admin_log('property.delete', 'property', p_id, format('Deleted empty property %s', p.name));
  insert into public.staff_notifications (user_id, type, title, body, url)
  values (p.landlord_id, 'admin', 'Property removed by Renta UG', format('Renta UG removed the empty property %s from your account.', p.name), '/landlord/properties');
end $$;

-- ── Tenants ──
create or replace function public.admin_update_tenant(p_id uuid, p_name text, p_phone text, p_email text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare old record;
begin
  perform public.admin_require();
  select * into old from public.tenants where id = p_id for update;
  if not found then raise exception 'Tenant not found.'; end if;
  if nullif(trim(p_name), '') is null then raise exception 'Enter a name.'; end if;
  update public.tenants
  set full_name = trim(p_name),
      phone = nullif(trim(p_phone), ''),
      email = coalesce(nullif(lower(trim(p_email)), ''), email)
  where id = p_id;
  perform public.admin_log('tenant.update', 'tenant', p_id,
    format('Edited tenant %s%s', trim(p_name), case when old.full_name <> trim(p_name) then format(' (was %s)', old.full_name) else '' end));
end $$;

create or replace function public.admin_end_tenancy(p_id uuid, p_reason text default null) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  t record;
  v_house text;
begin
  perform public.admin_require();
  select * into t from public.tenants where id = p_id for update;
  if not found then raise exception 'Tenant not found.'; end if;
  if t.property_id is null then raise exception 'This tenancy has already ended.'; end if;
  select name into v_house from public.properties where id = t.property_id;

  update public.tenants
  set last_property_id = property_id, property_id = null, ended_at = now(), connect_code = null, connect_code_expires_at = null
  where id = p_id;

  -- A waiting request to leave is now settled
  update public.move_out_requests
  set status = 'approved', decided_by = auth.uid(), decided_role = 'superadmin', decided_at = now(),
      decision_note = coalesce(nullif(trim(p_reason), ''), decision_note)
  where tenant_id = p_id and status = 'pending';

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (t.landlord_id, t.id, 'general', 'Tenancy ended',
    format('Your tenancy at %s has been ended by Renta UG%s. Your payment history is kept safely.',
      coalesce(v_house, 'your rental'), coalesce(': ' || nullif(trim(p_reason), ''), '')));
  insert into public.staff_notifications (user_id, type, title, body, url)
  values (t.landlord_id, 'admin', 'Tenancy ended by Renta UG',
    format('Renta UG ended %s''s tenancy at %s%s. The room is now vacant and their history is in Records.',
      t.full_name, coalesce(v_house, 'their rental'), coalesce(': ' || nullif(trim(p_reason), ''), '')),
    '/landlord/records');
  perform public.admin_log('tenant.end', 'tenant', p_id,
    format('Ended %s''s tenancy at %s%s', t.full_name, coalesce(v_house, 'their rental'), coalesce(' (' || nullif(trim(p_reason), '') || ')', '')));
end $$;

-- ── Announcements ──
-- p_audience: 'tenants' | 'landlords' | 'everyone'. p_landlord limits it to one landlord (and their tenants).
create or replace function public.admin_broadcast(p_audience text, p_landlord uuid, p_message text) returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_msg text := trim(coalesce(p_message, ''));
  n_t integer := 0;
  n_l integer := 0;
begin
  perform public.admin_require();
  if length(v_msg) < 3 then raise exception 'Write a message first.'; end if;
  if length(v_msg) > 1000 then raise exception 'Keep the message under 1,000 characters.'; end if;
  if p_audience not in ('tenants', 'landlords', 'everyone') then raise exception 'Choose who gets the message.'; end if;

  if p_audience in ('tenants', 'everyone') then
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    select t.landlord_id, t.id, 'general', 'From Renta UG', v_msg
    from public.tenants t
    where t.property_id is not null and t.user_id is not null
      and (p_landlord is null or t.landlord_id = p_landlord);
    get diagnostics n_t = row_count;
  end if;

  if p_audience in ('landlords', 'everyone') then
    insert into public.staff_notifications (user_id, type, title, body, url)
    select p.id, 'admin', 'From Renta UG', v_msg, '/landlord/inbox'
    from public.profiles p
    where p.role = 'landlord' and p.active and (p_landlord is null or p.id = p_landlord);
    get diagnostics n_l = row_count;
  end if;

  perform public.admin_log('broadcast', 'broadcast', p_landlord,
    format('Announcement to %s%s (%s tenant%s, %s landlord%s): %s',
      p_audience, case when p_landlord is not null then ' of one landlord' else '' end,
      n_t, case when n_t = 1 then '' else 's' end, n_l, case when n_l = 1 then '' else 's' end, left(v_msg, 300)));
  return n_t + n_l;
end $$;

-- ── Log an action done elsewhere (e.g. landlord registered / suspended through the server) ──
create or replace function public.admin_note(p_action text, p_type text, p_id uuid, p_summary text) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.admin_require();
  perform public.admin_log(left(p_action, 60), left(p_type, 30), p_id, left(p_summary, 500));
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'admin_update_property(uuid, text, text, bigint)',
    'admin_delete_property(uuid)',
    'admin_update_tenant(uuid, text, text, text)',
    'admin_end_tenancy(uuid, text)',
    'admin_broadcast(text, uuid, text)',
    'admin_note(text, text, uuid, text)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ────────────── 33_landlord_owns_issues.sql ──────────────

-- 33 · landlord issues stay with the landlord
-- The main admin oversees the platform; day-to-day matters between a landlord and their tenants
-- are handled by the landlord alone:
--   • Cash the LANDLORD records counts straight away (they received it). No waiting for Renta UG.
--   • Cash a TENANT reports is confirmed or rejected by their landlord only.
--   • Requests to leave are approved or declined by the landlord only.
--   • The main admin is no longer sent cash or request-to-leave notifications. They can still SEE
--     everything (Activity, Transactions) and step in from the admin console if ever needed
--     (e.g. end a tenancy).
-- Safe to run more than once. No data is deleted.

-- ── Main admin is not notified about landlords' cash ──
create or replace function public.notify_admins(p_type text, p_title text, p_body text) returns void
language sql volatile security definer set search_path = '' as $$ select; $$;

-- ── Only the landlord reviews cash (including any old entries still waiting for Renta UG) ──
create or replace function public.can_review_cash(c public.cash_payments) returns text
language plpgsql stable security definer set search_path = '' as $$
begin
  if public.is_landlord() and c.landlord_id = auth.uid() then return 'landlord'; end if;
  raise exception 'Only the tenant''s landlord can confirm this payment.';
end $$;
revoke execute on function public.can_review_cash(public.cash_payments) from public, anon, authenticated;

-- ── Report / record cash ──
-- Landlord records cash → confirmed immediately (added to the tenant's rent, tenant told once).
-- Tenant reports cash  → their landlord is asked to confirm it.
create or replace function public.submit_cash_payment(
  p_tenant_id uuid,
  p_amount bigint,
  p_paid_on date default null,
  p_note text default null
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
  v_tenant record;
  v_house text;
  v_rent bigint;
  v_outstanding bigint;
  v_pending bigint;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_id uuid;
begin
  select role into v_role from public.profiles where id = me;

  if v_role = 'tenant' then
    select * into v_tenant from public.tenants where id = coalesce(p_tenant_id, public.my_tenant_id()) and user_id = me;
    if not found or v_tenant.property_id is null then raise exception 'You are not connected to a house.'; end if;
  elsif public.is_landlord() then
    select * into v_tenant from public.tenants where id = p_tenant_id and landlord_id = me;
    if not found then raise exception 'Tenant not found.'; end if;
    if v_tenant.property_id is null then raise exception 'This tenant no longer rents from you.'; end if;
    v_role := 'landlord';
  else
    raise exception 'Only tenants and landlords can record cash payments.';
  end if;

  if p_amount is null or p_amount <= 0 then raise exception 'Enter an amount greater than zero.'; end if;
  if v_paid_on > public.kampala_today() then raise exception 'The payment date cannot be in the future.'; end if;

  select name, rent into v_house, v_rent from public.properties where id = v_tenant.property_id;
  v_outstanding := public.tenant_outstanding(v_tenant.id);
  select coalesce(sum(amount), 0) into v_pending from public.cash_payments where tenant_id = v_tenant.id and status = 'pending';

  if p_amount + v_pending > v_outstanding then
    if coalesce(v_rent, 0) <= 0 then
      raise exception 'This house has no monthly rent set, so cash beyond what is owed cannot be recorded.';
    end if;
    if p_amount + v_pending - v_outstanding > v_rent * 24 then
      raise exception '%', format('That pays more than 2 years ahead (rent is %s a month).', public.ugx(v_rent));
    end if;
  end if;

  insert into public.cash_payments (tenant_id, landlord_id, amount, paid_on, note, submitted_by, submitted_role)
  values (v_tenant.id, v_tenant.landlord_id, p_amount, v_paid_on, nullif(trim(p_note), ''), me, v_role)
  returning id into v_id;

  if v_role = 'tenant' then
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (v_tenant.landlord_id, 'cash', 'Cash payment to confirm',
      format('%s says they paid you %s in cash on %s%s. Please confirm the amount you received.',
        v_tenant.full_name, public.ugx(p_amount), to_char(v_paid_on, 'FMDD Mon YYYY'), coalesce(' for ' || v_house, '')),
      '/landlord/payments');
  else
    perform public.confirm_cash_payment(v_id, null); -- the landlord received it: it counts now
  end if;

  return v_id;
end $$;

-- ── Tenant asks to leave: only their landlord is asked ──
create or replace function public.request_move_out(p_rating int, p_review text, p_reason text, p_details text default null)
returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  t record;
  v_house text;
  v_id uuid;
begin
  select * into t from public.tenants where user_id = me and property_id is not null;
  if not found then raise exception 'You are not renting a room right now.'; end if;
  if exists (select 1 from public.move_out_requests where tenant_id = t.id and status = 'pending') then
    raise exception 'You already have a request waiting for approval.';
  end if;
  if nullif(trim(p_reason), '') is null then raise exception 'Tell us why you are leaving.'; end if;
  if p_rating is not null and (p_rating < 1 or p_rating > 5) then raise exception 'Choose a rating from 1 to 5.'; end if;

  insert into public.move_out_requests (tenant_id, landlord_id, property_id, user_id, rating, review, reason, details)
  values (t.id, t.landlord_id, t.property_id, me, p_rating, nullif(trim(p_review), ''), trim(p_reason), nullif(trim(p_details), ''))
  returning id into v_id;

  select name into v_house from public.properties where id = t.property_id;
  insert into public.staff_notifications (user_id, type, title, body, url)
  values (t.landlord_id, 'move_out', 'Request to leave',
    format('%s has asked to leave %s. Reason: %s. Please review and approve or decline.', t.full_name, coalesce(v_house, 'their room'), trim(p_reason)),
    '/landlord/move-outs');
  return v_id;
end $$;

-- ── Landlord approves or declines (their own tenants only) ──
create or replace function public.decide_move_out(p_id uuid, p_approve boolean, p_note text default null) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  r public.move_out_requests;
  t record;
  v_house text;
begin
  select * into r from public.move_out_requests where id = p_id for update;
  if not found then raise exception 'Request not found.'; end if;
  if r.status <> 'pending' then raise exception 'This request has already been %.', r.status; end if;
  if not (public.is_landlord() and r.landlord_id = auth.uid()) then
    raise exception 'Only the tenant''s landlord can decide on this request.';
  end if;

  select * into t from public.tenants where id = r.tenant_id;
  select name into v_house from public.properties where id = coalesce(t.property_id, r.property_id);

  update public.move_out_requests
  set status = case when p_approve then 'approved' else 'declined' end,
      decided_by = auth.uid(), decided_role = 'landlord', decided_at = now(), decision_note = nullif(trim(p_note), '')
  where id = r.id;

  if p_approve then
    if t.property_id is not null then
      update public.tenants
      set last_property_id = property_id, property_id = null, ended_at = now(), connect_code = null, connect_code_expires_at = null
      where id = t.id;
    end if;
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (r.landlord_id, r.tenant_id, 'general', 'Move-out approved',
      format('Your request to leave %s has been approved. Thank you for staying with us. Your payment history is kept safely.', coalesce(v_house, 'your room')));
  else
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (r.landlord_id, r.tenant_id, 'general', 'Move-out request declined',
      format('Your request to leave %s was not approved%s. Please talk to your landlord.', coalesce(v_house, 'your room'), coalesce(': ' || nullif(trim(p_note), ''), '')));
  end if;
end $$;

-- Old main-admin inbox items about landlords' cash and requests to leave: mark as read
update public.staff_notifications s set read = true
from public.profiles p
where p.id = s.user_id and p.role = 'superadmin' and s.type in ('cash', 'move_out') and not s.read;

revoke execute on function public.submit_cash_payment(uuid, bigint, date, text) from public, anon;
revoke execute on function public.request_move_out(int, text, text, text) from public, anon;
revoke execute on function public.decide_move_out(uuid, boolean, text) from public, anon;
grant execute on function public.submit_cash_payment(uuid, bigint, date, text) to authenticated;
grant execute on function public.request_move_out(int, text, text, text) to authenticated;
grant execute on function public.decide_move_out(uuid, boolean, text) to authenticated;

-- ────────────── 34_archive_and_clear.sql ──────────────

-- 34 · archive & clear the platform
-- The main admin can wipe every landlord and tenant from Renta UG in one go (e.g. to start fresh).
-- BEFORE anything is deleted, a full copy of everything they ever entered is saved in
-- platform_archives. Only the main admin can read the archive (Health & settings → Archives).
--
-- Kept:    the main admin account, the activity log (admin_audit), the archives themselves.
-- Deleted: landlord + tenant accounts and profiles, properties, rentals, tenant records, rent
--          months, payments, receipts, cash, mobile money attempts, requests to leave,
--          notifications, inbox messages and phones registered for notifications.
--
-- admin_archive_and_clear() can only be run by the server (service role). The server checks the
-- caller is the main admin, runs it, then deletes the login accounts it returns.
-- Safe to run this file more than once.

create table if not exists public.platform_archives (
  id uuid primary key default gen_random_uuid(),
  created_by uuid references auth.users (id) on delete set null,
  note text,
  counts jsonb not null default '{}'::jsonb,
  data jsonb not null,
  created_at timestamptz not null default now()
);
alter table public.platform_archives enable row level security;
drop policy if exists "archives superadmin read" on public.platform_archives;
create policy "archives superadmin read" on public.platform_archives for select to authenticated using (public.is_superadmin());
revoke all on public.platform_archives from anon, authenticated;
grant select on public.platform_archives to authenticated;
grant all on public.platform_archives to service_role;

create or replace function public.admin_archive_and_clear(p_actor uuid, p_note text default null) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_users uuid[];
  v_data jsonb;
  v_counts jsonb;
  v_id uuid;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'superadmin') then
    raise exception 'Only the main admin can do this.';
  end if;

  select coalesce(array_agg(id), '{}') into v_users from public.profiles where role in ('landlord', 'tenant');

  -- 1. Full copy of everything
  v_data := jsonb_build_object(
    'landlords',         coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.profiles x where x.role = 'landlord'), '[]'),
    'tenant_accounts',   coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.profiles x where x.role = 'tenant'), '[]'),
    'rentals',           coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.rentals x), '[]'),
    'properties',        coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.properties x), '[]'),
    'tenants',           coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.tenants x), '[]'),
    'payments',          coalesce((select jsonb_agg(to_jsonb(x) order by x.period) from public.payments x), '[]'),
    'payment_receipts',  coalesce((select jsonb_agg(to_jsonb(x) order by x.received_at) from public.payment_receipts x), '[]'),
    'cash_payments',     coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.cash_payments x), '[]'),
    'momo_attempts',     coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.momo_attempts x), '[]'),
    'move_out_requests', coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.move_out_requests x), '[]'),
    'notifications',     coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.notifications x), '[]'),
    'inbox',             coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.staff_notifications x where x.user_id = any (v_users)), '[]')
  );
  select jsonb_object_agg(k, jsonb_array_length(v)) into v_counts from jsonb_each(v_data) as e(k, v);
  v_counts := v_counts || jsonb_build_object('collected', coalesce((select sum(amount_paid) from public.payments), 0));

  insert into public.platform_archives (created_by, note, counts, data)
  values (p_actor, nullif(trim(p_note), ''), v_counts, v_data)
  returning id into v_id;

  -- 2. Clear (children first)
  delete from public.notifications where true;
  delete from public.payment_receipts where true;
  delete from public.cash_payments where true;
  delete from public.momo_attempts where true;
  delete from public.move_out_requests where true;
  delete from public.payments where true;
  delete from public.tenants where true;
  delete from public.properties where true;
  delete from public.rentals where true;
  delete from public.staff_notifications where user_id = any (v_users);
  delete from public.push_subscriptions where user_id = any (v_users);
  delete from public.profiles where id = any (v_users);

  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (p_actor, 'platform.clear', 'archive', v_id,
    format('Archived and cleared the platform: %s landlords, %s tenant accounts, %s properties, %s tenant records, %s payments',
      v_counts ->> 'landlords', v_counts ->> 'tenant_accounts', v_counts ->> 'properties', v_counts ->> 'tenants', v_counts ->> 'payment_receipts'));

  return jsonb_build_object('archive_id', v_id, 'counts', v_counts, 'user_ids', to_jsonb(v_users));
end $$;

revoke execute on function public.admin_archive_and_clear(uuid, text) from public, anon, authenticated;
grant execute on function public.admin_archive_and_clear(uuid, text) to service_role;

-- ────────────── 35_consistency.sql ──────────────

-- 35 · keep the numbers in agreement
-- Every amount paid on a rent month must have a matching payment record (payment_receipts), because
-- Transactions, the admin statistics and the landlord reports add up the records. Older payments made
-- before payment records existed are filled in here with the method, reference and date the rent month
-- already has. Only the missing difference is added, so running this again changes nothing.
-- Safe to run more than once. No data is deleted.

insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, reference, note, received_at)
select p.id, p.tenant_id, p.landlord_id,
       p.amount_paid - coalesce(r.total, 0),
       coalesce(nullif(p.method, ''), 'Payment'),
       p.reference,
       'Recorded before payment records existed',
       coalesce(p.paid_at, p.created_at, now())
from public.payments p
left join (select payment_id, sum(amount) as total from public.payment_receipts group by payment_id) r on r.payment_id = p.id
where p.amount_paid > coalesce(r.total, 0);

-- ────────────── 36_part_payments.sql ──────────────

-- 36 · part payments: a month starts counting once at least 60% of its rent is paid
--
--  • A tenant can pay part of what they owe (not less than 60%). The rest stays as their balance due.
--  • Rental time grows by one month the moment a month's rent reaches 60% paid (or is fully paid in
--    one go). Paying the remaining 40% later does not add another month.
--  • A new tenant starts with no rental time; it starts on the day of their first qualifying payment.
--
-- Safe to run more than once. No data is deleted.

create or replace function public.extend_rental_time() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (coalesce(new.paid_at, now()) at time zone 'Africa/Kampala')::date;
  v_now_ok boolean;
  v_was_ok boolean := false;
begin
  v_now_ok := new.status = 'paid' or (new.amount > 0 and new.amount_paid * 10 >= new.amount * 6);
  if tg_op = 'UPDATE' then
    v_was_ok := old.status = 'paid' or (old.amount > 0 and old.amount_paid * 10 >= old.amount * 6);
  end if;
  if not v_now_ok or v_was_ok then
    return new;
  end if;
  update public.tenants
  set lease_start = coalesce(lease_start, v_day),
      lease_end = (coalesce(lease_end, v_day) + interval '1 month')::date
  where id = new.tenant_id and property_id is not null;
  return new;
end $$;

drop trigger if exists payments_extend_rental_time on public.payments;
create trigger payments_extend_rental_time
  after insert or update of status, amount_paid on public.payments
  for each row execute function public.extend_rental_time();

-- One-time catch-up: tenants with no rental time yet who already have a month at 60%+ paid.
-- Never again once part payments buy days (52 adds payments.month_credited).
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'payments' and column_name = 'month_credited'
  ) then
    update public.tenants t
    set lease_start = s.start_day,
        lease_end = (s.start_day + make_interval(months => s.months))::date
    from (
      select p.tenant_id,
             min((coalesce(p.paid_at, p.created_at) at time zone 'Africa/Kampala')::date) as start_day,
             count(*)::int as months
      from public.payments p
      where p.amount > 0 and (p.status = 'paid' or p.amount_paid * 10 >= p.amount * 6)
      group by p.tenant_id
    ) s
    where t.id = s.tenant_id and t.property_id is not null and t.lease_end is null;
  end if;
end $$;

-- ────────────── 37_email_verification.sql ──────────────

-- 37 · email verification codes for new sign-ups
--
-- A new person fills in the sign-up form; the server emails them a 6-character code (letters and
-- numbers) that works for 20 minutes. The account is only created once the right code is entered, so
-- nobody can register with an email they don't own. This table holds the waiting sign-ups.
--
-- It is only ever read and written by the server (service role). Nobody can read it from the app.
-- Safe to run more than once.

create table if not exists public.email_verifications (
  email text primary key,
  full_name text not null,
  password_enc text not null, -- encrypted by the server; removed as soon as the account is created
  code_hash text not null,
  expires_at timestamptz not null,
  attempts int not null default 0,
  sent_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

alter table public.email_verifications enable row level security; -- no policies = closed to the app
revoke all on public.email_verifications from public, anon, authenticated;

-- Tidy up expired sign-ups every hour (pg_cron is already used for the reminders)
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'renta-clean-email-verifications';
    perform cron.schedule('renta-clean-email-verifications', '17 * * * *',
      $job$delete from public.email_verifications where expires_at < now() - interval '1 hour'$job$);
  end if;
exception when others then
  null; -- cleaning up is optional: the server also removes expired rows itself
end $$;

-- ────────────── 38_app_downloads.sql ──────────────

-- App downloads (Google Play + App Store), shown to the main admin under "Downloads".
-- The stores don't send their numbers to us, so the main admin types them in from
-- Google Play Console / App Store Connect. Run once in Supabase → SQL Editor.

create table if not exists public.app_downloads (
  platform text primary key check (platform in ('android', 'ios')),
  downloads integer not null default 0 check (downloads >= 0),
  store_url text,
  note text,
  updated_at timestamptz not null default now()
);

insert into public.app_downloads (platform) values ('android'), ('ios') on conflict do nothing;

alter table public.app_downloads enable row level security;

-- New tables are not opened to signed-in users automatically; the policies below still limit it to the main admin
grant select, update on public.app_downloads to authenticated;
grant all on public.app_downloads to service_role;

drop policy if exists "downloads superadmin read" on public.app_downloads;
create policy "downloads superadmin read" on public.app_downloads for select to authenticated using (public.is_superadmin());

drop policy if exists "downloads superadmin write" on public.app_downloads;
create policy "downloads superadmin write" on public.app_downloads for update to authenticated
  using (public.is_superadmin()) with check (public.is_superadmin());

-- ────────────── 40_app_installs.sql ──────────────

-- 40 · live app install counts (replaces the typed-in downloads of 38)
-- Each phone that opens the Google Play app or the App Store app registers itself ONCE (a random device code, no personal details). The main admin's
-- Downloads page counts these rows live, so nobody types numbers in any more.
-- Run once in Supabase → SQL Editor. Safe to run more than once.

create table if not exists public.app_installs (
  device_id text primary key,
  platform text not null check (platform in ('android', 'ios')),
  first_seen timestamptz not null default now(),
  last_seen timestamptz not null default now()
);
create index if not exists app_installs_platform_idx on public.app_installs (platform);

alter table public.app_installs enable row level security;
drop policy if exists "installs superadmin read" on public.app_installs;
create policy "installs superadmin read" on public.app_installs for select to authenticated using (public.is_superadmin());

-- Nobody writes to the table directly; phones call register_install below
revoke all on public.app_installs from public, anon, authenticated;
grant select on public.app_installs to authenticated;
grant all on public.app_installs to service_role;

create or replace function public.register_install(p_device text, p_platform text) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if p_platform not in ('android', 'ios') or p_device is null or length(p_device) not between 16 and 64 then
    return;
  end if;
  insert into public.app_installs (device_id, platform) values (p_device, p_platform)
  on conflict (device_id) do update set last_seen = now();
end $$;

revoke execute on function public.register_install(text, text) from public;
grant execute on function public.register_install(text, text) to anon, authenticated;

do $$ begin
  alter publication supabase_realtime add table public.app_installs;
exception when duplicate_object then null; end $$;

-- Home-screen (web) installs are not counted any more
delete from public.app_installs where platform = 'web';

-- The old typed-in table is no longer used
drop table if exists public.app_downloads;

-- ────────────── 41_manual_mobile_money.sql ──────────────

-- 41 · mobile money sent straight to the landlord + rent cycles + error reports + health checks
--
--  Mobile money (no payment company in between)
--   • Each landlord adds the numbers they receive money on (MTN, Airtel) with the
--     registered name the network shows: landlord_pay_accounts.
--   • Every tenant gets their own one-word payment reason (tenants.pay_code, e.g. JOHN427). They type
--     it as the "reason" when they send money, so the landlord can match the payment.
--   • The tenant sends the money with their phone, then taps "I've paid". That creates a payment
--     WAITING FOR THE LANDLORD (cash_payments, method = 'mobile_money'). The tenant is told it is
--     being reviewed. When the landlord confirms, it counts exactly like cash: unpaid rent first,
--     then months ahead, saved as "Mobile money".
--   • A landlord can also record mobile money for a tenant without a smartphone: it counts at once.
--
--  Rent cycles
--   • The landlord chooses the date of the FIRST payment: the tenant's first month starts that day.
--   • After that, each month runs on from the day the last one ended. Days after the end that are not
--     paid for are "debt days": they are taken from the next month (the next month still ends one
--     month after the old end), and the tenant is told so when the payment is confirmed.
--
--  Error reports + health checks (main admin)
--   • error_reports: errors from any page or the server, grouped (same error = one row + a count).
--   • health_checks: the server checks every part of the system every 20 minutes and keeps the result.
--
-- Safe to run more than once. No data is deleted.

-- ── Landlord receiving numbers ──
create table if not exists public.landlord_pay_accounts (
  id uuid primary key default gen_random_uuid(),
  landlord_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  network text not null,
  phone text not null,
  account_name text not null,
  dial_code text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (landlord_id, network)
);
alter table public.landlord_pay_accounts enable row level security;

-- Only MTN and Airtel (Lycamobile was removed; drops any Lyca number saved by an earlier version). Bank accounts
-- (68, 69, 83) are kept: this file runs again with every update_existing.sql, after landlords have added them.
delete from public.landlord_pay_accounts where network not in ('mtn', 'airtel', 'bank', 'bank2', 'bank3', 'bank4');
alter table public.landlord_pay_accounts drop constraint if exists landlord_pay_accounts_network_check;
alter table public.landlord_pay_accounts add constraint landlord_pay_accounts_network_check
  check (network in ('mtn', 'airtel', 'bank', 'bank2', 'bank3', 'bank4'));

drop policy if exists "pay accounts landlord" on public.landlord_pay_accounts;
drop policy if exists "pay accounts tenant read" on public.landlord_pay_accounts;
drop policy if exists "pay accounts admin read" on public.landlord_pay_accounts;
create policy "pay accounts landlord" on public.landlord_pay_accounts for all to authenticated
  using (public.is_landlord() and landlord_id = auth.uid())
  with check (public.is_landlord() and landlord_id = auth.uid());
create policy "pay accounts tenant read" on public.landlord_pay_accounts for select to authenticated
  using (landlord_id = public.my_landlord_id());
create policy "pay accounts admin read" on public.landlord_pay_accounts for select to authenticated
  using (public.is_superadmin());

revoke all on public.landlord_pay_accounts from anon;
grant select, insert, update, delete on public.landlord_pay_accounts to authenticated;
grant all on public.landlord_pay_accounts to service_role;

do $$ begin
  alter publication supabase_realtime add table public.landlord_pay_accounts;
exception when duplicate_object then null; end $$;

-- ── One payment word per tenant ──
alter table public.tenants add column if not exists pay_code text;
create unique index if not exists tenants_pay_code_key on public.tenants (pay_code) where pay_code is not null;

create or replace function public.new_pay_code(p_name text) returns text
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_base text := upper(left(regexp_replace(split_part(trim(coalesce(p_name, '')), ' ', 1), '[^A-Za-z]', '', 'g'), 6));
  v_code text;
begin
  if length(v_base) < 2 then v_base := 'RENT'; end if;
  loop
    v_code := v_base || (100 + floor(random() * 900))::int;
    exit when not exists (select 1 from public.tenants where pay_code = v_code);
  end loop;
  return v_code;
end $$;
revoke execute on function public.new_pay_code(text) from public, anon, authenticated;

create or replace function public.set_tenant_pay_code() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.pay_code is null then new.pay_code := public.new_pay_code(new.full_name); end if;
  return new;
end $$;
drop trigger if exists tenants_pay_code on public.tenants;
create trigger tenants_pay_code before insert on public.tenants
  for each row execute function public.set_tenant_pay_code();

-- Existing tenants: one at a time, so every word stays unique
do $$
declare r record;
begin
  for r in select id, full_name from public.tenants where pay_code is null loop
    update public.tenants set pay_code = public.new_pay_code(r.full_name) where id = r.id;
  end loop;
end $$;

-- ── Payments waiting for the landlord: cash OR mobile money ──
alter table public.cash_payments add column if not exists method text not null default 'cash';
alter table public.cash_payments add column if not exists network text;
do $$ begin
  alter table public.cash_payments add constraint cash_payments_method_check check (method in ('cash', 'mobile_money'));
exception when duplicate_object then null; end $$;

-- ── Rental time: the first month starts on the date the landlord chose ──
create or replace function public.extend_rental_time() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (coalesce(new.paid_at, now()) at time zone 'Africa/Kampala')::date;
  v_now_ok boolean;
  v_was_ok boolean := false;
begin
  v_now_ok := new.status = 'paid' or (new.amount > 0 and new.amount_paid * 10 >= new.amount * 6);
  if tg_op = 'UPDATE' then
    v_was_ok := old.status = 'paid' or (old.amount > 0 and old.amount_paid * 10 >= old.amount * 6);
  end if;
  if not v_now_ok or v_was_ok then
    return new;
  end if;
  -- New tenant: from their start date (chosen by the landlord). Otherwise straight on from the old end,
  -- so late (debt) days are not given back.
  update public.tenants
  set lease_start = coalesce(lease_start, v_day),
      lease_end = (coalesce(lease_end, lease_start, v_day) + interval '1 month')::date
  where id = new.tenant_id and property_id is not null;
  return new;
end $$;

-- ── Report / record a payment (cash or mobile money) ──
-- Tenant: reports it → their landlord confirms. Landlord: records it → it counts straight away.
create or replace function public.submit_payment(
  p_tenant_id uuid,
  p_amount bigint,
  p_paid_on date default null,
  p_note text default null,
  p_method text default 'cash',
  p_network text default null
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
  v_tenant record;
  v_house text;
  v_rent bigint;
  v_outstanding bigint;
  v_pending bigint;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_method text := coalesce(nullif(p_method, ''), 'cash');
  v_network text := nullif(lower(p_network), '');
  v_net_label text;
  v_id uuid;
begin
  if v_method not in ('cash', 'mobile_money') then raise exception 'Choose cash or mobile money.'; end if;
  if v_method = 'mobile_money' and v_network is not null and v_network not in ('mtn', 'airtel') then
    raise exception 'Choose MTN or Airtel.';
  end if;
  v_net_label := case v_network when 'mtn' then 'MTN' when 'airtel' then 'Airtel' end;

  select role into v_role from public.profiles where id = me;
  if v_role = 'tenant' then
    select * into v_tenant from public.tenants where id = coalesce(p_tenant_id, public.my_tenant_id()) and user_id = me;
    if not found or v_tenant.property_id is null then raise exception 'You are not connected to a house.'; end if;
    if (select count(*) from public.cash_payments where tenant_id = v_tenant.id and status = 'pending') >= 3 then
      raise exception 'You already have payments waiting for your landlord. Wait for them to be checked first.';
    end if;
    if v_method = 'mobile_money' and not exists (
      select 1 from public.landlord_pay_accounts where landlord_id = v_tenant.landlord_id and network = v_network
    ) then
      raise exception 'Your landlord has not added a number for this network.';
    end if;
  elsif public.is_landlord() then
    select * into v_tenant from public.tenants where id = p_tenant_id and landlord_id = me;
    if not found then raise exception 'Tenant not found.'; end if;
    if v_tenant.property_id is null then raise exception 'This tenant no longer rents from you.'; end if;
    v_role := 'landlord';
  else
    raise exception 'Only tenants and landlords can record payments.';
  end if;

  if p_amount is null or p_amount <= 0 then raise exception 'Enter an amount greater than zero.'; end if;
  if v_paid_on > public.kampala_today() then raise exception 'The payment date cannot be in the future.'; end if;
  if v_paid_on < public.kampala_today() - 366 then raise exception 'The payment date is more than a year ago.'; end if;

  select name, rent into v_house, v_rent from public.properties where id = v_tenant.property_id;
  v_outstanding := public.tenant_outstanding(v_tenant.id);
  select coalesce(sum(amount), 0) into v_pending from public.cash_payments where tenant_id = v_tenant.id and status = 'pending';

  if p_amount + v_pending > v_outstanding then
    if coalesce(v_rent, 0) <= 0 then
      raise exception 'This house has no monthly rent set, so money beyond what is owed cannot be recorded.';
    end if;
    if p_amount + v_pending - v_outstanding > v_rent * 24 then
      raise exception '%', format('That pays more than 2 years ahead (rent is %s a month).', public.ugx(v_rent));
    end if;
  end if;

  insert into public.cash_payments (tenant_id, landlord_id, amount, paid_on, note, submitted_by, submitted_role, method, network)
  values (v_tenant.id, v_tenant.landlord_id, p_amount, v_paid_on, nullif(trim(p_note), ''), me, v_role, v_method, v_network)
  returning id into v_id;

  if v_role = 'tenant' then
    if v_method = 'mobile_money' then
      insert into public.staff_notifications (user_id, type, title, body, url)
      values (v_tenant.landlord_id, 'cash', 'Mobile money to confirm',
        format('%s says they sent you %s on %s with the reason %s%s. Check your phone, then confirm it.',
          v_tenant.full_name, public.ugx(p_amount), coalesce(v_net_label, 'mobile money'), coalesce(v_tenant.pay_code, '—'),
          coalesce(' (' || v_house || ')', '')),
        '/landlord/payments');
      insert into public.notifications (landlord_id, tenant_id, type, title, body)
      values (v_tenant.landlord_id, v_tenant.id, 'payment', 'Payment being reviewed',
        format('We received your %s payment of %s. Your landlord is checking it and your rent will be updated soon.',
          coalesce(v_net_label, 'mobile money'), public.ugx(p_amount)));
    else
      insert into public.staff_notifications (user_id, type, title, body, url)
      values (v_tenant.landlord_id, 'cash', 'Cash payment to confirm',
        format('%s says they paid you %s in cash on %s%s. Please confirm the amount you received.',
          v_tenant.full_name, public.ugx(p_amount), to_char(v_paid_on, 'FMDD Mon YYYY'), coalesce(' for ' || v_house, '')),
        '/landlord/payments');
    end if;
  else
    perform public.confirm_cash_payment(v_id, null); -- the landlord received it: it counts now
  end if;

  return v_id;
end $$;

-- Older app versions call this name: cash only
create or replace function public.submit_cash_payment(
  p_tenant_id uuid,
  p_amount bigint,
  p_paid_on date default null,
  p_note text default null
) returns uuid
language sql volatile security definer set search_path = '' as $$
  select public.submit_payment(p_tenant_id, p_amount, p_paid_on, p_note, 'cash', null);
$$;

-- ── Confirm: unpaid rent first, then months ahead. Tells the tenant about debt days. ──
create or replace function public.confirm_cash_payment(p_id uuid, p_amount bigint default null) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.cash_payments;
  v_reviewer text;
  v_amount bigint;
  v_left bigint;
  v_take bigint;
  v_completed text[] := '{}';
  v_ahead int := 0;
  v_balance_after bigint;
  v_tenant record;
  v_rent bigint;
  v_period text;
  v_charge uuid;
  v_label text;
  v_paid_at timestamptz;
  v_old_end date;
  v_new_end date;
  v_debt int := 0;
  v_days int;
  r record;
begin
  select * into c from public.cash_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment has already been %.', c.status; end if;
  v_reviewer := public.can_review_cash(c);

  v_amount := coalesce(p_amount, c.amount);
  if v_amount <= 0 then raise exception 'Enter an amount greater than zero.'; end if;
  -- Saved on the receipt and the rent month: "MTN Mobile Money", "Airtel Money" or "Cash"
  v_label := case when c.method = 'mobile_money'
    then case c.network when 'mtn' then 'MTN Mobile Money' when 'airtel' then 'Airtel Money' else 'Mobile money' end
    else 'Cash' end;
  v_paid_at := c.paid_on::timestamptz + interval '12 hours';

  select * into v_tenant from public.tenants where id = c.tenant_id;
  select rent into v_rent from public.properties where id = v_tenant.property_id;
  if v_amount > public.tenant_outstanding(c.tenant_id) then
    if v_tenant.property_id is null or coalesce(v_rent, 0) <= 0 then
      raise exception 'That is more than the unpaid rent of %, and there is no monthly rent to pay ahead.', public.ugx(public.tenant_outstanding(c.tenant_id));
    end if;
    if v_amount - public.tenant_outstanding(c.tenant_id) > v_rent * 24 then
      raise exception 'That pays more than 2 years ahead.';
    end if;
  end if;

  -- First payment: the tenant's first month starts on the day it was paid (chosen by the landlord)
  v_old_end := v_tenant.lease_end;
  if v_old_end is null and v_tenant.property_id is not null then
    update public.tenants set lease_start = c.paid_on where id = c.tenant_id;
  end if;

  v_left := v_amount;

  -- 1. Unpaid rent, oldest first
  for r in
    select * from public.payments
    where tenant_id = c.tenant_id and status = 'pending'
    order by due_date, period
    for update
  loop
    exit when v_left <= 0;
    v_take := least(v_left, r.amount - r.amount_paid);
    v_left := v_left - v_take;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, note, received_at, recorded_by)
    values (r.id, c.tenant_id, c.landlord_id, v_take, v_label, c.note, v_paid_at, me);

    update public.payments
    set amount_paid = amount_paid + v_take,
        status = case when amount_paid + v_take >= amount then 'paid' else 'pending' end,
        paid_at = case when amount_paid + v_take >= amount then v_paid_at else paid_at end,
        method = v_label
    where id = r.id;

    if r.amount_paid + v_take >= r.amount then
      v_completed := v_completed || to_char(to_date(r.period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
  end loop;

  -- 2. Whatever is left pays the next months ahead
  while v_left > 0 loop
    v_period := public.next_rent_period(c.tenant_id);
    v_take := least(v_left, v_rent);

    insert into public.payments (landlord_id, tenant_id, property_id, period, amount, amount_paid, due_date, status, paid_at, method)
    values (
      c.landlord_id, c.tenant_id, v_tenant.property_id, v_period, v_rent, v_take,
      to_date(v_period || '-05', 'YYYY-MM-DD'),
      case when v_take >= v_rent then 'paid' else 'pending' end,
      case when v_take >= v_rent then v_paid_at end,
      v_label)
    returning id into v_charge;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, note, received_at, recorded_by)
    values (v_charge, c.tenant_id, c.landlord_id, v_take, v_label, c.note, v_paid_at, me);

    if v_take >= v_rent then
      v_completed := v_completed || to_char(to_date(v_period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
    v_left := v_left - v_take;
  end loop;

  update public.cash_payments
  set status = 'confirmed', confirmed_amount = v_amount, reviewed_by = me, reviewed_role = v_reviewer, reviewed_at = now()
  where id = c.id;

  v_balance_after := public.tenant_outstanding(c.tenant_id);
  select lease_end into v_new_end from public.tenants where id = c.tenant_id;
  if v_old_end is not null and c.paid_on > v_old_end then
    v_debt := c.paid_on - v_old_end;
  end if;
  if v_new_end is not null then
    v_days := v_new_end - greatest(c.paid_on, coalesce(v_old_end, c.paid_on));
    -- Whole months paid beyond the month running today (from the real rent cycle, not calendar months)
    if v_new_end is distinct from v_old_end then
      select (extract(year from a) * 12 + extract(month from a))::int into v_ahead
      from (select age(v_new_end, public.kampala_today()) as a) x;
      v_ahead := greatest(0, v_ahead);
    end if;
  end if;

  -- Tenant (also sent by SMS when SMS is switched on)
  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'payment', 'Payment confirmation',
    format('Your %s payment of %s made on %s has been successfully received and confirmed by %s%s.%s%s%s %s',
      case when c.method = 'mobile_money' then 'mobile money' else 'cash' end,
      public.ugx(v_amount),
      to_char(c.paid_on, 'FMDD Mon YYYY'),
      case when v_reviewer = 'superadmin' then 'Renta UG' else 'your landlord' end,
      case when v_amount <> c.amount then format(' (you reported %s)', public.ugx(c.amount)) else '' end,
      case when v_debt > 0 and v_new_end is distinct from v_old_end then format(' You paid %s day%s late: those debt days were taken from your new month.',
        v_debt, case when v_debt = 1 then '' else 's' end) else '' end,
      case when v_new_end is not null and v_new_end is distinct from v_old_end
        then format(' Your rent now runs to %s.', to_char(v_new_end, 'FMDD Mon YYYY')) else '' end,
      case when v_ahead > 0 then format(' That includes %s month%s paid ahead.', v_ahead, case when v_ahead = 1 then '' else 's' end) else '' end,
      case when v_balance_after = 0 then 'You have no outstanding balance. Thank you.'
           else format('Outstanding balance: %s.', public.ugx(v_balance_after)) end));

  return json_build_object(
    'applied', v_amount, 'balance_after', v_balance_after, 'completed', array_to_json(v_completed),
    'months_ahead', v_ahead, 'debt_days', v_debt, 'paid_to', v_new_end, 'days', v_days);
end $$;

-- ── Reject ──
create or replace function public.reject_cash_payment(p_id uuid, p_reason text default null) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.cash_payments;
  v_reviewer text;
  v_reason text := nullif(trim(p_reason), '');
begin
  select * into c from public.cash_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment has already been %.', c.status; end if;
  v_reviewer := public.can_review_cash(c);

  update public.cash_payments
  set status = 'rejected', reject_reason = v_reason, reviewed_by = me, reviewed_role = v_reviewer, reviewed_at = now()
  where id = c.id;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'payment', 'Payment not confirmed',
    format('Your %s payment of %s from %s could not be confirmed by your landlord%s. Please contact them.',
      case when c.method = 'mobile_money' then 'mobile money' else 'cash' end,
      public.ugx(c.amount), to_char(c.paid_on, 'FMDD Mon YYYY'), coalesce(': ' || v_reason, '')));
end $$;

revoke execute on function public.submit_payment(uuid, bigint, date, text, text, text) from public, anon;
revoke execute on function public.submit_cash_payment(uuid, bigint, date, text) from public, anon;
revoke execute on function public.confirm_cash_payment(uuid, bigint) from public, anon;
revoke execute on function public.reject_cash_payment(uuid, text) from public, anon;
grant execute on function public.submit_payment(uuid, bigint, date, text, text, text) to authenticated;
grant execute on function public.submit_cash_payment(uuid, bigint, date, text) to authenticated;
grant execute on function public.confirm_cash_payment(uuid, bigint) to authenticated;
grant execute on function public.reject_cash_payment(uuid, text) to authenticated;

-- ── Overdue reminder: same timing as 31 (once, then every 3 days, 08:00–20:00), wording about debt days ──
create or replace function public.send_overdue_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  today date := public.kampala_today();
  v_hour integer := extract(hour from now() at time zone 'Africa/Kampala');
  n integer;
begin
  if v_hour < 8 or v_hour >= 20 then return 0; end if;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  select t.landlord_id, t.id, 'rent_due', 'Rent reminder',
    case when o.amount > 0
      then format('%s for %s has been unpaid since %s. Please pay on the Payments page.',
             public.ugx(o.amount::bigint), p.name, to_char(o.since, 'FMDD Mon YYYY'))
      else format('Your rent month for %s ended on %s. You now have %s debt day%s: they will be taken from your next month, which still runs from %s. Please pay soon.',
             p.name, to_char(t.lease_end, 'FMDD Mon YYYY'), today - t.lease_end,
             case when today - t.lease_end = 1 then '' else 's' end, to_char(t.lease_end, 'FMDD Mon')) end
  from public.tenants t
  join public.properties p on p.id = t.property_id
  cross join lateral (
    select coalesce(sum(amount - amount_paid), 0) as amount, min(due_date) as since
    from public.payments where tenant_id = t.id and status = 'pending' and due_date < today
  ) o
  where t.property_id is not null
    and t.user_id is not null
    and (o.amount > 0 or (t.lease_end is not null and t.lease_end < today))
    and not exists (
      select 1 from public.notifications x
      where x.tenant_id = t.id and x.type = 'rent_due' and x.created_at > now() - interval '71 hours'
    );
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.send_overdue_reminders() from public, anon, authenticated;

-- ── Error reports (any page, the server, the health checks) ──
create table if not exists public.error_reports (
  id uuid primary key default gen_random_uuid(),
  source text not null default 'app' check (source in ('app', 'server', 'health')),
  area text,
  message text not null,
  detail text,
  url text,
  user_id uuid,
  user_role text,
  user_agent text,
  fingerprint text not null,
  count int not null default 1,
  status text not null default 'open' check (status in ('open', 'fixed', 'ignored')),
  auto_fixed boolean not null default false,
  first_seen timestamptz not null default now(),
  last_seen timestamptz not null default now()
);
create index if not exists error_reports_last_seen_idx on public.error_reports (last_seen desc);
create unique index if not exists error_reports_open_key on public.error_reports (fingerprint) where status = 'open';
alter table public.error_reports enable row level security;

drop policy if exists "errors admin read" on public.error_reports;
drop policy if exists "errors admin update" on public.error_reports;
drop policy if exists "errors admin delete" on public.error_reports;
create policy "errors admin read" on public.error_reports for select to authenticated using (public.is_superadmin());
create policy "errors admin update" on public.error_reports for update to authenticated using (public.is_superadmin()) with check (public.is_superadmin());
create policy "errors admin delete" on public.error_reports for delete to authenticated using (public.is_superadmin());
revoke all on public.error_reports from anon, authenticated;
grant select, update, delete on public.error_reports to authenticated;
grant all on public.error_reports to service_role;

do $$ begin
  alter publication supabase_realtime add table public.error_reports;
exception when duplicate_object then null; end $$;

-- Anyone (even signed out) can report an error; the same error is counted, not repeated.
-- The main admin is told the first time a new error appears.
create or replace function public.report_error(
  p_source text, p_area text, p_message text, p_detail text default null, p_url text default null,
  p_user_agent text default null, p_auto_fixed boolean default false
) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_source text := case when p_source in ('app', 'server', 'health') then p_source else 'app' end;
  v_message text := left(coalesce(nullif(trim(p_message), ''), 'Unknown error'), 500);
  v_area text := left(nullif(trim(p_area), ''), 120);
  v_fp text;
  v_role text;
  v_new boolean := false;
begin
  -- Same error = same message in the same area (numbers and ids removed, so they group together)
  v_fp := md5(v_source || '|' || coalesce(v_area, '') || '|' ||
    regexp_replace(v_message, '[0-9a-f]{8}-[0-9a-f-]{27,}|\d+', '#', 'g'));
  select role into v_role from public.profiles where id = auth.uid();

  update public.error_reports
  set count = count + 1, last_seen = now(), detail = coalesce(left(p_detail, 4000), detail),
      url = coalesce(left(p_url, 300), url), auto_fixed = auto_fixed or coalesce(p_auto_fixed, false)
  where fingerprint = v_fp and status = 'open';

  if not found then
    -- Don't let a flood of different errors fill the table
    if (select count(*) from public.error_reports where first_seen > now() - interval '1 hour') >= 200 then return; end if;
    insert into public.error_reports (source, area, message, detail, url, user_id, user_role, user_agent, fingerprint, auto_fixed)
    values (v_source, v_area, v_message, left(p_detail, 4000), left(p_url, 300), auth.uid(), v_role, left(p_user_agent, 300), v_fp, coalesce(p_auto_fixed, false))
    on conflict do nothing;
    v_new := found;
  end if;

  if v_new and not coalesce(p_auto_fixed, false)
     and (select count(*) from public.staff_notifications where type = 'error' and created_at > now() - interval '1 hour') < 20 then
    insert into public.staff_notifications (user_id, type, title, body, url)
    select id, 'error',
      case v_source when 'health' then 'System check found a problem' when 'server' then 'Server error' else 'Error in the app' end,
      left(coalesce(v_area || ': ', '') || v_message, 300), '/admin2026/system'
    from public.profiles where role = 'superadmin';
  end if;
end $$;
revoke execute on function public.report_error(text, text, text, text, text, text, boolean) from public;
grant execute on function public.report_error(text, text, text, text, text, text, boolean) to anon, authenticated, service_role;

-- ── Health checks (written by the server every 20 minutes) ──
create table if not exists public.health_checks (
  id uuid primary key default gen_random_uuid(),
  run_at timestamptz not null default now(),
  ok boolean not null,
  results jsonb not null default '[]',
  trigger text not null default 'schedule'
);
create index if not exists health_checks_run_at_idx on public.health_checks (run_at desc);
alter table public.health_checks enable row level security;
drop policy if exists "health admin read" on public.health_checks;
create policy "health admin read" on public.health_checks for select to authenticated using (public.is_superadmin());
revoke all on public.health_checks from anon, authenticated;
grant select on public.health_checks to authenticated;
grant all on public.health_checks to service_role;

do $$ begin
  alter publication supabase_realtime add table public.health_checks;
exception when duplicate_object then null; end $$;

-- ────────────── 42_tenant_own_details.sql ──────────────

-- 42 · landlords add a tenant with just an EMAIL or PHONE NUMBER + the room; the tenant brings their own details
--
--  • Added by email: the code only works for the account with that email.
--  • Added by phone: the code works for the account with that phone number, or for an account that has no
--    phone number yet (e.g. signed up with email); that account then gets the phone the landlord typed.
--    An account with a DIFFERENT phone number is refused.
--  • A record with neither (older data) works for any tenant account that enters the code in its 20 minutes.
--  • When the tenant connects, their OWN name, email and phone (from their account) are saved on the
--    tenant record, replacing whatever the landlord typed.
-- Safe to run more than once.

create or replace function public.redeem_connect_code(p_code text) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  t record;
  me uuid := auth.uid();
  v_email text;
  v_phone9 text;
  v_phone text;
  v_name text;
  digits9 text;
begin
  if me is null then
    raise exception 'Please sign in first.';
  end if;
  if not exists (select 1 from public.profiles where id = me and role = 'tenant') then
    raise exception 'Only tenant accounts can use a connection code.';
  end if;
  if exists (select 1 from public.tenants where user_id = me and property_id is not null) then
    raise exception 'Your account is already connected to a rental.';
  end if;

  select * into t
  from public.tenants
  where connect_code = upper(trim(p_code))
    and connect_code_expires_at > now()
    and user_id is null
  for update;

  if t.id is null then
    raise exception 'This code is invalid or has expired. Ask your landlord for a new one.';
  end if;

  select lower(coalesce(u.email, '')), nullif(trim(coalesce(p.phone, u.phone, '')), ''), nullif(trim(p.full_name), '')
    into v_email, v_phone, v_name
  from auth.users u left join public.profiles p on p.id = u.id
  where u.id = me;
  v_phone9 := right(regexp_replace(coalesce(v_phone, ''), '\D', '', 'g'), 9);
  digits9 := right(regexp_replace(coalesce(t.phone, ''), '\D', '', 'g'), 9);

  -- The landlord gave an email or phone: only that person's account may connect
  if (t.email is not null or length(digits9) = 9) and not (
    (t.email is not null and lower(t.email) = v_email)
    or (length(digits9) = 9 and (digits9 = v_phone9 or (t.email is null and length(v_phone9) < 9)))
  ) then
    raise exception 'This code is for a different account. Sign in with the email or phone number your landlord registered for you, or ask them to check your details.';
  end if;

  -- Detach any former-tenant record so user_id stays unique
  update public.tenants set user_id = null where user_id = me;

  -- The tenant's own details replace what the landlord typed
  update public.tenants
  set user_id = me,
      full_name = coalesce(v_name, full_name),
      email = case when v_email = '' or v_email like '%@phone-signin.example.com' then email else v_email end,
      phone = coalesce(v_phone, phone),
      connect_code = null,
      connect_code_expires_at = null
  where id = t.id;

  return t.id;
end $$;

revoke execute on function public.redeem_connect_code(text) from public, anon;
grant execute on function public.redeem_connect_code(text) to authenticated;

-- ────────────── 43_heard_from.sql ──────────────

-- 43 · "Where did you hear about Renta UG?"
-- Asked once in the welcome tour (landlords and tenants). One answer per account.
-- The main admin sees the totals on the Statistics page. Safe to run again.

create table if not exists public.signup_sources (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  role       text,
  source     text not null check (char_length(source) between 1 and 40),
  detail     text check (detail is null or char_length(detail) <= 120),
  created_at timestamptz not null default now()
);

alter table public.signup_sources enable row level security;

-- The role always comes from the account itself, never from the browser
create or replace function public.signup_source_role() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.role := (select role from public.profiles where id = new.user_id);
  new.detail := nullif(trim(new.detail), '');
  return new;
end $$;

drop trigger if exists signup_source_role on public.signup_sources;
create trigger signup_source_role before insert or update on public.signup_sources
  for each row execute function public.signup_source_role();

drop policy if exists "signup_sources own insert" on public.signup_sources;
create policy "signup_sources own insert" on public.signup_sources
  for insert to authenticated with check (user_id = auth.uid());

drop policy if exists "signup_sources read" on public.signup_sources;
create policy "signup_sources read" on public.signup_sources
  for select to authenticated using (user_id = auth.uid() or public.is_superadmin());

drop policy if exists "signup_sources admin delete" on public.signup_sources;
create policy "signup_sources admin delete" on public.signup_sources
  for delete to authenticated using (public.is_superadmin());

grant select, insert on public.signup_sources to authenticated;
grant delete on public.signup_sources to authenticated;

-- ────────────── 44_security_hardening.sql ──────────────

-- 44 · security hardening (safe to run again)
--
-- 1. setup_codes: a one-time code is now needed for a FIRST sign-in (a landlord registered by the
--    main admin, or a tenant given app access by their landlord). Before, an email or phone number
--    alone was enough, and those are not secret. Only a hash of the code is stored. Server only.
-- 2. login_failures: wrong-password counter per account for sign-in through the server (phone
--    sign-in), so passwords can't be guessed endlessly. Server only.
-- 3. tenants.user_id can only be set by the connection-code flow or the server, never by a landlord
--    writing the row directly (that would attach someone else's account to their tenant record).

create table if not exists public.setup_codes (
  user_id uuid primary key references auth.users (id) on delete cascade,
  code_hash text not null,
  expires_at timestamptz not null,
  attempts int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.setup_codes enable row level security;
revoke all on public.setup_codes from public, anon, authenticated;
grant all on public.setup_codes to service_role;

create table if not exists public.login_failures (
  key text primary key,          -- 'phone:772123456'
  fails int not null default 0,
  locked_until timestamptz,
  updated_at timestamptz not null default now()
);
alter table public.login_failures enable row level security;
revoke all on public.login_failures from public, anon, authenticated;
grant all on public.login_failures to service_role;

-- Direct writes from the app run as the "authenticated" role; the connection-code function
-- (security definer) and the server (service_role) run as other roles and are allowed.
create or replace function public.guard_tenant_user_id() returns trigger
language plpgsql set search_path = '' as $$
begin
  if current_user in ('authenticated', 'anon') then
    if tg_op = 'INSERT' and new.user_id is not null then
      raise exception 'A tenant account can only be linked with a connection code.';
    end if;
    if tg_op = 'UPDATE' and new.user_id is distinct from old.user_id and new.user_id is not null then
      raise exception 'A tenant account can only be linked with a connection code.';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists tenants_guard_user_id on public.tenants;
create trigger tenants_guard_user_id
  before insert or update of user_id on public.tenants
  for each row execute function public.guard_tenant_user_id();

-- ────────────── 45_landlord_subscriptions.sql ──────────────

-- 45 · landlord subscriptions (safe to run again; no data is deleted)
--
-- Landlords pay Renta UG a MONTHLY or YEARLY subscription to manage their properties.
--  • Prices, the free-trial length and Renta UG's MTN / Airtel receiving numbers are set by the main admin
--    (billing_settings, one row).
--  • Every landlord has: subscription_until (last day covered), subscription_plan (null = free trial) and a
--    billing_code: their payment reason, like a tenant's pay code.
--  • New landlords (and all existing ones, once) get the free trial.
--  • A landlord pays with mobile money from their phone, then submits the payment. It waits as 'pending'
--    until the main admin confirms it; the subscription is then extended (on top of any time left).
--  • When the subscription has ended a landlord can still SEE everything and renew, but every change
--    (houses, tenants, payments, notices, requests to leave…) is refused by the database itself.
--  • Reminders in the landlord's inbox 7, 3 and 1 days before the end, on the day, and the day after.

-- ── Settings ──
create table if not exists public.billing_settings (
  id int primary key default 1 check (id = 1),
  monthly_price bigint not null default 30000 check (monthly_price > 0),
  yearly_price bigint not null default 300000 check (yearly_price > 0),
  trial_days int not null default 30 check (trial_days between 0 and 365),
  mtn_phone text,
  mtn_name text,
  airtel_phone text,
  airtel_name text,
  updated_at timestamptz not null default now()
);
insert into public.billing_settings (id) values (1) on conflict (id) do nothing;
alter table public.billing_settings enable row level security;
drop policy if exists "billing settings read" on public.billing_settings;
create policy "billing settings read" on public.billing_settings for select to authenticated using (true);
revoke all on public.billing_settings from public, anon, authenticated;
grant select on public.billing_settings to authenticated;
grant all on public.billing_settings to service_role;

-- ── The landlord's subscription (on their profile; users can't write these columns) ──
alter table public.profiles add column if not exists subscription_until date;
alter table public.profiles add column if not exists subscription_plan text;
alter table public.profiles add column if not exists billing_code text;
create unique index if not exists profiles_billing_code_key on public.profiles (billing_code) where billing_code is not null;
do $$ begin
  alter table public.profiles add constraint profiles_subscription_plan_check check (subscription_plan in ('monthly', 'yearly'));
exception when duplicate_object then null; end $$;

create or replace function public.new_billing_code() returns text
language plpgsql volatile security definer set search_path = '' as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  c text;
begin
  loop
    c := 'RUG';
    for i in 1..5 loop
      c := c || substr(alphabet, 1 + get_byte(extensions.gen_random_bytes(1), 0) % 32, 1);
    end loop;
    exit when not exists (select 1 from public.profiles where billing_code = c);
  end loop;
  return c;
end $$;
revoke execute on function public.new_billing_code() from public, anon, authenticated;

-- A profile becomes a landlord → payment code + free trial (once)
create or replace function public.landlord_billing_defaults() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.role = 'landlord' then
    if new.billing_code is null then new.billing_code := public.new_billing_code(); end if;
    if new.subscription_until is null then
      new.subscription_until := public.kampala_today() + (select trial_days from public.billing_settings where id = 1);
    end if;
  end if;
  return new;
end $$;
drop trigger if exists profiles_landlord_billing on public.profiles;
create trigger profiles_landlord_billing before insert or update of role on public.profiles
  for each row execute function public.landlord_billing_defaults();

-- Existing landlords: code + free trial from today (one at a time so codes stay unique)
-- Never again once the free trial is removed (47 adds trial_removed_at): it would open unpaid accounts
do $$
declare r record;
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'billing_settings' and column_name = 'trial_removed_at'
  ) then
    return;
  end if;
  for r in select id from public.profiles where role = 'landlord' and (billing_code is null or subscription_until is null) loop
    update public.profiles
    set billing_code = coalesce(billing_code, public.new_billing_code()),
        subscription_until = coalesce(subscription_until, public.kampala_today() + (select trial_days from public.billing_settings where id = 1))
    where id = r.id;
  end loop;
end $$;

-- ── Subscription payments (written only through the functions below) ──
create table if not exists public.subscription_payments (
  id uuid primary key default gen_random_uuid(),
  landlord_id uuid not null references auth.users (id) on delete cascade,
  plan text not null check (plan in ('monthly', 'yearly')),
  months int not null check (months in (1, 12)),
  amount bigint not null check (amount > 0),
  network text not null check (network in ('mtn', 'airtel')),
  sender_phone text not null,
  sender_name text not null,
  reference text not null,
  paid_on date not null,
  status text not null default 'pending' check (status in ('pending', 'confirmed', 'rejected', 'cancelled')),
  period_start date,
  period_end date,
  reviewed_by uuid references auth.users (id) on delete set null,
  reviewed_at timestamptz,
  reject_reason text,
  created_at timestamptz not null default now()
);
create index if not exists subscription_payments_landlord_idx on public.subscription_payments (landlord_id, created_at desc);
create unique index if not exists subscription_payments_one_pending on public.subscription_payments (landlord_id) where status = 'pending';
alter table public.subscription_payments enable row level security;
drop policy if exists "subscription payments own" on public.subscription_payments;
drop policy if exists "subscription payments admin" on public.subscription_payments;
create policy "subscription payments own" on public.subscription_payments for select to authenticated using (landlord_id = auth.uid());
create policy "subscription payments admin" on public.subscription_payments for select to authenticated using (public.is_superadmin());
revoke all on public.subscription_payments from public, anon, authenticated;
grant select on public.subscription_payments to authenticated;
grant all on public.subscription_payments to service_role;

do $$ begin
  alter publication supabase_realtime add table public.subscription_payments;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.billing_settings;
exception when duplicate_object then null; end $$;

-- ── Is this landlord's subscription running today? (non-landlords: always true) ──
create or replace function public.landlord_subscribed(p_user uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select p.role <> 'landlord' or coalesce(p.subscription_until >= public.kampala_today(), false) from public.profiles p where p.id = p_user),
    true);
$$;
revoke execute on function public.landlord_subscribed(uuid) from public, anon;
grant execute on function public.landlord_subscribed(uuid) to authenticated, service_role;

-- ── Ended subscription → the landlord's changes are refused (reading is unaffected) ──
create or replace function public.require_active_subscription() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is not null and not public.landlord_subscribed(auth.uid()) then
    raise exception 'Your Renta UG subscription has ended. Renew it on the Subscription page to keep managing your properties.';
  end if;
  return coalesce(new, old);
end $$;

do $$
declare t text;
begin
  foreach t in array array['properties', 'rentals', 'tenants', 'payments', 'cash_payments', 'landlord_pay_accounts', 'move_out_requests'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_require_subscription', t);
    execute format('create trigger %I before insert or update or delete on public.%I for each row execute function public.require_active_subscription()',
      t || '_require_subscription', t);
  end loop;
end $$;
-- Notices: sending / deleting needs a subscription; marking as read does not
drop trigger if exists notifications_require_subscription on public.notifications;
create trigger notifications_require_subscription before insert or delete on public.notifications
  for each row execute function public.require_active_subscription();

-- ── Landlord: submit a payment they sent ──
create or replace function public.submit_subscription_payment(
  p_plan text, p_network text, p_sender_phone text, p_sender_name text, p_paid_on date default null
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  s public.billing_settings;
  p record;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_phone text := regexp_replace(coalesce(p_sender_phone, ''), '[^0-9+]', '', 'g');
  v_amount bigint;
  v_id uuid;
begin
  select * into p from public.profiles where id = me;
  if p.role is distinct from 'landlord' then raise exception 'Only landlords have a subscription.'; end if;
  if not p.active then raise exception 'This account is suspended. Please contact Renta UG.'; end if;
  if p_plan not in ('monthly', 'yearly') then raise exception 'Choose monthly or yearly.'; end if;
  if p_network not in ('mtn', 'airtel') then raise exception 'Choose MTN or Airtel.'; end if;

  select * into s from public.billing_settings where id = 1;
  if (p_network = 'mtn' and s.mtn_phone is null) or (p_network = 'airtel' and s.airtel_phone is null) then
    raise exception 'Renta UG has not added a number for this network yet.';
  end if;
  if length(right(regexp_replace(v_phone, '\D', '', 'g'), 9)) < 9 then raise exception 'Enter the number you paid from.'; end if;
  if length(trim(coalesce(p_sender_name, ''))) < 3 then raise exception 'Enter the names registered on that number.'; end if;
  if v_paid_on > public.kampala_today() then raise exception 'The payment date cannot be in the future.'; end if;
  if v_paid_on < public.kampala_today() - 30 then raise exception 'That payment date is more than 30 days ago. Contact Renta UG.'; end if;
  if exists (select 1 from public.subscription_payments where landlord_id = me and status = 'pending') then
    raise exception 'You already have a payment waiting to be confirmed.';
  end if;

  v_amount := case p_plan when 'yearly' then s.yearly_price else s.monthly_price end;

  insert into public.subscription_payments (landlord_id, plan, months, amount, network, sender_phone, sender_name, reference, paid_on)
  values (me, p_plan, case p_plan when 'yearly' then 12 else 1 end, v_amount, p_network, v_phone,
          upper(left(trim(p_sender_name), 80)), coalesce(p.billing_code, '—'), v_paid_on)
  returning id into v_id;

  insert into public.staff_notifications (user_id, type, title, body, url)
  select id, 'subscription', 'Subscription payment to confirm',
    format('%s says they sent %s on %s for a %s subscription (reason %s, from %s). Check the money, then confirm it.',
      coalesce(nullif(p.full_name, ''), p.email), public.ugx(v_amount),
      case p_network when 'mtn' then 'MTN' else 'Airtel' end, p_plan, coalesce(p.billing_code, '—'), v_phone),
    '/admin2026/subscriptions'
  from public.profiles where role = 'superadmin';

  return v_id;
end $$;

-- ── Landlord: withdraw a payment that is still waiting ──
create or replace function public.cancel_subscription_payment(p_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  update public.subscription_payments set status = 'cancelled', reviewed_at = now()
  where id = p_id and landlord_id = auth.uid() and status = 'pending';
  if not found then raise exception 'There is no waiting payment to cancel.'; end if;
end $$;

-- ── Main admin: confirm → extend the subscription on top of any time left ──
create or replace function public.admin_confirm_subscription_payment(p_id uuid) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  r public.subscription_payments;
  p record;
  v_start date;
  v_end date;
begin
  perform public.admin_require();
  select * into r from public.subscription_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if r.status <> 'pending' then raise exception 'This payment has already been %.', r.status; end if;
  select * into p from public.profiles where id = r.landlord_id for update;

  v_start := case when p.subscription_until >= public.kampala_today() then p.subscription_until + 1 else public.kampala_today() end;
  v_end := (v_start + make_interval(months => r.months) - interval '1 day')::date;

  update public.profiles set subscription_until = v_end, subscription_plan = r.plan where id = r.landlord_id;
  update public.subscription_payments
  set status = 'confirmed', period_start = v_start, period_end = v_end, reviewed_by = auth.uid(), reviewed_at = now()
  where id = r.id;

  insert into public.staff_notifications (user_id, type, title, body, url)
  values (r.landlord_id, 'subscription', 'Subscription renewed',
    format('Thank you! Your %s payment of %s was received. Your Renta UG subscription now runs until %s.',
      r.plan, public.ugx(r.amount), to_char(v_end, 'FMDD Mon YYYY')),
    '/landlord/subscription');
  perform public.admin_log('subscription.confirm', 'landlord', r.landlord_id,
    format('Confirmed %s %s subscription from %s, now runs to %s', public.ugx(r.amount), r.plan,
      coalesce(nullif(p.full_name, ''), p.email), to_char(v_end, 'FMDD Mon YYYY')));
  return json_build_object('until', v_end, 'start', v_start);
end $$;

-- ── Main admin: reject (the money did not arrive) ──
create or replace function public.admin_reject_subscription_payment(p_id uuid, p_reason text default null) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  r public.subscription_payments;
  v_reason text := nullif(trim(p_reason), '');
begin
  perform public.admin_require();
  select * into r from public.subscription_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if r.status <> 'pending' then raise exception 'This payment has already been %.', r.status; end if;
  update public.subscription_payments
  set status = 'rejected', reject_reason = v_reason, reviewed_by = auth.uid(), reviewed_at = now()
  where id = r.id;
  insert into public.staff_notifications (user_id, type, title, body, url)
  values (r.landlord_id, 'subscription', 'Subscription payment not confirmed',
    format('Your %s payment of %s from %s could not be confirmed%s. Please check it, or contact Renta UG.',
      r.plan, public.ugx(r.amount), to_char(r.paid_on, 'FMDD Mon YYYY'), coalesce(': ' || v_reason, '')),
    '/landlord/subscription');
  perform public.admin_log('subscription.reject', 'landlord', r.landlord_id,
    format('Rejected %s %s subscription payment%s', public.ugx(r.amount), r.plan, coalesce(' (' || v_reason || ')', '')));
end $$;

-- ── Main admin: add free days (goodwill, a payment made another way, a longer trial…) ──
create or replace function public.admin_grant_subscription(p_landlord uuid, p_days int, p_note text default null) returns date
language plpgsql volatile security definer set search_path = '' as $$
declare
  p record;
  v_end date;
begin
  perform public.admin_require();
  if p_days is null or p_days < 1 or p_days > 730 then raise exception 'Choose between 1 and 730 days.'; end if;
  select * into p from public.profiles where id = p_landlord and role = 'landlord' for update;
  if not found then raise exception 'Landlord not found.'; end if;
  v_end := greatest(coalesce(p.subscription_until, public.kampala_today() - 1), public.kampala_today() - 1) + p_days;
  update public.profiles set subscription_until = v_end where id = p_landlord;
  insert into public.staff_notifications (user_id, type, title, body, url)
  values (p_landlord, 'subscription', 'Subscription extended',
    format('Renta UG added %s day%s to your subscription%s. It now runs until %s.',
      p_days, case when p_days = 1 then '' else 's' end, coalesce(': ' || nullif(trim(p_note), ''), ''), to_char(v_end, 'FMDD Mon YYYY')),
    '/landlord/subscription');
  perform public.admin_log('subscription.grant', 'landlord', p_landlord,
    format('Added %s days to %s''s subscription (now to %s)%s', p_days, coalesce(nullif(p.full_name, ''), p.email),
      to_char(v_end, 'FMDD Mon YYYY'), coalesce(': ' || nullif(trim(p_note), ''), '')));
  return v_end;
end $$;

-- ── Main admin: prices, trial, receiving numbers ──
create or replace function public.admin_save_billing_settings(
  p_monthly bigint, p_yearly bigint, p_trial_days int,
  p_mtn_phone text, p_mtn_name text, p_airtel_phone text, p_airtel_name text
) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.admin_require();
  if p_monthly is null or p_monthly < 500 then raise exception 'Enter a monthly price of at least UGX 500.'; end if;
  if p_yearly is null or p_yearly < 500 then raise exception 'Enter a yearly price of at least UGX 500.'; end if;
  if p_trial_days is null or p_trial_days < 0 or p_trial_days > 365 then raise exception 'The free trial must be 0 to 365 days.'; end if;
  if nullif(trim(p_mtn_phone), '') is not null and length(trim(coalesce(p_mtn_name, ''))) < 3 then
    raise exception 'Enter the name MTN shows for that number.';
  end if;
  if nullif(trim(p_airtel_phone), '') is not null and length(trim(coalesce(p_airtel_name, ''))) < 3 then
    raise exception 'Enter the name Airtel shows for that number.';
  end if;
  update public.billing_settings
  set monthly_price = p_monthly, yearly_price = p_yearly, trial_days = p_trial_days,
      mtn_phone = nullif(trim(p_mtn_phone), ''), mtn_name = nullif(upper(trim(p_mtn_name)), ''),
      airtel_phone = nullif(trim(p_airtel_phone), ''), airtel_name = nullif(upper(trim(p_airtel_name)), ''),
      updated_at = now()
  where id = 1;
  perform public.admin_log('billing.settings', 'billing', null,
    format('Subscription prices: %s / month, %s / year, %s-day free trial', public.ugx(p_monthly), public.ugx(p_yearly), p_trial_days));
end $$;

-- ── Daily reminders in the landlord's inbox ──
create or replace function public.send_subscription_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  today date := public.kampala_today();
  n integer;
begin
  insert into public.staff_notifications (user_id, type, title, body, url)
  select p.id, 'subscription',
    case when d.left_days < 0 then 'Subscription ended' else 'Subscription ending soon' end,
    case
      when d.left_days < 0 then format('Your Renta UG %s ended on %s. You can still see everything, but changes are paused until you renew.',
        case when p.subscription_plan is null then 'free trial' else 'subscription' end, to_char(p.subscription_until, 'FMDD Mon YYYY'))
      when d.left_days = 0 then format('Your Renta UG %s ends today. Renew now to keep managing your properties without a break.',
        case when p.subscription_plan is null then 'free trial' else 'subscription' end)
      else format('Your Renta UG %s ends in %s day%s, on %s. Renew any time: the new period is added on top.',
        case when p.subscription_plan is null then 'free trial' else 'subscription' end,
        d.left_days, case when d.left_days = 1 then '' else 's' end, to_char(p.subscription_until, 'FMDD Mon YYYY'))
    end,
    '/landlord/subscription'
  from public.profiles p
  cross join lateral (select p.subscription_until - today as left_days) d
  where p.role = 'landlord' and p.active and p.subscription_until is not null
    and d.left_days in (7, 3, 1, 0, -1)
    and not exists (
      select 1 from public.staff_notifications x
      where x.user_id = p.id and x.type = 'subscription' and x.title in ('Subscription ending soon', 'Subscription ended')
        and x.created_at > now() - interval '20 hours'
    );
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.send_subscription_reminders() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'renta-subscription-reminders';
    perform cron.schedule('renta-subscription-reminders', '0 6 * * *', 'select public.send_subscription_reminders()');
  end if;
exception when others then null;
end $$;

-- ── Who may call what ──
revoke execute on function public.submit_subscription_payment(text, text, text, text, date) from public, anon;
revoke execute on function public.cancel_subscription_payment(uuid) from public, anon;
revoke execute on function public.admin_confirm_subscription_payment(uuid) from public, anon;
revoke execute on function public.admin_reject_subscription_payment(uuid, text) from public, anon;
revoke execute on function public.admin_grant_subscription(uuid, int, text) from public, anon;
revoke execute on function public.admin_save_billing_settings(bigint, bigint, int, text, text, text, text) from public, anon;
grant execute on function public.submit_subscription_payment(text, text, text, text, date) to authenticated;
grant execute on function public.cancel_subscription_payment(uuid) to authenticated;
grant execute on function public.admin_confirm_subscription_payment(uuid) to authenticated;
grant execute on function public.admin_reject_subscription_payment(uuid, text) to authenticated;
grant execute on function public.admin_grant_subscription(uuid, int, text) to authenticated;
grant execute on function public.admin_save_billing_settings(bigint, bigint, int, text, text, text, text) to authenticated;

-- ────────────── 46_subscription_tiers.sql ──────────────

-- 46 · subscription scales + one permanent free landlord (safe to run again; no data is deleted)
--
--  Two scales, priced by how many houses / rooms a landlord has (all their properties, rooms included):
--    Small scale  UGX 55,000 / month   UGX 650,000 / year    up to small_max_units houses + rooms (default 10)
--    Big scale    UGX 105,000 / month  UGX 1,200,000 / year  any number
--  A landlord with more units than the small limit must choose Big scale, and a Small-scale subscriber
--  can't add houses / rooms beyond the limit (they upgrade to Big scale). The free trial has no limit.
--  Prices and the limit are set by the main admin (Subscriptions → Prices and payment numbers).
--
--  Permanent free landlord: ngumisiriza@gmail.com never pays and is never paused (subscription_exempt).
--  Nobody can switch this on from the app: only this file sets it.

-- ── Prices per scale ──
alter table public.billing_settings add column if not exists small_monthly bigint not null default 55000;
alter table public.billing_settings add column if not exists small_yearly bigint not null default 650000;
alter table public.billing_settings add column if not exists big_monthly bigint not null default 105000;
alter table public.billing_settings add column if not exists big_yearly bigint not null default 1200000;
alter table public.billing_settings add column if not exists small_max_units int not null default 10;

-- ── Landlord: their scale, and the permanent free flag (users can't write these columns) ──
alter table public.profiles add column if not exists subscription_tier text;
alter table public.profiles add column if not exists subscription_exempt boolean not null default false;
do $$ begin
  alter table public.profiles add constraint profiles_subscription_tier_check check (subscription_tier in ('small', 'big'));
exception when duplicate_object then null; end $$;

alter table public.subscription_payments add column if not exists tier text not null default 'small';
do $$ begin
  alter table public.subscription_payments add constraint subscription_payments_tier_check check (tier in ('small', 'big'));
exception when duplicate_object then null; end $$;

-- The one permanent free landlord account
update public.profiles set subscription_exempt = true where lower(email) = 'ngumisiriza@gmail.com';

-- ── Houses + rooms a landlord has ──
create or replace function public.landlord_unit_count(p_user uuid default auth.uid()) returns int
language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.properties where landlord_id = p_user;
$$;
revoke execute on function public.landlord_unit_count(uuid) from public, anon;
grant execute on function public.landlord_unit_count(uuid) to authenticated;

-- ── Subscribed? Permanent free accounts always are ──
create or replace function public.landlord_subscribed(p_user uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select p.role <> 'landlord' or p.subscription_exempt or coalesce(p.subscription_until >= public.kampala_today(), false)
     from public.profiles p where p.id = p_user),
    true);
$$;

-- ── Guard: ended subscription → no changes; Small scale → no more than the unit limit ──
create or replace function public.require_active_subscription() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  p record;
  v_max int;
begin
  if auth.uid() is null then return coalesce(new, old); end if;
  if not public.landlord_subscribed(auth.uid()) then
    raise exception 'Your Renta UG subscription has ended. Renew it on the Subscription page to keep managing your properties.';
  end if;
  if tg_table_name = 'properties' and tg_op = 'INSERT' then
    select role, subscription_exempt, subscription_plan, subscription_tier into p from public.profiles where id = auth.uid();
    if p.role = 'landlord' and not p.subscription_exempt and p.subscription_plan is not null and p.subscription_tier = 'small' then
      select small_max_units into v_max from public.billing_settings where id = 1;
      if public.landlord_unit_count(auth.uid()) >= v_max then
        raise exception 'Small scale covers up to % houses and rooms. Upgrade to Big scale on the Subscription page to add more.', v_max;
      end if;
    end if;
  end if;
  return coalesce(new, old);
end $$;

-- ── Landlord: submit a payment (now with the scale) ──
drop function if exists public.submit_subscription_payment(text, text, text, text, date);
create or replace function public.submit_subscription_payment(
  p_tier text, p_plan text, p_network text, p_sender_phone text, p_sender_name text, p_paid_on date default null
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  s public.billing_settings;
  p record;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_phone text := regexp_replace(coalesce(p_sender_phone, ''), '[^0-9+]', '', 'g');
  v_units int;
  v_amount bigint;
  v_id uuid;
begin
  select * into p from public.profiles where id = me;
  if p.role is distinct from 'landlord' then raise exception 'Only landlords have a subscription.'; end if;
  if p.subscription_exempt then raise exception 'Your account is free for life: there is nothing to pay.'; end if;
  if not p.active then raise exception 'This account is suspended. Please contact Renta UG.'; end if;
  if p_tier not in ('small', 'big') then raise exception 'Choose Small scale or Big scale.'; end if;
  if p_plan not in ('monthly', 'yearly') then raise exception 'Choose monthly or yearly.'; end if;
  if p_network not in ('mtn', 'airtel') then raise exception 'Choose MTN or Airtel.'; end if;

  select * into s from public.billing_settings where id = 1;
  v_units := public.landlord_unit_count(me);
  if p_tier = 'small' and v_units > s.small_max_units then
    raise exception 'You have % houses and rooms. Small scale covers up to %, so please choose Big scale.', v_units, s.small_max_units;
  end if;
  if (p_network = 'mtn' and s.mtn_phone is null) or (p_network = 'airtel' and s.airtel_phone is null) then
    raise exception 'Renta UG has not added a number for this network yet.';
  end if;
  if length(right(regexp_replace(v_phone, '\D', '', 'g'), 9)) < 9 then raise exception 'Enter the number you paid from.'; end if;
  if length(trim(coalesce(p_sender_name, ''))) < 5 or trim(p_sender_name) !~ '\S+\s+\S+' then
    raise exception 'Enter the full names registered on the line you paid from (at least two names).';
  end if;
  if v_paid_on > public.kampala_today() then raise exception 'The payment date cannot be in the future.'; end if;
  if v_paid_on < public.kampala_today() - 30 then raise exception 'That payment date is more than 30 days ago. Contact Renta UG.'; end if;
  if exists (select 1 from public.subscription_payments where landlord_id = me and status = 'pending') then
    raise exception 'You already have a payment waiting to be confirmed.';
  end if;

  v_amount := case
    when p_tier = 'big' and p_plan = 'yearly' then s.big_yearly
    when p_tier = 'big' then s.big_monthly
    when p_plan = 'yearly' then s.small_yearly
    else s.small_monthly end;

  insert into public.subscription_payments (landlord_id, tier, plan, months, amount, network, sender_phone, sender_name, reference, paid_on)
  values (me, p_tier, p_plan, case p_plan when 'yearly' then 12 else 1 end, v_amount, p_network, v_phone,
          upper(left(regexp_replace(trim(p_sender_name), '\s+', ' ', 'g'), 80)), coalesce(p.billing_code, '—'), v_paid_on)
  returning id into v_id;

  insert into public.staff_notifications (user_id, type, title, body, url)
  select id, 'subscription', 'Subscription payment to confirm',
    format('%s says they sent %s on %s for %s scale, %s (reason %s, from %s, registered to %s). Check the money, then confirm it.',
      coalesce(nullif(p.full_name, ''), p.email), public.ugx(v_amount),
      case p_network when 'mtn' then 'MTN' else 'Airtel' end, initcap(p_tier), p_plan, coalesce(p.billing_code, '—'), v_phone,
      upper(trim(p_sender_name))),
    '/admin2026/subscriptions'
  from public.profiles where role = 'superadmin';

  return v_id;
end $$;

-- ── Main admin: confirm → extend on top of any time left, and set the scale ──
create or replace function public.admin_confirm_subscription_payment(p_id uuid) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  r public.subscription_payments;
  p record;
  v_start date;
  v_end date;
begin
  perform public.admin_require();
  select * into r from public.subscription_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if r.status <> 'pending' then raise exception 'This payment has already been %.', r.status; end if;
  select * into p from public.profiles where id = r.landlord_id for update;

  v_start := case when p.subscription_until >= public.kampala_today() then p.subscription_until + 1 else public.kampala_today() end;
  v_end := (v_start + make_interval(months => r.months) - interval '1 day')::date;

  update public.profiles set subscription_until = v_end, subscription_plan = r.plan, subscription_tier = r.tier where id = r.landlord_id;
  update public.subscription_payments
  set status = 'confirmed', period_start = v_start, period_end = v_end, reviewed_by = auth.uid(), reviewed_at = now()
  where id = r.id;

  insert into public.staff_notifications (user_id, type, title, body, url)
  values (r.landlord_id, 'subscription', 'Subscription renewed',
    format('Thank you! Your %s scale %s payment of %s was received. Your Renta UG subscription now runs until %s.',
      initcap(r.tier), r.plan, public.ugx(r.amount), to_char(v_end, 'FMDD Mon YYYY')),
    '/landlord/subscription');
  perform public.admin_log('subscription.confirm', 'landlord', r.landlord_id,
    format('Confirmed %s %s scale %s subscription from %s, now runs to %s', public.ugx(r.amount), r.tier, r.plan,
      coalesce(nullif(p.full_name, ''), p.email), to_char(v_end, 'FMDD Mon YYYY')));
  return json_build_object('until', v_end, 'start', v_start);
end $$;

-- ── Main admin: prices per scale, the small-scale limit, trial, receiving numbers ──
drop function if exists public.admin_save_billing_settings(bigint, bigint, int, text, text, text, text);
create or replace function public.admin_save_billing_settings(
  p_small_monthly bigint, p_small_yearly bigint, p_big_monthly bigint, p_big_yearly bigint,
  p_small_max_units int, p_trial_days int,
  p_mtn_phone text, p_mtn_name text, p_airtel_phone text, p_airtel_name text
) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.admin_require();
  if least(p_small_monthly, p_small_yearly, p_big_monthly, p_big_yearly) is null
     or least(p_small_monthly, p_small_yearly, p_big_monthly, p_big_yearly) < 500 then
    raise exception 'Every price must be at least UGX 500.';
  end if;
  if p_small_max_units is null or p_small_max_units < 1 or p_small_max_units > 10000 then raise exception 'Enter how many houses and rooms Small scale covers.'; end if;
  if p_trial_days is null or p_trial_days < 0 or p_trial_days > 365 then raise exception 'The free trial must be 0 to 365 days.'; end if;
  if nullif(trim(p_mtn_phone), '') is not null and length(trim(coalesce(p_mtn_name, ''))) < 3 then
    raise exception 'Enter the name MTN shows for that number.';
  end if;
  if nullif(trim(p_airtel_phone), '') is not null and length(trim(coalesce(p_airtel_name, ''))) < 3 then
    raise exception 'Enter the name Airtel shows for that number.';
  end if;
  update public.billing_settings
  set small_monthly = p_small_monthly, small_yearly = p_small_yearly, big_monthly = p_big_monthly, big_yearly = p_big_yearly,
      small_max_units = p_small_max_units, trial_days = p_trial_days,
      monthly_price = p_small_monthly, yearly_price = p_small_yearly, -- older app versions read these
      mtn_phone = nullif(trim(p_mtn_phone), ''), mtn_name = nullif(upper(trim(p_mtn_name)), ''),
      airtel_phone = nullif(trim(p_airtel_phone), ''), airtel_name = nullif(upper(trim(p_airtel_name)), ''),
      updated_at = now()
  where id = 1;
  perform public.admin_log('billing.settings', 'billing', null,
    format('Subscription prices: small %s / month, %s / year (up to %s units); big %s / month, %s / year; %s-day trial',
      public.ugx(p_small_monthly), public.ugx(p_small_yearly), p_small_max_units, public.ugx(p_big_monthly), public.ugx(p_big_yearly), p_trial_days));
end $$;

-- ── Reminders: never for the permanent free account ──
create or replace function public.send_subscription_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  today date := public.kampala_today();
  n integer;
begin
  insert into public.staff_notifications (user_id, type, title, body, url)
  select p.id, 'subscription',
    case when d.left_days < 0 then 'Subscription ended' else 'Subscription ending soon' end,
    case
      when d.left_days < 0 then format('Your Renta UG %s ended on %s. You can still see everything, but changes are paused until you renew.',
        case when p.subscription_plan is null then 'free trial' else 'subscription' end, to_char(p.subscription_until, 'FMDD Mon YYYY'))
      when d.left_days = 0 then format('Your Renta UG %s ends today. Renew now to keep managing your properties without a break.',
        case when p.subscription_plan is null then 'free trial' else 'subscription' end)
      else format('Your Renta UG %s ends in %s day%s, on %s. Renew any time: the new period is added on top.',
        case when p.subscription_plan is null then 'free trial' else 'subscription' end,
        d.left_days, case when d.left_days = 1 then '' else 's' end, to_char(p.subscription_until, 'FMDD Mon YYYY'))
    end,
    '/landlord/subscription'
  from public.profiles p
  cross join lateral (select p.subscription_until - today as left_days) d
  where p.role = 'landlord' and p.active and not p.subscription_exempt and p.subscription_until is not null
    and d.left_days in (7, 3, 1, 0, -1)
    and not exists (
      select 1 from public.staff_notifications x
      where x.user_id = p.id and x.type = 'subscription' and x.title in ('Subscription ending soon', 'Subscription ended')
        and x.created_at > now() - interval '20 hours'
    );
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.send_subscription_reminders() from public, anon, authenticated;

revoke execute on function public.submit_subscription_payment(text, text, text, text, text, date) from public, anon;
revoke execute on function public.admin_save_billing_settings(bigint, bigint, bigint, bigint, int, int, text, text, text, text) from public, anon;
grant execute on function public.submit_subscription_payment(text, text, text, text, text, date) to authenticated;
grant execute on function public.admin_save_billing_settings(bigint, bigint, bigint, bigint, int, int, text, text, text, text) to authenticated;

-- ────────────── 47_no_free_trial.sql ──────────────

-- 47 · no free trial (safe to run again; no data is deleted)
--
--  A landlord can't use Renta UG until they pay a subscription and the main admin confirms it.
--  • New landlords get their payment reference, but no free days.
--  • Free trials that are running now end (ONCE, the first time this file runs). Days the main admin
--    added by hand later ("Add days") are never touched again.
--  • Until confirmed, every change by the landlord is refused by the database (the app also shows only
--    the Subscription, Inbox and Settings pages).
--  • The permanent free account (subscription_exempt) is not affected.

alter table public.billing_settings add column if not exists trial_removed_at timestamptz;
update public.billing_settings set trial_days = 0 where id = 1;

-- ── New landlords: payment reference only ──
create or replace function public.landlord_billing_defaults() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.role = 'landlord' and new.billing_code is null then
    new.billing_code := public.new_billing_code();
  end if;
  return new;
end $$;

-- ── End the running free trials, once ──
do $$
begin
  if (select trial_removed_at from public.billing_settings where id = 1) is null then
    update public.profiles
    set subscription_until = null
    where role = 'landlord' and subscription_plan is null and not subscription_exempt and subscription_until is not null;
    update public.billing_settings set trial_removed_at = now() where id = 1;
  end if;
end $$;

-- ── Guard: no active subscription → no changes; Small scale → no more than the unit limit ──
create or replace function public.require_active_subscription() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  p record;
  v_max int;
begin
  if auth.uid() is null then return coalesce(new, old); end if;
  if not public.landlord_subscribed(auth.uid()) then
    raise exception 'Your Renta UG subscription is not active. Pay on the Subscription page: your account opens as soon as Renta UG confirms the payment.';
  end if;
  if tg_table_name = 'properties' and tg_op = 'INSERT' then
    select role, subscription_exempt, subscription_plan, subscription_tier into p from public.profiles where id = auth.uid();
    if p.role = 'landlord' and not p.subscription_exempt and p.subscription_plan is not null and p.subscription_tier = 'small' then
      select small_max_units into v_max from public.billing_settings where id = 1;
      if public.landlord_unit_count(auth.uid()) >= v_max then
        raise exception 'Small scale covers up to % houses and rooms. Upgrade to Big scale on the Subscription page to add more.', v_max;
      end if;
    end if;
  end if;
  return coalesce(new, old);
end $$;

-- ── Reminders: no trial wording; an ended subscription locks the account ──
create or replace function public.send_subscription_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  today date := public.kampala_today();
  n integer;
begin
  insert into public.staff_notifications (user_id, type, title, body, url)
  select p.id, 'subscription',
    case when d.left_days < 0 then 'Subscription ended' else 'Subscription ending soon' end,
    case
      when d.left_days < 0 then format('Your Renta UG subscription ended on %s. Your account is locked until you renew and Renta UG confirms the payment.',
        to_char(p.subscription_until, 'FMDD Mon YYYY'))
      when d.left_days = 0 then 'Your Renta UG subscription ends today. Renew now to keep managing your properties without a break.'
      else format('Your Renta UG subscription ends in %s day%s, on %s. Renew any time: the new period is added on top.',
        d.left_days, case when d.left_days = 1 then '' else 's' end, to_char(p.subscription_until, 'FMDD Mon YYYY'))
    end,
    '/landlord/subscription'
  from public.profiles p
  cross join lateral (select p.subscription_until - today as left_days) d
  where p.role = 'landlord' and p.active and not p.subscription_exempt and p.subscription_until is not null
    and d.left_days in (7, 3, 1, 0, -1)
    and not exists (
      select 1 from public.staff_notifications x
      where x.user_id = p.id and x.type = 'subscription' and x.title in ('Subscription ending soon', 'Subscription ended')
        and x.created_at > now() - interval '20 hours'
    );
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.send_subscription_reminders() from public, anon, authenticated;

-- ────────────── 48_no_reason_codes.sql ──────────────

-- 48 · no payment reason codes (safe to run again; no data is deleted)
--
--  Payments are matched by the FULL NAMES registered on the line the money was sent from, not by a
--  reason / reference code typed on the phone.
--  • Landlord subscriptions: the landlord only enters the names registered on the line they paid from.
--    The phone number is optional (older app versions still send it).
--  • Tenants: the landlord is told the names; no more "pay word".
--  • New tenants and landlords no longer get a code. Old codes stay in the database, unused.

-- ── Stop creating codes ──
drop trigger if exists tenants_pay_code on public.tenants;
drop trigger if exists profiles_landlord_billing on public.profiles;

-- ── Subscription payments: phone and reference are optional now ──
alter table public.subscription_payments alter column sender_phone drop not null;
alter table public.subscription_payments alter column reference drop not null;

create or replace function public.submit_subscription_payment(
  p_tier text, p_plan text, p_network text, p_sender_phone text, p_sender_name text, p_paid_on date default null
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  s public.billing_settings;
  p record;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_phone text := nullif(regexp_replace(coalesce(p_sender_phone, ''), '[^0-9+]', '', 'g'), '');
  v_name text := upper(left(regexp_replace(trim(coalesce(p_sender_name, '')), '\s+', ' ', 'g'), 80));
  v_units int;
  v_amount bigint;
  v_id uuid;
begin
  select * into p from public.profiles where id = me;
  if p.role is distinct from 'landlord' then raise exception 'Only landlords have a subscription.'; end if;
  if p.subscription_exempt then raise exception 'Your account is free for life: there is nothing to pay.'; end if;
  if not p.active then raise exception 'This account is suspended. Please contact Renta UG.'; end if;
  if p_tier not in ('small', 'big') then raise exception 'Choose Small scale or Big scale.'; end if;
  if p_plan not in ('monthly', 'yearly') then raise exception 'Choose monthly or yearly.'; end if;
  if p_network not in ('mtn', 'airtel') then raise exception 'Choose MTN or Airtel.'; end if;

  select * into s from public.billing_settings where id = 1;
  v_units := public.landlord_unit_count(me);
  if p_tier = 'small' and v_units > s.small_max_units then
    raise exception 'You have % houses and rooms. Small scale covers up to %, so please choose Big scale.', v_units, s.small_max_units;
  end if;
  if (p_network = 'mtn' and s.mtn_phone is null) or (p_network = 'airtel' and s.airtel_phone is null) then
    raise exception 'Renta UG has not added a number for this network yet.';
  end if;
  if length(v_name) < 5 or v_name !~ '\S+\s+\S+' then
    raise exception 'Enter the full names registered on the line you paid from (at least two names).';
  end if;
  if v_paid_on > public.kampala_today() then raise exception 'The payment date cannot be in the future.'; end if;
  if v_paid_on < public.kampala_today() - 30 then raise exception 'That payment date is more than 30 days ago. Contact Renta UG.'; end if;
  if exists (select 1 from public.subscription_payments where landlord_id = me and status = 'pending') then
    raise exception 'You already have a payment waiting to be confirmed.';
  end if;

  v_amount := case
    when p_tier = 'big' and p_plan = 'yearly' then s.big_yearly
    when p_tier = 'big' then s.big_monthly
    when p_plan = 'yearly' then s.small_yearly
    else s.small_monthly end;

  insert into public.subscription_payments (landlord_id, tier, plan, months, amount, network, sender_phone, sender_name, reference, paid_on)
  values (me, p_tier, p_plan, case p_plan when 'yearly' then 12 else 1 end, v_amount, p_network, v_phone, v_name, null, v_paid_on)
  returning id into v_id;

  insert into public.staff_notifications (user_id, type, title, body, url)
  select id, 'subscription', 'Subscription payment to confirm',
    format('%s says they sent %s to your %s line for %s scale, %s, from a line registered to %s. Check the money, then confirm it.',
      coalesce(nullif(p.full_name, ''), p.email), public.ugx(v_amount),
      case p_network when 'mtn' then 'MTN' else 'Airtel' end, initcap(p_tier), p_plan, v_name),
    '/admin2026/subscriptions'
  from public.profiles where role = 'superadmin';

  return v_id;
end $$;
revoke execute on function public.submit_subscription_payment(text, text, text, text, text, date) from public, anon;
grant execute on function public.submit_subscription_payment(text, text, text, text, text, date) to authenticated;

-- ── Tenants: the landlord's message names the sender, no pay word ──
create or replace function public.submit_payment(
  p_tenant_id uuid,
  p_amount bigint,
  p_paid_on date default null,
  p_note text default null,
  p_method text default 'cash',
  p_network text default null
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
  v_tenant record;
  v_house text;
  v_rent bigint;
  v_outstanding bigint;
  v_pending bigint;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_method text := coalesce(nullif(p_method, ''), 'cash');
  v_network text := nullif(lower(p_network), '');
  v_net_label text;
  v_note text := nullif(trim(p_note), '');
  v_id uuid;
begin
  if v_method not in ('cash', 'mobile_money') then raise exception 'Choose cash or mobile money.'; end if;
  if v_method = 'mobile_money' and v_network is not null and v_network not in ('mtn', 'airtel') then
    raise exception 'Choose MTN or Airtel.';
  end if;
  v_net_label := case v_network when 'mtn' then 'MTN' when 'airtel' then 'Airtel' end;

  select role into v_role from public.profiles where id = me;
  if v_role = 'tenant' then
    select * into v_tenant from public.tenants where id = coalesce(p_tenant_id, public.my_tenant_id()) and user_id = me;
    if not found or v_tenant.property_id is null then raise exception 'You are not connected to a house.'; end if;
    if (select count(*) from public.cash_payments where tenant_id = v_tenant.id and status = 'pending') >= 3 then
      raise exception 'You already have payments waiting for your landlord. Wait for them to be checked first.';
    end if;
    if v_method = 'mobile_money' and not exists (
      select 1 from public.landlord_pay_accounts where landlord_id = v_tenant.landlord_id and network = v_network
    ) then
      raise exception 'Your landlord has not added a number for this network.';
    end if;
    if v_method = 'mobile_money' and coalesce(length(v_note), 0) < 5 then
      raise exception 'Enter the full names registered on the line you paid from.';
    end if;
  elsif public.is_landlord() then
    select * into v_tenant from public.tenants where id = p_tenant_id and landlord_id = me;
    if not found then raise exception 'Tenant not found.'; end if;
    if v_tenant.property_id is null then raise exception 'This tenant no longer rents from you.'; end if;
    v_role := 'landlord';
  else
    raise exception 'Only tenants and landlords can record payments.';
  end if;

  if p_amount is null or p_amount <= 0 then raise exception 'Enter an amount greater than zero.'; end if;
  if v_paid_on > public.kampala_today() then raise exception 'The payment date cannot be in the future.'; end if;
  if v_paid_on < public.kampala_today() - 366 then raise exception 'The payment date is more than a year ago.'; end if;

  select name, rent into v_house, v_rent from public.properties where id = v_tenant.property_id;
  v_outstanding := public.tenant_outstanding(v_tenant.id);
  select coalesce(sum(amount), 0) into v_pending from public.cash_payments where tenant_id = v_tenant.id and status = 'pending';

  if p_amount + v_pending > v_outstanding then
    if coalesce(v_rent, 0) <= 0 then
      raise exception 'This house has no monthly rent set, so money beyond what is owed cannot be recorded.';
    end if;
    if p_amount + v_pending - v_outstanding > v_rent * 24 then
      raise exception '%', format('That pays more than 2 years ahead (rent is %s a month).', public.ugx(v_rent));
    end if;
  end if;

  insert into public.cash_payments (tenant_id, landlord_id, amount, paid_on, note, submitted_by, submitted_role, method, network)
  values (v_tenant.id, v_tenant.landlord_id, p_amount, v_paid_on, v_note, me, v_role, v_method, v_network)
  returning id into v_id;

  if v_role = 'tenant' then
    if v_method = 'mobile_money' then
      insert into public.staff_notifications (user_id, type, title, body, url)
      values (v_tenant.landlord_id, 'cash', 'Mobile money to confirm',
        format('%s says they sent you %s on %s%s. %s. Check your phone, then confirm it.',
          v_tenant.full_name, public.ugx(p_amount), coalesce(v_net_label, 'mobile money'),
          coalesce(' (' || v_house || ')', ''), coalesce(v_note, 'No sender names given')),
        '/landlord/payments');
      insert into public.notifications (landlord_id, tenant_id, type, title, body)
      values (v_tenant.landlord_id, v_tenant.id, 'payment', 'Payment being reviewed',
        format('We received your %s payment of %s. Your landlord is checking it and your rent will be updated soon.',
          coalesce(v_net_label, 'mobile money'), public.ugx(p_amount)));
    else
      insert into public.staff_notifications (user_id, type, title, body, url)
      values (v_tenant.landlord_id, 'cash', 'Cash payment to confirm',
        format('%s says they paid you %s in cash on %s%s. Please confirm the amount you received.',
          v_tenant.full_name, public.ugx(p_amount), to_char(v_paid_on, 'FMDD Mon YYYY'), coalesce(' for ' || v_house, '')),
        '/landlord/payments');
    end if;
  else
    perform public.confirm_cash_payment(v_id, null); -- the landlord received it: it counts now
  end if;

  return v_id;
end $$;
revoke execute on function public.submit_payment(uuid, bigint, date, text, text, text) from public, anon;
grant execute on function public.submit_payment(uuid, bigint, date, text, text, text) to authenticated;

-- ────────────── 49_protected_account.sql ──────────────

-- 49 · the permanent landlord account can never be deleted (safe to run again; no data is deleted)
--
--  ngumisiriza@gmail.com (subscription_exempt, set in 46) is permanent:
--  • its login account and profile cannot be deleted, suspended, demoted or lose the free flag:
--    the database refuses it, whoever asks (app, server, SQL Editor through the API);
--  • "Delete all users" (admin_archive_and_clear) keeps it, with ALL its data: rentals, houses, rooms,
--    tenant records, rent, payments, receipts, notices, inbox, requests to leave, its subscription
--    history, and the app accounts of the tenants renting from it.
--  To ever remove it, someone must first run `alter table ... disable trigger` by hand in Supabase.

-- Make sure the flag is set (again) on the one permanent account
update public.profiles set subscription_exempt = true where lower(email) = 'ngumisiriza@gmail.com' and not subscription_exempt;

-- Self-repair, every time this file runs: if the login exists, it always has a profile that is an
-- ACTIVE LANDLORD, free for life (never pays, never locked) and never banned from signing in.
-- It is listed first on the main admin's Landlords page.
insert into public.profiles (id, email, full_name, role, active, must_change_password, subscription_exempt)
select u.id, lower(u.email), coalesce(nullif(u.raw_user_meta_data ->> 'full_name', ''), 'Ngumisiriza'), 'landlord', true, false, true
from auth.users u
where lower(u.email) = 'ngumisiriza@gmail.com'
on conflict (id) do update
  set role = 'landlord', active = true, subscription_exempt = true, email = excluded.email;
update auth.users set banned_until = null where lower(email) = 'ngumisiriza@gmail.com' and banned_until is not null;

create or replace function public.is_protected_account(p_user uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select subscription_exempt from public.profiles where id = p_user), false);
$$;
revoke execute on function public.is_protected_account(uuid) from public, anon;
grant execute on function public.is_protected_account(uuid) to authenticated, service_role;

-- ── Profile: no delete, no suspension, no role change, flag stays on ──
create or replace function public.guard_protected_profile() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    if old.subscription_exempt then
      raise exception 'This is the permanent Renta UG landlord account. It cannot be deleted.';
    end if;
    return old;
  end if;
  if old.subscription_exempt and (
    not new.subscription_exempt or new.role is distinct from 'landlord' or not new.active
  ) then
    raise exception 'This is the permanent Renta UG landlord account. It cannot be suspended or changed to another kind of account.';
  end if;
  return new;
end $$;

drop trigger if exists profiles_guard_protected on public.profiles;
create trigger profiles_guard_protected
  before update or delete on public.profiles
  for each row execute function public.guard_protected_profile();

-- ── Login account: cannot be deleted (this also blocks the admin API's deleteUser) ──
create or replace function public.guard_protected_auth_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.profiles where id = old.id and subscription_exempt) then
    raise exception 'This is the permanent Renta UG landlord account. It cannot be deleted.';
  end if;
  return old;
end $$;

drop trigger if exists auth_users_guard_protected on auth.users;
create trigger auth_users_guard_protected
  before delete on auth.users
  for each row execute function public.guard_protected_auth_user();

-- ── "Delete all users": everyone except the permanent account (and its tenants), with an archive ──
create or replace function public.admin_archive_and_clear(p_actor uuid, p_note text default null) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_keep_landlords uuid[];
  v_keep_users uuid[];
  v_users uuid[];
  v_gone uuid[]; -- landlords whose data is removed
  v_data jsonb;
  v_counts jsonb;
  v_id uuid;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'superadmin') then
    raise exception 'Only the main admin can do this.';
  end if;

  -- Kept: the permanent landlord(s) and the app accounts of the tenants renting from them
  select coalesce(array_agg(id), '{}') into v_keep_landlords from public.profiles where subscription_exempt;
  select coalesce(array_agg(distinct u), '{}') into v_keep_users from (
    select unnest(v_keep_landlords) as u
    union select user_id from public.tenants where landlord_id = any (v_keep_landlords) and user_id is not null
  ) k;

  select coalesce(array_agg(id), '{}') into v_users
  from public.profiles where role in ('landlord', 'tenant') and not (id = any (v_keep_users));
  select coalesce(array_agg(id), '{}') into v_gone
  from public.profiles where role = 'landlord' and not (id = any (v_keep_landlords));

  -- 1. Full copy of everything that is about to be removed
  v_data := jsonb_build_object(
    'landlords',         coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.profiles x where x.role = 'landlord' and x.id = any (v_users)), '[]'),
    'tenant_accounts',   coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.profiles x where x.role = 'tenant' and x.id = any (v_users)), '[]'),
    'rentals',           coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.rentals x where not (x.landlord_id = any (v_keep_landlords))), '[]'),
    'properties',        coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.properties x where not (x.landlord_id = any (v_keep_landlords))), '[]'),
    'tenants',           coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.tenants x where not (x.landlord_id = any (v_keep_landlords))), '[]'),
    'payments',          coalesce((select jsonb_agg(to_jsonb(x) order by x.period) from public.payments x where not (x.landlord_id = any (v_keep_landlords))), '[]'),
    'payment_receipts',  coalesce((select jsonb_agg(to_jsonb(x) order by x.received_at) from public.payment_receipts x where not (x.landlord_id = any (v_keep_landlords))), '[]'),
    'cash_payments',     coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.cash_payments x where not (x.landlord_id = any (v_keep_landlords))), '[]'),
    'momo_attempts',     coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.momo_attempts x where not (x.landlord_id = any (v_keep_landlords))), '[]'),
    'move_out_requests', coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.move_out_requests x where not (x.landlord_id = any (v_keep_landlords))), '[]'),
    'notifications',     coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.notifications x where not (x.landlord_id = any (v_keep_landlords))), '[]'),
    'inbox',             coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at) from public.staff_notifications x where x.user_id = any (v_users)), '[]')
  );
  select jsonb_object_agg(k, jsonb_array_length(v)) into v_counts from jsonb_each(v_data) as e(k, v);
  v_counts := v_counts || jsonb_build_object(
    'collected', coalesce((select sum(amount_paid) from public.payments where not (landlord_id = any (v_keep_landlords))), 0),
    'kept_accounts', coalesce(array_length(v_keep_users, 1), 0));

  insert into public.platform_archives (created_by, note, counts, data)
  values (p_actor, nullif(trim(p_note), ''), v_counts, v_data)
  returning id into v_id;

  -- 2. Clear everyone else (children first). The permanent account's data is never touched.
  delete from public.notifications where not (landlord_id = any (v_keep_landlords));
  delete from public.payment_receipts where not (landlord_id = any (v_keep_landlords));
  delete from public.cash_payments where not (landlord_id = any (v_keep_landlords));
  delete from public.momo_attempts where not (landlord_id = any (v_keep_landlords));
  delete from public.move_out_requests where not (landlord_id = any (v_keep_landlords));
  delete from public.payments where not (landlord_id = any (v_keep_landlords));
  delete from public.tenants where not (landlord_id = any (v_keep_landlords));
  delete from public.properties where not (landlord_id = any (v_keep_landlords));
  delete from public.rentals where not (landlord_id = any (v_keep_landlords));
  delete from public.staff_notifications where user_id = any (v_users);
  delete from public.push_subscriptions where user_id = any (v_users);
  delete from public.profiles where id = any (v_users);

  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (p_actor, 'platform.clear', 'archive', v_id,
    format('Archived and cleared the platform: %s landlords, %s tenant accounts, %s properties, %s tenant records, %s payments (kept the permanent account and %s linked account%s)',
      v_counts ->> 'landlords', v_counts ->> 'tenant_accounts', v_counts ->> 'properties', v_counts ->> 'tenants', v_counts ->> 'payment_receipts',
      v_counts ->> 'kept_accounts', case when (v_counts ->> 'kept_accounts') = '1' then '' else 's' end));

  return jsonb_build_object('archive_id', v_id, 'counts', v_counts, 'user_ids', to_jsonb(v_users));
end $$;

revoke execute on function public.admin_archive_and_clear(uuid, text) from public, anon, authenticated;
grant execute on function public.admin_archive_and_clear(uuid, text) to service_role;

-- ────────────── 50_permanent_account.sql ──────────────

-- 50 · the permanent landlord account: fixed password, never a first sign-in, data never deleted
--
--  ngumisiriza@gmail.com (see 46 + 49) is permanent:
--  • Its password is fixed. Changing it in the app, by "forgot password" or by an admin reset has no
--    effect: the database keeps it. The password itself is NOT in this file (the code is public). It is
--    set from the private .env with `npm run permanent-account` (scripts/permanent-account.mjs), which
--    calls set_permanent_account() below: the only way to write it, and only with the server key.
--  • It never sees the first-sign-in pages: it is always a ready, active landlord.
--  • Its data (rentals, houses, rooms, tenants, rent, payments, receipts, cash) can only be deleted by
--    the account itself. Admins, the server, "delete all users" and direct database deletes are refused.
--  Safe to run again. No data is deleted.

-- Always a ready landlord: active, free for life, no first-sign-in step, no one-time setup code
update public.profiles
set role = 'landlord', active = true, must_change_password = false, subscription_exempt = true
where lower(email) = 'ngumisiriza@gmail.com'
  and (role <> 'landlord' or not active or must_change_password or not subscription_exempt);
delete from public.setup_codes where user_id in (select id from public.profiles where subscription_exempt);

-- ── Create / repair the login with its fixed password (server key only) ──
create or replace function public.set_permanent_account(p_password text) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_email text := 'ngumisiriza@gmail.com';
  v_id uuid;
begin
  if length(coalesce(p_password, '')) < 6 then raise exception 'The password must be at least 6 characters.'; end if;
  select id into v_id from auth.users where lower(email) = v_email;

  perform set_config('renta.permanent_repair', 'on', true); -- lets the guard below accept this one write
  if v_id is null then
    v_id := gen_random_uuid();
    insert into auth.users (
      instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, recovery_token, email_change, email_change_token_new,
      email_change_token_current, phone_change, phone_change_token, reauthentication_token
    ) values (
      '00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated', v_email,
      extensions.crypt(p_password, extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', '{"full_name":"Ngumisiriza"}', now(), now(),
      '', '', '', '', '', '', '', ''
    );
  else
    update auth.users
    set encrypted_password = extensions.crypt(p_password, extensions.gen_salt('bf')),
        email_confirmed_at = coalesce(email_confirmed_at, now()),
        banned_until = null,
        updated_at = now()
    where id = v_id;
  end if;
  perform set_config('renta.permanent_repair', 'off', true);

  insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), v_id, v_id::text,
    jsonb_build_object('sub', v_id::text, 'email', v_email, 'email_verified', true), 'email', now(), now(), now())
  on conflict (provider_id, provider) do nothing;

  insert into public.profiles (id, email, full_name, role, active, must_change_password, subscription_exempt)
  values (v_id, v_email, 'Ngumisiriza', 'landlord', true, false, true)
  on conflict (id) do update
    set email = excluded.email, role = 'landlord', active = true, must_change_password = false, subscription_exempt = true;
  delete from public.setup_codes where user_id = v_id;
  return v_id;
end $$;
revoke execute on function public.set_permanent_account(text) from public, anon, authenticated;
grant execute on function public.set_permanent_account(text) to service_role;

-- ── Login: the password and email never change, and it is never banned ──
create or replace function public.guard_permanent_login() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(current_setting('renta.permanent_repair', true), 'off') = 'on' then return new; end if;
  if exists (select 1 from public.profiles where id = old.id and subscription_exempt) then
    new.encrypted_password := old.encrypted_password;
    new.email := old.email;
    new.banned_until := null;
  end if;
  return new;
end $$;

drop trigger if exists auth_users_permanent_login on auth.users;
create trigger auth_users_permanent_login
  before update on auth.users
  for each row execute function public.guard_permanent_login();

-- ── Profile: never a first sign-in, never suspended or demoted (49 refuses those; this also fixes
--    must_change_password and re-applies the flags if the profile is ever created again) ──
create or replace function public.guard_protected_profile() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    if old.subscription_exempt then
      raise exception 'This is the permanent Renta UG landlord account. It cannot be deleted.';
    end if;
    return old;
  end if;
  if old.subscription_exempt and (not new.subscription_exempt or new.role is distinct from 'landlord' or not new.active) then
    raise exception 'This is the permanent Renta UG landlord account. It cannot be suspended or changed to another kind of account.';
  end if;
  if new.subscription_exempt then new.must_change_password := false; end if;
  return new;
end $$;

create or replace function public.permanent_profile_on_insert() returns trigger
language plpgsql set search_path = '' as $$
begin
  if lower(coalesce(new.email, '')) = 'ngumisiriza@gmail.com' then
    new.role := 'landlord';
    new.active := true;
    new.must_change_password := false;
    new.subscription_exempt := true;
  end if;
  return new;
end $$;

drop trigger if exists profiles_permanent_insert on public.profiles;
create trigger profiles_permanent_insert
  before insert on public.profiles
  for each row execute function public.permanent_profile_on_insert();

-- ── Data: only the account itself can delete its own records ──
-- Admin functions, the server (service role) and "delete all users" are refused.
create or replace function public.guard_permanent_data() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.profiles where id = old.landlord_id and subscription_exempt)
     and auth.uid() is distinct from old.landlord_id then
    raise exception 'This belongs to the permanent Renta UG landlord account and cannot be deleted.';
  end if;
  return old;
end $$;

do $$
declare t text;
begin
  foreach t in array array['rentals', 'properties', 'tenants', 'payments', 'payment_receipts', 'cash_payments'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_guard_permanent', t);
    execute format('create trigger %I before delete on public.%I for each row execute function public.guard_permanent_data()', t || '_guard_permanent', t);
  end loop;
end $$;

-- ────────────── 51_capacity_and_cash_subscriptions.sql ──────────────

-- 51 · business size at first sign-in + subscriptions paid in cash (safe to run again; no data is deleted)
--
--  Business size
--   • Right after a new landlord creates their password, they say how many houses and rooms they will
--     register (profiles.planned_units). Renta UG recommends the package that fits it, and Small scale
--     can't be chosen when the number is above its limit.
--   • The main admin sees the number on the landlord's page.
--
--  Cash
--   • The main admin can record a subscription the landlord paid in cash: choose the landlord, the package
--     (Small / Big) and monthly / yearly. It is saved as a confirmed payment (network 'cash') and the
--     subscription is extended at once, on top of any time left, exactly like a confirmed mobile money payment.

-- ── Business size ──
alter table public.profiles add column if not exists planned_units int;
do $$ begin
  alter table public.profiles add constraint profiles_planned_units_check check (planned_units is null or planned_units between 1 and 100000);
exception when duplicate_object then null; end $$;

create or replace function public.set_planned_units(p_units int) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.profiles where id = auth.uid() and role = 'landlord') then
    raise exception 'Only landlords can set this.';
  end if;
  if p_units is null or p_units < 1 or p_units > 100000 then
    raise exception 'Enter how many houses and rooms you will register (at least 1).';
  end if;
  update public.profiles set planned_units = p_units where id = auth.uid();
end $$;
revoke execute on function public.set_planned_units(int) from public, anon;
grant execute on function public.set_planned_units(int) to authenticated;

-- ── Cash: a payment can also be 'cash' (recorded by the main admin) ──
alter table public.subscription_payments drop constraint if exists subscription_payments_network_check;
alter table public.subscription_payments add constraint subscription_payments_network_check check (network in ('mtn', 'airtel', 'cash'));
alter table public.subscription_payments add column if not exists note text;

create or replace function public.admin_record_subscription_cash(
  p_landlord uuid, p_tier text, p_plan text, p_paid_on date default null, p_note text default null
) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  s public.billing_settings;
  p record;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_note text := nullif(left(trim(coalesce(p_note, '')), 200), '');
  v_units int;
  v_amount bigint;
  v_months int;
  v_start date;
  v_end date;
  v_id uuid;
begin
  perform public.admin_require();
  select * into p from public.profiles where id = p_landlord and role = 'landlord' for update;
  if not found then raise exception 'Landlord not found.'; end if;
  if p.subscription_exempt then raise exception 'This is the permanent free account: there is nothing to pay.'; end if;
  if p_tier not in ('small', 'big') then raise exception 'Choose Small scale or Big scale.'; end if;
  if p_plan not in ('monthly', 'yearly') then raise exception 'Choose monthly or yearly.'; end if;
  if v_paid_on > public.kampala_today() then raise exception 'The payment date cannot be in the future.'; end if;
  if v_paid_on < public.kampala_today() - 366 then raise exception 'The payment date is more than a year ago.'; end if;

  select * into s from public.billing_settings where id = 1;
  v_units := public.landlord_unit_count(p_landlord);
  if p_tier = 'small' and v_units > s.small_max_units then
    raise exception 'This landlord has % houses and rooms. Small scale covers up to %, so choose Big scale.', v_units, s.small_max_units;
  end if;

  v_amount := case
    when p_tier = 'big' and p_plan = 'yearly' then s.big_yearly
    when p_tier = 'big' then s.big_monthly
    when p_plan = 'yearly' then s.small_yearly
    else s.small_monthly end;
  v_months := case p_plan when 'yearly' then 12 else 1 end;

  -- On top of any time left, otherwise from today
  v_start := case when p.subscription_until >= public.kampala_today() then p.subscription_until + 1 else public.kampala_today() end;
  v_end := (v_start + make_interval(months => v_months) - interval '1 day')::date;

  insert into public.subscription_payments (
    landlord_id, tier, plan, months, amount, network, sender_phone, sender_name, reference, paid_on,
    status, period_start, period_end, reviewed_by, reviewed_at, note
  ) values (
    p_landlord, p_tier, p_plan, v_months, v_amount, 'cash', null, 'CASH', null, v_paid_on,
    'confirmed', v_start, v_end, auth.uid(), now(), v_note
  ) returning id into v_id;

  update public.profiles set subscription_until = v_end, subscription_plan = p_plan, subscription_tier = p_tier where id = p_landlord;

  insert into public.staff_notifications (user_id, type, title, body, url)
  values (p_landlord, 'subscription', 'Subscription paid in cash',
    format('Thank you! Renta UG received your cash payment of %s for %s scale, %s. Your subscription now runs until %s.',
      public.ugx(v_amount), initcap(p_tier), p_plan, to_char(v_end, 'FMDD Mon YYYY')),
    '/landlord/subscription');
  perform public.admin_log('subscription.cash', 'landlord', p_landlord,
    format('Recorded %s cash for %s scale %s subscription from %s, now runs to %s%s', public.ugx(v_amount), p_tier, p_plan,
      coalesce(nullif(p.full_name, ''), p.email), to_char(v_end, 'FMDD Mon YYYY'), coalesce(' (' || v_note || ')', '')));

  return json_build_object('id', v_id, 'amount', v_amount, 'start', v_start, 'until', v_end);
end $$;
revoke execute on function public.admin_record_subscription_cash(uuid, text, text, date, text) from public, anon;
grant execute on function public.admin_record_subscription_cash(uuid, text, text, date, text) to authenticated;

-- ────────────── 52_part_payment_days.sql ──────────────

-- 52 · part payments buy DAYS (safe to run again; no data is deleted)
--
--  A tenant can pay any part of a month's rent. The money buys rental time in proportion:
--    days = amount paid on that month ÷ the month's rent × 30   (rounded down)
--  e.g. half the rent → 15 days. Paying the rest later ("Complete payment") tops the same month up:
--  once the month is paid in full it counts as one whole rent month. A rent month is ALWAYS 30 days
--  (not 28, 29 or 31). The days already given are part of it, never counted twice.
--  Replaces the old rule (a whole month as soon as 60% was paid). Months that already got their whole
--  month under the old rule keep it (month_credited = true), so nobody loses time.
--
--  payments.credited_days   days of rental time this rent month has given so far (part payments)
--  payments.month_credited  true once the month has given its whole month

-- New columns; the months that already counted (paid, or 60%+ under the old rule) are marked ONCE,
-- only when the columns are first added.
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'payments' and column_name = 'month_credited'
  ) then
    alter table public.payments add column credited_days int not null default 0;
    alter table public.payments add column month_credited boolean not null default false;
    update public.payments
    set month_credited = true
    where amount > 0 and (status = 'paid' or amount_paid * 10 >= amount * 6);
  end if;
end $$;
alter table public.payments add column if not exists credited_days int not null default 0;

-- Rental time grows as money comes in (runs BEFORE the row is saved, so it can record what it gave)
create or replace function public.extend_rental_time() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (coalesce(new.paid_at, now()) at time zone 'Africa/Kampala')::date;
  v_days int;
  v_add interval;
begin
  if new.amount is null or new.amount <= 0 or new.month_credited then
    return new;
  end if;
  if tg_op = 'UPDATE' and new.amount_paid <= coalesce(old.amount_paid, 0) and new.status is not distinct from old.status then
    return new;
  end if;

  if new.status = 'paid' or new.amount_paid >= new.amount then
    -- Paid in full: one rent month = 30 days (never 28 or 31), less the days already given for it
    v_add := make_interval(days => 30 - coalesce(new.credited_days, 0));
    new.month_credited := true;
  else
    v_days := floor(new.amount_paid::numeric * 30 / new.amount)::int;
    if v_days <= coalesce(new.credited_days, 0) then
      return new;
    end if;
    v_add := make_interval(days => v_days - coalesce(new.credited_days, 0));
    new.credited_days := v_days;
  end if;

  -- New tenant: from their start date (the confirmation sets it to the day paid). Otherwise straight on
  -- from the old end, so late (debt) days are not given back.
  update public.tenants
  set lease_start = coalesce(lease_start, v_day),
      lease_end = (coalesce(lease_end, lease_start, v_day) + v_add)::date
  where id = new.tenant_id and property_id is not null;
  return new;
end $$;

drop trigger if exists payments_extend_rental_time on public.payments;
create trigger payments_extend_rental_time
  before insert or update of status, amount_paid on public.payments
  for each row execute function public.extend_rental_time();

-- ────────────── 53_subscription_30_day_months.sql ──────────────

-- 53 · landlord subscriptions: a month is 30 days (safe to run again; no data is deleted)
--
--  Monthly subscription = exactly 30 days (never 28, 29 or 31), like rent months (database/52).
--  Yearly subscription  = 365 days.
--  Periods already confirmed keep their dates; this applies to payments confirmed from now on, whether
--  confirmed from mobile money (admin_confirm_subscription_payment) or recorded as cash
--  (admin_record_subscription_cash).

create or replace function public.subscription_days(p_months int) returns int
language sql immutable set search_path = '' as $$
  select case when p_months >= 12 then 365 * (p_months / 12) + 30 * (p_months % 12) else 30 * greatest(p_months, 1) end;
$$;
revoke execute on function public.subscription_days(int) from public, anon;
grant execute on function public.subscription_days(int) to authenticated, service_role;

-- ── Main admin: confirm a mobile money payment → on top of any time left ──
create or replace function public.admin_confirm_subscription_payment(p_id uuid) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  r public.subscription_payments;
  p record;
  v_start date;
  v_end date;
begin
  perform public.admin_require();
  select * into r from public.subscription_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if r.status <> 'pending' then raise exception 'This payment has already been %.', r.status; end if;
  select * into p from public.profiles where id = r.landlord_id for update;

  v_start := case when p.subscription_until >= public.kampala_today() then p.subscription_until + 1 else public.kampala_today() end;
  v_end := v_start + public.subscription_days(r.months) - 1;

  update public.profiles set subscription_until = v_end, subscription_plan = r.plan, subscription_tier = r.tier where id = r.landlord_id;
  update public.subscription_payments
  set status = 'confirmed', period_start = v_start, period_end = v_end, reviewed_by = auth.uid(), reviewed_at = now()
  where id = r.id;

  insert into public.staff_notifications (user_id, type, title, body, url)
  values (r.landlord_id, 'subscription', 'Subscription renewed',
    format('Thank you! Your %s scale %s payment of %s was received. Your Renta UG subscription now runs until %s (%s days).',
      initcap(r.tier), r.plan, public.ugx(r.amount), to_char(v_end, 'FMDD Mon YYYY'), public.subscription_days(r.months)),
    '/landlord/subscription');
  perform public.admin_log('subscription.confirm', 'landlord', r.landlord_id,
    format('Confirmed %s %s scale %s subscription from %s, now runs to %s', public.ugx(r.amount), r.tier, r.plan,
      coalesce(nullif(p.full_name, ''), p.email), to_char(v_end, 'FMDD Mon YYYY')));
  return json_build_object('until', v_end, 'start', v_start);
end $$;

-- ── Main admin: a subscription paid in cash → recorded as paid, extended at once ──
create or replace function public.admin_record_subscription_cash(
  p_landlord uuid, p_tier text, p_plan text, p_paid_on date default null, p_note text default null
) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  s public.billing_settings;
  p record;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_note text := nullif(left(trim(coalesce(p_note, '')), 200), '');
  v_units int;
  v_amount bigint;
  v_months int;
  v_start date;
  v_end date;
  v_id uuid;
begin
  perform public.admin_require();
  select * into p from public.profiles where id = p_landlord and role = 'landlord' for update;
  if not found then raise exception 'Landlord not found.'; end if;
  if p.subscription_exempt then raise exception 'This is the permanent free account: there is nothing to pay.'; end if;
  if p_tier not in ('small', 'big') then raise exception 'Choose Small scale or Big scale.'; end if;
  if p_plan not in ('monthly', 'yearly') then raise exception 'Choose monthly or yearly.'; end if;
  if v_paid_on > public.kampala_today() then raise exception 'The payment date cannot be in the future.'; end if;
  if v_paid_on < public.kampala_today() - 366 then raise exception 'The payment date is more than a year ago.'; end if;

  select * into s from public.billing_settings where id = 1;
  v_units := public.landlord_unit_count(p_landlord);
  if p_tier = 'small' and v_units > s.small_max_units then
    raise exception 'This landlord has % houses and rooms. Small scale covers up to %, so choose Big scale.', v_units, s.small_max_units;
  end if;

  v_amount := case
    when p_tier = 'big' and p_plan = 'yearly' then s.big_yearly
    when p_tier = 'big' then s.big_monthly
    when p_plan = 'yearly' then s.small_yearly
    else s.small_monthly end;
  v_months := case p_plan when 'yearly' then 12 else 1 end;

  v_start := case when p.subscription_until >= public.kampala_today() then p.subscription_until + 1 else public.kampala_today() end;
  v_end := v_start + public.subscription_days(v_months) - 1;

  insert into public.subscription_payments (
    landlord_id, tier, plan, months, amount, network, sender_phone, sender_name, reference, paid_on,
    status, period_start, period_end, reviewed_by, reviewed_at, note
  ) values (
    p_landlord, p_tier, p_plan, v_months, v_amount, 'cash', null, 'CASH', null, v_paid_on,
    'confirmed', v_start, v_end, auth.uid(), now(), v_note
  ) returning id into v_id;

  update public.profiles set subscription_until = v_end, subscription_plan = p_plan, subscription_tier = p_tier where id = p_landlord;

  insert into public.staff_notifications (user_id, type, title, body, url)
  values (p_landlord, 'subscription', 'Subscription paid in cash',
    format('Thank you! Renta UG received your cash payment of %s for %s scale, %s. Your subscription now runs until %s (%s days).',
      public.ugx(v_amount), initcap(p_tier), p_plan, to_char(v_end, 'FMDD Mon YYYY'), public.subscription_days(v_months)),
    '/landlord/subscription');
  perform public.admin_log('subscription.cash', 'landlord', p_landlord,
    format('Recorded %s cash for %s scale %s subscription from %s, now runs to %s%s', public.ugx(v_amount), p_tier, p_plan,
      coalesce(nullif(p.full_name, ''), p.email), to_char(v_end, 'FMDD Mon YYYY'), coalesce(' (' || v_note || ')', '')));

  return json_build_object('id', v_id, 'amount', v_amount, 'start', v_start, 'until', v_end);
end $$;
revoke execute on function public.admin_record_subscription_cash(uuid, text, text, date, text) from public, anon;
grant execute on function public.admin_record_subscription_cash(uuid, text, text, date, text) to authenticated;

-- ────────────── 54_browser_write_limits.sql ──────────────

-- 54 · what the browser may write (safe to run again; no data is deleted)
--
--  The app talks to the database straight from the browser. Row rules (08) already stop anyone touching
--  another person's rows; this file also limits WHICH columns and values a signed-in user can write, so
--  nobody can edit the database through the browser beyond what the app itself does:
--   • Rent months, payments and receipts: written only by the database functions (confirming a payment,
--     recording cash…). A landlord can no longer insert, change or delete them directly.
--   • Tenants: only the fields the app edits (name, email, phone, house, managed / ended). Rental time
--     (lease dates), the linked app account and the connection code are set by the database only.
--   • Notices from a landlord: always a plain "general" notice, 1–1,000 characters. Nobody can fake a
--     "payment confirmation" or a security alert.
--   • Sensible sizes for names, phone numbers, addresses and rents.
--  Database functions (security definer) and the server are not affected.

-- ── Rent months, payments, receipts: database functions only ──
revoke insert, update, delete on public.payments from anon, authenticated;
revoke insert, update, delete on public.payment_receipts from anon, authenticated;

-- ── Tenants: only the fields the app edits ──
revoke insert, update on public.tenants from anon, authenticated;
grant insert (full_name, email, phone, property_id, managed_by_landlord) on public.tenants to authenticated;
grant update (full_name, email, phone, property_id, last_property_id, ended_at, managed_by_landlord) on public.tenants to authenticated;

-- ── Notices written from the app ──
revoke insert on public.notifications from anon, authenticated;
grant insert (tenant_id, type, title, body) on public.notifications to authenticated;

create or replace function public.guard_app_notice() returns trigger
language plpgsql set search_path = '' as $$
begin
  -- Only writes made directly from the browser; database functions run as the owner and are not limited
  if current_user in ('authenticated', 'anon') then
    new.type := 'general';
    new.title := left(trim(coalesce(new.title, '')), 120);
    new.body := trim(coalesce(new.body, ''));
    if length(new.body) < 1 or length(new.body) > 1000 then
      raise exception 'Write a message of up to 1,000 characters.';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists notifications_guard_app on public.notifications;
create trigger notifications_guard_app
  before insert on public.notifications
  for each row execute function public.guard_app_notice();

-- ── Sensible sizes (checked for new and changed rows; old rows are left as they are) ──
do $$
declare c text[];
begin
  foreach c slice 1 in array array[
    array['properties', 'properties_rent_range', 'check (rent is null or (rent >= 0 and rent <= 100000000000))'],
    array['properties', 'properties_name_length', 'check (char_length(name) between 1 and 120)'],
    array['properties', 'properties_location_length', 'check (location is null or char_length(location) <= 200)'],
    array['rentals', 'rentals_name_length', 'check (char_length(name) between 1 and 120)'],
    array['rentals', 'rentals_location_length', 'check (location is null or char_length(location) <= 200)'],
    array['tenants', 'tenants_name_length', 'check (char_length(full_name) between 1 and 120)'],
    array['tenants', 'tenants_email_length', 'check (email is null or char_length(email) <= 254)'],
    array['tenants', 'tenants_phone_length', 'check (phone is null or char_length(phone) <= 30)'],
    array['profiles', 'profiles_name_length', 'check (full_name is null or char_length(full_name) <= 120)'],
    array['profiles', 'profiles_phone_length', 'check (phone is null or char_length(phone) <= 30)'],
    array['landlord_pay_accounts', 'pay_accounts_name_length', 'check (char_length(account_name) between 1 and 80)'],
    array['landlord_pay_accounts', 'pay_accounts_phone_length', 'check (char_length(phone) between 9 and 20)']
  ] loop
    begin
      execute format('alter table public.%I add constraint %I %s not valid', c[1], c[2], c[3]);
    exception when duplicate_object then null;
    end;
  end loop;
end $$;

-- ────────────── 55_edit_payment.sql ──────────────

-- 55 · edit a payment of a tenant without a smartphone (safe to run again; no data is deleted)
--
--  A landlord who runs a tenant's account (managed_by_landlord) can correct a payment they recorded:
--  the amount, the date it was received, the method and the note. Everything that follows from it is
--  recalculated here, in the database, so every page and receipt agrees:
--   • the rent month's amount_paid / status / paid_at
--   • the rental time that month gave (part payments give days, a full month gives 30 days: see 52)
--     → the tenant's lease_end moves by the difference
--   • if it was the tenant's FIRST payment and the date changes, their rental period moves with it
--  Browsers still cannot write payments directly (54); only this function can.

create or replace function public.edit_receipt(
  p_receipt_id uuid,
  p_amount bigint,
  p_received_at timestamptz,
  p_method text,
  p_note text default null
) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_landlord uuid := auth.uid();
  r public.payment_receipts%rowtype;
  p public.payments%rowtype;
  t public.tenants%rowtype;
  v_method text := nullif(trim(p_method), '');
  v_note text := nullif(trim(p_note), '');
  v_paid bigint;
  v_full boolean;
  v_mc boolean;
  v_old_days int;
  v_new_days int;
  v_old_day date;
  v_new_day date;
  v_first boolean;
begin
  if not public.is_landlord() then
    raise exception 'Only landlords can edit payments.';
  end if;

  select * into r from public.payment_receipts where id = p_receipt_id for update;
  if not found or r.landlord_id <> v_landlord then
    raise exception 'Payment not found.';
  end if;
  select * into t from public.tenants where id = r.tenant_id for update;
  if not found or t.managed_by_landlord is not true then
    raise exception 'Only payments of tenants without a smartphone can be edited.';
  end if;
  -- Once the tenant has set up their own account, their payments are no longer the landlord's to rewrite
  if t.user_id is not null and exists (select 1 from public.profiles where id = t.user_id and not must_change_password) then
    raise exception 'This tenant uses the app now, so their payments can no longer be edited.';
  end if;
  select * into p from public.payments where id = r.payment_id for update;
  if not found then
    raise exception 'Rent month not found.';
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter an amount greater than zero.';
  end if;
  if p_received_at is null or (p_received_at at time zone 'Africa/Kampala')::date > public.kampala_today() then
    raise exception 'The payment date cannot be in the future.';
  end if;
  if v_method is null then v_method := r.method; end if;
  if char_length(v_method) > 40 then
    raise exception 'The method is too long.';
  end if;
  if v_note is not null and char_length(v_note) > 300 then
    raise exception 'The note is too long (300 characters at most).';
  end if;

  -- What the month has been paid after the change must stay within its rent
  v_paid := p.amount_paid - r.amount + p_amount;
  if v_paid > p.amount then
    raise exception 'That is more than the rent for this month. The most you can enter is UGX %.',
      to_char(p.amount - (p.amount_paid - r.amount), 'FM999,999,999,999');
  end if;

  -- Rental time this month gave before, and what it should give now
  v_old_days := case when p.month_credited then 30 else coalesce(p.credited_days, 0) end;
  v_full := v_paid >= p.amount;
  if v_full then
    v_new_days := 30; v_mc := true;
  elsif p.month_credited and p.amount > 0 and p.amount_paid < p.amount and v_paid * 10 >= p.amount * 6 then
    -- Counted under the old 60% rule and never paid in full: it keeps its whole month.
    -- (A month that WAS paid in full follows today's rule when its payment is reduced.)
    v_new_days := 30; v_mc := true;
  elsif p.amount > 0 then
    v_new_days := floor(v_paid::numeric * 30 / p.amount)::int; v_mc := false;
  else
    v_new_days := v_old_days; v_mc := p.month_credited;
  end if;

  v_old_day := (r.received_at at time zone 'Africa/Kampala')::date;
  v_new_day := (p_received_at at time zone 'Africa/Kampala')::date;
  v_first := not exists (
    select 1 from public.payment_receipts
    where tenant_id = r.tenant_id and id <> r.id and received_at < r.received_at
  );

  -- A cash payment record that matches this receipt exactly is kept in step (amount and date)
  if (select count(*) from public.cash_payments
      where tenant_id = r.tenant_id and status = 'confirmed' and paid_on = v_old_day
        and coalesce(confirmed_amount, amount) = r.amount) = 1 then
    update public.cash_payments
    set amount = p_amount, confirmed_amount = p_amount, paid_on = v_new_day
    where tenant_id = r.tenant_id and status = 'confirmed' and paid_on = v_old_day
      and coalesce(confirmed_amount, amount) = r.amount;
  end if;

  update public.payment_receipts
  set amount = p_amount, received_at = p_received_at, method = v_method, note = v_note
  where id = r.id;

  -- Credited days are set in the same update, so the rental-time trigger (52) has nothing left to add
  update public.payments
  set amount_paid = v_paid,
      status = case when v_full then 'paid' else 'pending' end,
      credited_days = case when v_mc then p.credited_days else v_new_days end,
      month_credited = v_mc,
      paid_at = case when v_full then (select max(received_at) from public.payment_receipts where payment_id = p.id) else null end,
      method = (select method from public.payment_receipts where payment_id = p.id order by received_at desc, created_at desc limit 1)
  where id = p.id;

  -- Rental time follows: the difference in days, and the start moves with a corrected first payment date
  if t.property_id is not null and t.lease_end is not null then
    update public.tenants
    set lease_end = (lease_end + (v_new_days - v_old_days) + case when v_first and lease_start = v_old_day then v_new_day - v_old_day else 0 end)::date,
        lease_start = case when v_first and lease_start = v_old_day then v_new_day else lease_start end
    where id = t.id;
    -- never end before it started
    update public.tenants set lease_end = lease_start where id = t.id and lease_start is not null and lease_end < lease_start;
  end if;

  return json_build_object(
    'ok', true,
    'days_before', v_old_days,
    'days_after', v_new_days,
    'amount_paid', v_paid,
    'paid_in_full', v_full
  );
end $$;

revoke execute on function public.edit_receipt(uuid, bigint, timestamptz, text, text) from public, anon;
grant execute on function public.edit_receipt(uuid, bigint, timestamptz, text, text) to authenticated;

-- ────────────── 56_phone_any_country.sql ──────────────

-- 56 · phone numbers from any country (safe to run again; no data is deleted)
--
--  Numbers are saved as +<country code><number> (e.g. +254712345678). Older Ugandan numbers saved as
--  0772 123 456 still work. Two numbers are the same person's when their phone_key is the same, so a Kenyan
--  +254 712 345 678 and a Ugandan +256 712 345 678 are never mixed up (matching on the last 9 digits would).
--  phone_key() gives the same answer as phoneKey() in src/lib/phone.js.

create or replace function public.phone_key(p text) returns text
language sql immutable set search_path = '' as $$
  with x as (
    select btrim(coalesce(p, '')) as raw, regexp_replace(coalesce(p, ''), '\D', '', 'g') as d
  )
  select case
    when raw like '+%' then case when length(d) between 9 and 15 then d else '' end
    when d like '00%' then case when length(substr(d, 3)) between 9 and 15 then substr(d, 3) else '' end
    when d ~ '^7[0-9]{8}$' then '256' || d
    when d ~ '^07[0-9]{8}$' then '256' || substr(d, 2)
    when d ~ '^2567[0-9]{8}$' then d
    when length(d) >= 9 then d
    else ''
  end
  from x;
$$;

-- Sign-in page: what kind of account is this phone number?
create or replace function public.login_phone_status(p_phone text) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select case
       when p.role = 'landlord' and not p.active then 'suspended'
       when p.role = 'landlord' and p.must_change_password then 'first_login'
       when p.role = 'landlord' then 'landlord'
       when p.role = 'tenant' and p.must_change_password then 'tenant_first_login'
       when p.role = 'tenant' then 'tenant'
       else 'not_found'
     end
     from public.profiles p
     where public.phone_key(p_phone) <> ''
       and public.phone_key(p.phone) = public.phone_key(p_phone)
     order by p.created_at desc nulls last
     limit 1),
    'not_found');
$$;

revoke execute on function public.login_phone_status(text) from public;
grant execute on function public.login_phone_status(text) to anon, authenticated;

-- Connecting with a code: the code works for the account with the phone number the landlord typed
-- (any country), or for an account that has no phone number yet
create or replace function public.redeem_connect_code(p_code text) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  t record;
  me uuid := auth.uid();
  v_email text;
  v_key text;
  v_phone text;
  v_name text;
  t_key text;
begin
  if me is null then
    raise exception 'Please sign in first.';
  end if;
  if not exists (select 1 from public.profiles where id = me and role = 'tenant') then
    raise exception 'Only tenant accounts can use a connection code.';
  end if;
  if exists (select 1 from public.tenants where user_id = me and property_id is not null) then
    raise exception 'Your account is already connected to a rental.';
  end if;

  select * into t
  from public.tenants
  where connect_code = upper(trim(p_code))
    and connect_code_expires_at > now()
    and user_id is null
  for update;

  if t.id is null then
    raise exception 'This code is invalid or has expired. Ask your landlord for a new one.';
  end if;

  select lower(coalesce(u.email, '')), nullif(trim(coalesce(p.phone, u.phone, '')), ''), nullif(trim(p.full_name), '')
    into v_email, v_phone, v_name
  from auth.users u left join public.profiles p on p.id = u.id
  where u.id = me;
  v_key := public.phone_key(v_phone);
  t_key := public.phone_key(t.phone);

  -- The landlord gave an email or phone: only that person's account may connect
  if (t.email is not null or t_key <> '') and not (
    (t.email is not null and lower(t.email) = v_email)
    or (t_key <> '' and (t_key = v_key or (t.email is null and v_key = '')))
  ) then
    raise exception 'This code is for a different account. Sign in with the email or phone number your landlord registered for you, or ask them to check your details.';
  end if;

  -- Detach any former-tenant record so user_id stays unique
  update public.tenants set user_id = null where user_id = me;

  -- The tenant's own details replace what the landlord typed
  update public.tenants
  set user_id = me,
      full_name = coalesce(v_name, full_name),
      email = case when v_email = '' or v_email like '%@phone-signin.example.com' then email else v_email end,
      phone = coalesce(v_phone, phone),
      connect_code = null,
      connect_code_expires_at = null
  where id = t.id;

  return t.id;
end $$;

revoke execute on function public.redeem_connect_code(text) from public, anon;
grant execute on function public.redeem_connect_code(text) to authenticated;

-- ────────────── 57_smartphone_after_first_open.sql ──────────────

-- 57 · a tenant without a smartphone becomes a smartphone tenant when they FIRST OPEN THEIR DASHBOARD
--      (safe to run again; no data is deleted)
--
--  Giving app access only creates their login; they stay "no smartphone" (managed_by_landlord = true) until they
--  really open their dashboard in the app:
--   • mark_dashboard_opened()   called by the tenant's dashboard, switches them over once
--   • change_managed_phone()    until then their landlord can still correct the phone number they sign in with
--   • one house per tenant (27) now compares the whole phone number, not the last 9 digits (see 56)

create or replace function public.mark_dashboard_opened() returns boolean
language plpgsql volatile security definer set search_path = '' as $$
begin
  -- Only once their own account is set up (email + password chosen)
  if not exists (select 1 from public.profiles where id = auth.uid() and role = 'tenant' and not must_change_password) then
    return false;
  end if;
  update public.tenants set managed_by_landlord = false
  where user_id = auth.uid() and property_id is not null and managed_by_landlord;
  return found;
end $$;
revoke execute on function public.mark_dashboard_opened() from public, anon;
grant execute on function public.mark_dashboard_opened() to authenticated;

create or replace function public.change_managed_phone(p_tenant_id uuid, p_phone text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  t public.tenants%rowtype;
  v_phone text := nullif(btrim(p_phone), '');
begin
  if not public.is_landlord() then
    raise exception 'Only landlords can do this.';
  end if;
  select * into t from public.tenants where id = p_tenant_id and landlord_id = auth.uid() for update;
  if not found or t.managed_by_landlord is not true then
    raise exception 'Only the number of a tenant without a smartphone can be changed here.';
  end if;
  if public.phone_key(v_phone) = '' or char_length(v_phone) > 30 then
    raise exception 'Enter a valid phone number.';
  end if;

  if t.user_id is not null then
    -- Their login exists: allowed only while it has never been set up by the tenant
    if not exists (
      select 1 from public.profiles p
      where p.id = t.user_id and p.role = 'tenant' and p.must_change_password and p.email like '%@phone-signin.example.com'
    ) then
      raise exception 'This tenant has already set up their account. They change their number in their own settings.';
    end if;
    if exists (
      select 1 from public.profiles p
      where p.id <> t.user_id and public.phone_key(p.phone) = public.phone_key(v_phone)
    ) then
      raise exception 'This phone number is already used by another Renta account.';
    end if;
    update public.profiles set phone = v_phone where id = t.user_id;
  end if;
  update public.tenants set phone = v_phone where id = t.id;
end $$;
revoke execute on function public.change_managed_phone(uuid, text) from public, anon;
grant execute on function public.change_managed_phone(uuid, text) to authenticated;

create or replace function public.check_one_house_per_tenant() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_key text := public.phone_key(new.phone);
  v_other record;
begin
  if new.property_id is null then
    return new;
  end if;

  select t.full_name, p.name as house into v_other
  from public.tenants t
  left join public.properties p on p.id = t.property_id
  where t.id <> new.id
    and t.property_id is not null
    and (
      (new.user_id is not null and t.user_id = new.user_id)
      or (new.email is not null and new.email not like '%@phone-signin.example.com' and lower(t.email) = lower(new.email))
      or (v_key <> '' and public.phone_key(t.phone) = v_key)
    )
  limit 1;

  if found then
    raise exception '%', format('%s already rents %s. A tenant can only be in one house or room at a time.',
      v_other.full_name, coalesce(v_other.house, 'another house'));
  end if;
  return new;
end $$;

-- ────────────── 58_visits_downloads_ratings.sql ──────────────

-- 58 · website visits, web app downloads and star ratings (safe to run again; no data is deleted)
--
--  All of it is for the main admin only. Browsers never touch the tables: they call the functions below.
--   • register_web_install()  a device that installed the app from the website, counted once
--   • record_visit()          a visit to the website: one per person until they have been away for a while
--   • rating_state() / submit_rating() / rating_later()   stars, asked after 7 days of use, filled in once
--   • site_stats() / admin_ratings()                      what the main admin sees

-- ── Tables ──
create table if not exists public.web_installs (
  device_id text primary key, -- a random code, nothing personal
  platform text not null check (platform in ('android', 'ios', 'windows', 'mac', 'other')),
  first_seen timestamptz not null default now(),
  last_seen timestamptz not null default now()
);
create index if not exists web_installs_first_seen_idx on public.web_installs (first_seen);

create table if not exists public.site_visitors (
  visitor text primary key, -- a random code, nothing personal
  first_visit timestamptz not null default now(),
  last_visit timestamptz not null default now(),
  visits integer not null default 1
);
create index if not exists site_visitors_last_visit_idx on public.site_visitors (last_visit);

create table if not exists public.site_visit_days (
  day date primary key,
  visits integer not null default 0,
  visitors integer not null default 0
);

-- One rating per account. A deleted account's stars stay in the average, without the person.
create table if not exists public.app_ratings (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique references auth.users (id) on delete set null,
  role text not null check (role in ('landlord', 'tenant')),
  stars smallint not null check (stars between 1 and 5),
  created_at timestamptz not null default now()
);
-- When each account started using the app, and when it may be asked
create table if not exists public.app_rating_asks (
  user_id uuid primary key references auth.users (id) on delete cascade,
  first_used timestamptz not null default now(),
  ask_after timestamptz
);

do $$
declare t text;
begin
  foreach t in array array['web_installs', 'site_visitors', 'site_visit_days', 'app_ratings', 'app_rating_asks'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
  -- The main admin may read these (it also makes the numbers update live)
  foreach t in array array['web_installs', 'site_visit_days', 'app_ratings'] loop
    execute format('drop policy if exists "main admin reads" on public.%I', t);
    execute format('create policy "main admin reads" on public.%I for select to authenticated using (public.is_superadmin())', t);
    execute format('grant select on public.%I to authenticated', t);
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception when duplicate_object then null;
    end;
  end loop;
end $$;

-- ── Web app downloads ──
create or replace function public.register_web_install(p_device text, p_platform text) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if p_device is null or p_device !~ '^[A-Za-z0-9]{16,64}$'
    or p_platform is null or p_platform not in ('android', 'ios', 'windows', 'mac', 'other') then
    return;
  end if;
  update public.web_installs set last_seen = now() where device_id = p_device;
  if found then return; end if;
  -- A limit, so nobody can fill the table with invented devices
  if (select count(*) from public.web_installs where first_seen > now() - interval '1 day') >= 5000 then return; end if;
  insert into public.web_installs (device_id, platform) values (p_device, p_platform) on conflict do nothing;
end $$;

-- ── Website visits ──
create or replace function public.record_visit(p_visitor text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_today date := public.kampala_today();
  v_last timestamptz;
  v_new_today boolean;
begin
  if p_visitor is null or p_visitor !~ '^[A-Za-z0-9]{16,64}$' or public.is_superadmin() then
    return;
  end if;
  select last_visit into v_last from public.site_visitors where visitor = p_visitor for update;
  if found then
    if v_last > now() - interval '25 minutes' then return; end if; -- still the same visit
    update public.site_visitors set last_visit = now(), visits = visits + 1 where visitor = p_visitor;
    v_new_today := (v_last at time zone 'Africa/Kampala')::date < v_today;
  else
    if coalesce((select visitors from public.site_visit_days where day = v_today), 0) >= 50000 then return; end if;
    insert into public.site_visitors (visitor) values (p_visitor) on conflict do nothing;
    if not found then return; end if; -- counted by another tab at the same moment
    v_new_today := true;
  end if;
  insert into public.site_visit_days as d (day, visits, visitors) values (v_today, 1, v_new_today::int)
  on conflict (day) do update set visits = d.visits + 1, visitors = d.visitors + excluded.visitors;
end $$;

-- ── Star ratings ──
-- 'ask' = show the stars now · 'wait' = not yet · 'done' = already rated
create or replace function public.rating_state() returns text
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_ask public.app_rating_asks%rowtype;
begin
  if me is null or not exists (
    select 1 from public.profiles
    where id = me and role in ('landlord', 'tenant') and coalesce(active, true) and not coalesce(must_change_password, false)
  ) then
    return 'wait';
  end if;
  if exists (select 1 from public.app_ratings where user_id = me) then return 'done'; end if;
  -- First time seen here: an account already in use counts from its last sign-in
  insert into public.app_rating_asks (user_id, first_used)
  values (me, least(now(), coalesce((select u.last_sign_in_at from auth.users u where u.id = me), now())))
  on conflict do nothing;
  select * into v_ask from public.app_rating_asks where user_id = me;
  return case
    when v_ask.first_used <= now() - interval '7 days' and (v_ask.ask_after is null or v_ask.ask_after <= now()) then 'ask'
    else 'wait'
  end;
end $$;

-- "Not now": asked again a week later
create or replace function public.rating_later() returns void
language sql volatile security definer set search_path = '' as $$
  update public.app_rating_asks set ask_after = now() + interval '7 days' where user_id = auth.uid();
$$;

-- Once only: a second rating changes nothing
create or replace function public.submit_rating(p_stars integer) returns boolean
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
begin
  select role into v_role from public.profiles
  where id = me and role in ('landlord', 'tenant') and coalesce(active, true) and not coalesce(must_change_password, false);
  if v_role is null then raise exception 'Only landlords and tenants can rate Renta UG.'; end if;
  if p_stars is null or p_stars not between 1 and 5 then raise exception 'Choose 1 to 5 stars.'; end if;
  if not exists (select 1 from public.app_rating_asks where user_id = me and first_used <= now() - interval '7 days') then
    raise exception 'You can rate Renta UG after using it for 7 days.';
  end if;
  insert into public.app_ratings (user_id, role, stars) values (me, v_role, p_stars) on conflict (user_id) do nothing;
  return found;
end $$;

-- ── Main admin ──
create or replace function public.site_stats() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_today date := public.kampala_today();
begin
  if not public.is_superadmin() then raise exception 'Only the main admin can see this.'; end if;
  return jsonb_build_object(
    'visits', (select coalesce(sum(visits), 0) from public.site_visit_days),
    'visitors', (select count(*) from public.site_visitors),
    'today', (select coalesce(sum(visits), 0) from public.site_visit_days where day = v_today),
    'todayVisitors', (select coalesce(sum(visitors), 0) from public.site_visit_days where day = v_today),
    'week', (select coalesce(sum(visits), 0) from public.site_visit_days where day > v_today - 7),
    'weekVisitors', (select count(*) from public.site_visitors where (last_visit at time zone 'Africa/Kampala')::date > v_today - 7),
    'month', (select coalesce(sum(visits), 0) from public.site_visit_days where day > v_today - 30),
    'monthVisitors', (select count(*) from public.site_visitors where (last_visit at time zone 'Africa/Kampala')::date > v_today - 30),
    'day', v_today,
    'days', coalesce((select jsonb_agg(jsonb_build_object('day', day, 'visits', visits, 'visitors', visitors) order by day)
                      from public.site_visit_days where day > v_today - 14), '[]'),
    'web', (select count(*) from public.web_installs),
    'webActive', (select count(*) from public.web_installs where last_seen > now() - interval '30 days'),
    'webToday', (select count(*) from public.web_installs where (first_seen at time zone 'Africa/Kampala')::date = v_today),
    'webPlatforms', coalesce((select jsonb_object_agg(platform, n) from (select platform, count(*) n from public.web_installs group by platform) x), '{}'),
    'store', (select count(*) from public.app_installs),
    'ratings', (select count(*) from public.app_ratings),
    'average', (select round(avg(stars), 1) from public.app_ratings)
  );
end $$;

create or replace function public.admin_ratings() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_superadmin() then raise exception 'Only the main admin can see this.'; end if;
  return jsonb_build_object(
    'total', (select count(*) from public.app_ratings),
    'average', (select round(avg(stars), 1) from public.app_ratings),
    'counts', coalesce((select jsonb_object_agg(stars, n) from (select stars, count(*) n from public.app_ratings group by stars) x), '{}'),
    'list', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', r.id, 'userId', r.user_id, 'role', r.role, 'stars', r.stars, 'createdAt', r.created_at,
        'name', p.full_name, 'phone', p.phone,
        'email', case when p.email like '%@phone-signin.example.com' then null else p.email end,
        'tenantId', (select t.id from public.tenants t where t.user_id = r.user_id order by t.property_id is null limit 1)
      ) order by r.created_at desc)
      from (select * from public.app_ratings order by created_at desc limit 1000) r
      left join public.profiles p on p.id = r.user_id
    ), '[]')
  );
end $$;

-- ── Who may call what ──
revoke execute on function public.register_web_install(text, text), public.record_visit(text) from public;
grant execute on function public.register_web_install(text, text), public.record_visit(text) to anon, authenticated;
revoke execute on function public.rating_state(), public.rating_later(), public.submit_rating(integer), public.site_stats(), public.admin_ratings() from public, anon;
grant execute on function public.rating_state(), public.rating_later(), public.submit_rating(integer), public.site_stats(), public.admin_ratings() to authenticated;

-- ────────────── 59_live_visits_and_app_downloads.sql ──────────────

-- 59 · visits and downloads, live and with their details (safe to run again; no data is deleted)
--
--  What counts (builds on 58):
--   • VISIT     someone opens the website, on any system. Signing in on the website is part of that visit: it is
--               still a visit, never a download. iPhone, Windows and Mac are always visits.
--   • DOWNLOAD  an account signs in inside the Android app. One phone is one download, however many accounts use it.
--   • INSTALLED Android says the app was installed, but nobody has signed in there yet.
--  Each one keeps its proof (when, which device, who), so every number on the main admin's page can be checked.

-- ── Downloads: accounts signed in inside the Android app ──
create table if not exists public.app_devices (
  id uuid primary key default gen_random_uuid(),
  device_id text not null, -- a random code for the phone
  user_id uuid references auth.users (id) on delete set null,
  role text not null check (role in ('landlord', 'tenant')),
  source text not null check (source in ('website', 'play')),
  device text not null default '', -- e.g. "Samsung SM-A515F (Android) · Chrome"
  first_at timestamptz not null default now(),
  last_at timestamptz not null default now(),
  unique (device_id, user_id)
);
create index if not exists app_devices_first_idx on public.app_devices (first_at desc);

-- ── Visits, one row each (kept 90 days; the totals in site_visit_days are kept for good) ──
create table if not exists public.site_visits (
  id bigint generated always as identity primary key,
  visitor text not null,
  at timestamptz not null default now(),
  system text not null check (system in ('android', 'ios', 'windows', 'mac', 'other')),
  device text not null default '',
  user_id uuid references auth.users (id) on delete set null,
  role text,
  signed_in_at timestamptz -- signed in on the website during this visit
);
create index if not exists site_visits_at_idx on public.site_visits (at desc);
create index if not exists site_visits_visitor_idx on public.site_visits (visitor, at desc);

do $$
declare t text;
begin
  foreach t in array array['app_devices', 'site_visits'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
    execute format('drop policy if exists "main admin reads" on public.%I', t);
    execute format('create policy "main admin reads" on public.%I for select to authenticated using (public.is_superadmin())', t);
    execute format('grant select on public.%I to authenticated', t);
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception when duplicate_object then null;
    end;
  end loop;
end $$;

-- ── A visit ──
-- p_new = the browser says this is a new visit (away for half an hour); otherwise it only signs this visit in
drop function if exists public.record_visit(text);
create or replace function public.record_visit(p_visitor text, p_system text, p_device text, p_new boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_today date := public.kampala_today();
  v_device text := left(coalesce(p_device, ''), 80);
  v_user uuid := auth.uid();
  v_role text;
  v_last timestamptz;
  v_new_today boolean;
begin
  if p_visitor is null or p_visitor !~ '^[A-Za-z0-9]{16,64}$'
    or p_system is null or p_system not in ('android', 'ios', 'windows', 'mac', 'other') then
    return;
  end if;
  if v_user is not null then
    select role into v_role from public.profiles where id = v_user;
    if v_role = 'superadmin' then return; end if; -- the main admin's own pages are not visits
  end if;

  select last_visit into v_last from public.site_visitors where visitor = p_visitor for update;
  if found then
    -- Still the same visit: only note who signed in
    if p_new is not true and v_last > now() - interval '12 hours' or v_last > now() - interval '25 minutes' then
      if v_user is not null then
        update public.site_visits set user_id = v_user, role = v_role, signed_in_at = now()
        where id = (select id from public.site_visits where visitor = p_visitor order by at desc, id desc limit 1)
          and user_id is distinct from v_user;
      end if;
      return;
    end if;
    update public.site_visitors set last_visit = now(), visits = visits + 1 where visitor = p_visitor;
    v_new_today := (v_last at time zone 'Africa/Kampala')::date < v_today;
  else
    if coalesce((select visitors from public.site_visit_days where day = v_today), 0) >= 50000 then return; end if;
    insert into public.site_visitors (visitor) values (p_visitor) on conflict do nothing;
    if not found then return; end if; -- counted by another tab at the same moment
    v_new_today := true;
  end if;

  insert into public.site_visit_days as d (day, visits, visitors) values (v_today, 1, v_new_today::int)
  on conflict (day) do update set visits = d.visits + 1, visitors = d.visitors + excluded.visitors;
  insert into public.site_visits (visitor, system, device, user_id, role, signed_in_at)
  values (p_visitor, p_system, v_device, v_user, v_role, case when v_user is not null then now() end);
  delete from public.site_visits where at < now() - interval '90 days';
end $$;

-- ── A download: an account signed in inside the Android app ──
create or replace function public.register_app_sign_in(p_device text, p_source text, p_name text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
begin
  if p_device is null or p_device !~ '^[A-Za-z0-9]{16,64}$' or p_source is null or p_source not in ('website', 'play') then
    return;
  end if;
  select role into v_role from public.profiles where id = me and role in ('landlord', 'tenant') and coalesce(active, true);
  if v_role is null then return; end if; -- signed out, suspended, or the main admin
  update public.app_devices set last_at = now(), device = left(coalesce(nullif(p_name, ''), device), 80)
  where device_id = p_device and user_id = me;
  if found then return; end if;
  -- A limit, so one account cannot invent downloads
  if (select count(*) from public.app_devices where user_id = me) >= 20 then return; end if;
  insert into public.app_devices (device_id, user_id, role, source, device)
  values (p_device, me, v_role, p_source, left(coalesce(p_name, ''), 80))
  on conflict do nothing;
end $$;

-- ── Main admin: the numbers ──
create or replace function public.site_stats() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_today date := public.kampala_today();
  v_start timestamptz := (v_today::timestamp at time zone 'Africa/Kampala');
begin
  if not public.is_superadmin() then raise exception 'Only the main admin can see this.'; end if;
  return jsonb_build_object(
    'visits', (select coalesce(sum(visits), 0) from public.site_visit_days),
    'visitors', (select count(*) from public.site_visitors),
    'today', (select coalesce(sum(visits), 0) from public.site_visit_days where day = v_today),
    'todayVisitors', (select coalesce(sum(visitors), 0) from public.site_visit_days where day = v_today),
    'week', (select coalesce(sum(visits), 0) from public.site_visit_days where day > v_today - 7),
    'weekVisitors', (select count(*) from public.site_visitors where (last_visit at time zone 'Africa/Kampala')::date > v_today - 7),
    'month', (select coalesce(sum(visits), 0) from public.site_visit_days where day > v_today - 30),
    'monthVisitors', (select count(*) from public.site_visitors where (last_visit at time zone 'Africa/Kampala')::date > v_today - 30),
    'now', (select count(distinct visitor) from public.site_visits where greatest(at, signed_in_at) > now() - interval '5 minutes'),
    'day', v_today,
    'days', coalesce((select jsonb_agg(jsonb_build_object('day', day, 'visits', visits, 'visitors', visitors) order by day)
                      from public.site_visit_days where day > v_today - 14), '[]'),
    -- the last 30 days, from the visits themselves
    'systems', coalesce((select jsonb_object_agg(system, n) from (
                  select system, count(*) n from public.site_visits where at > now() - interval '30 days' group by system) x), '{}'),
    'signedIn', (select count(*) from public.site_visits where at > now() - interval '30 days' and signed_in_at is not null),
    'signedInToday', (select count(*) from public.site_visits where signed_in_at >= v_start),
    -- downloads = phones where an account signed in inside the Android app
    'downloads', (select count(distinct device_id) from public.app_devices),
    'downloadsToday', (select count(*) from (select device_id from public.app_devices group by device_id having min(first_at) >= v_start) x),
    'downloadsActive', (select count(distinct device_id) from public.app_devices where last_at > now() - interval '30 days'),
    'downloadsWebsite', (select count(distinct device_id) from public.app_devices where source = 'website'),
    'downloadsPlay', (select count(distinct device_id) from public.app_devices where source = 'play'),
    'downloadsLandlords', (select count(distinct device_id) from public.app_devices where role = 'landlord'),
    'downloadsTenants', (select count(distinct device_id) from public.app_devices where role = 'tenant'),
    -- Android said "installed", nobody has signed in on that phone yet
    'installedOnly', (select count(*) from public.web_installs w where w.platform = 'android'
                      and not exists (select 1 from public.app_devices d where d.device_id = w.device_id)),
    'ratings', (select count(*) from public.app_ratings),
    'average', (select round(avg(stars), 1) from public.app_ratings)
  );
end $$;

-- ── Main admin: the proof behind the numbers ──
create or replace function public.site_details() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_superadmin() then raise exception 'Only the main admin can see this.'; end if;
  return jsonb_build_object(
    'downloads', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', d.id, 'userId', d.user_id, 'role', d.role, 'source', d.source, 'device', d.device, 'phoneCode', left(d.device_id, 8),
        'firstAt', d.first_at, 'lastAt', d.last_at, 'name', p.full_name, 'phone', p.phone,
        'email', case when p.email like '%@phone-signin.example.com' then null else p.email end,
        'tenantId', (select t.id from public.tenants t where t.user_id = d.user_id order by t.property_id is null limit 1)
      ) order by d.first_at desc)
      from (select * from public.app_devices order by first_at desc limit 200) d
      left join public.profiles p on p.id = d.user_id
    ), '[]'),
    'visits', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', v.id, 'at', v.at, 'signedInAt', v.signed_in_at, 'system', v.system, 'device', v.device,
        'userId', v.user_id, 'role', v.role, 'name', p.full_name,
        'tenantId', (select t.id from public.tenants t where t.user_id = v.user_id order by t.property_id is null limit 1)
      ) order by v.at desc, v.id desc)
      from (select * from public.site_visits order by at desc, id desc limit 200) v
      left join public.profiles p on p.id = v.user_id
    ), '[]'),
    'installed', coalesce((
      select jsonb_agg(jsonb_build_object('code', left(w.device_id, 8), 'at', w.first_seen, 'lastAt', w.last_seen) order by w.first_seen desc)
      from (select * from public.web_installs w where w.platform = 'android'
            and not exists (select 1 from public.app_devices d where d.device_id = w.device_id)
            order by first_seen desc limit 100) w
    ), '[]')
  );
end $$;

revoke execute on function public.record_visit(text, text, text, boolean) from public;
grant execute on function public.record_visit(text, text, text, boolean) to anon, authenticated;
revoke execute on function public.register_app_sign_in(text, text, text), public.site_stats(), public.site_details() from public, anon;
grant execute on function public.register_app_sign_in(text, text, text), public.site_stats(), public.site_details() to authenticated;

-- ────────────── 60_signed_in_accounts.sql ──────────────

-- 60 · accounts that are signed in, with their information (safe to run again; no data is changed)
--
--  For the main admin's Downloads & visits page. Read from the sign-in system itself (auth.sessions): an account is
--  signed in when it has a session that was not signed out and has not expired. Never returned: passwords, sign-in
--  tokens, IP addresses.

create or replace function public.admin_signed_in() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_sessions jsonb;
  v_known boolean := true;
begin
  if not public.is_superadmin() then raise exception 'Only the main admin can see this.'; end if;

  begin
    execute $q$
      select coalesce(jsonb_object_agg(x.user_id, x.list), '{}') from (
        select s.user_id, jsonb_agg(jsonb_build_object(
          'signedInAt', s.created_at,
          'lastActive', greatest(s.created_at, s.updated_at, s.refreshed_at at time zone 'UTC'),
          'agent', left(s.user_agent, 300)
        ) order by greatest(s.created_at, s.updated_at, s.refreshed_at at time zone 'UTC') desc) as list
        from auth.sessions s
        where s.not_after is null or s.not_after > now()
        group by s.user_id) x $q$ into v_sessions;
  exception when others then
    -- The sessions could not be read here: accounts that have signed in before are listed, and the page says so
    v_known := false;
    v_sessions := '{}';
  end;

  return jsonb_build_object(
    'known', v_known,
    'accounts', coalesce((
      select jsonb_agg(a.info order by a.active_at desc nulls last)
      from (
        select z.active_at, jsonb_build_object(
          'id', p.id, 'name', p.full_name, 'role', p.role, 'phone', p.phone,
          'email', case when p.email like '%@phone-signin.example.com' then null else p.email end,
          'enabled', coalesce(p.active, true), 'ready', not coalesce(p.must_change_password, false),
          'joinedAt', p.created_at, 'lastSignInAt', z.last_sign_in_at, 'lastActive', z.active_at,
          'sessions', z.sessions,
          'appDevices', coalesce((select jsonb_agg(jsonb_build_object('device', d.device, 'source', d.source, 'firstAt', d.first_at, 'lastAt', d.last_at) order by d.last_at desc)
                                  from public.app_devices d where d.user_id = p.id), '[]'),
          'webVisits', (select count(*) from public.site_visits v where v.user_id = p.id),
          'lastWebVisit', (select max(v.at) from public.site_visits v where v.user_id = p.id),
          'stars', (select r.stars from public.app_ratings r where r.user_id = p.id),
          'landlord', case when p.role = 'landlord' then jsonb_build_object(
            'plan', p.subscription_plan, 'tier', p.subscription_tier, 'until', p.subscription_until,
            'exempt', p.subscription_exempt, 'plannedUnits', p.planned_units,
            'rentals', (select count(*) from public.rentals x where x.landlord_id = p.id),
            'places', (select count(*) from public.properties x where x.landlord_id = p.id),
            'tenants', (select count(*) from public.tenants x where x.landlord_id = p.id and x.property_id is not null),
            'collected', (select coalesce(sum(x.amount), 0) from public.payment_receipts x where x.landlord_id = p.id),
            'unpaid', (select coalesce(sum(x.amount - x.amount_paid), 0) from public.payments x where x.landlord_id = p.id and x.status <> 'paid')
          ) end,
          'tenant', case when p.role = 'tenant' then (
            select jsonb_build_object(
              'id', t.id, 'renting', t.property_id is not null,
              'place', h.name, 'rental', b.name, 'location', h.location, 'rent', h.rent,
              'leaseStart', t.lease_start, 'leaseEnd', t.lease_end, 'endedAt', t.ended_at,
              'landlordId', t.landlord_id, 'landlordName', l.full_name, 'landlordPhone', l.phone,
              'paid', (select coalesce(sum(x.amount), 0) from public.payment_receipts x where x.tenant_id = t.id),
              'unpaid', (select coalesce(sum(x.amount - x.amount_paid), 0) from public.payments x where x.tenant_id = t.id and x.status <> 'paid')
            )
            from public.tenants t
            left join public.properties h on h.id = coalesce(t.property_id, t.last_property_id)
            left join public.rentals b on b.id = h.rental_id
            left join public.profiles l on l.id = t.landlord_id
            where t.user_id = p.id
            order by t.property_id is null, t.created_at desc limit 1
          ) end
        ) as info
        from public.profiles p
        join lateral (
          select u.last_sign_in_at, coalesce(v_sessions -> p.id::text, '[]') as sessions,
                 coalesce((v_sessions -> p.id::text -> 0 ->> 'lastActive')::timestamptz, u.last_sign_in_at) as active_at
          from auth.users u where u.id = p.id
        ) z on true
        where case when v_known then v_sessions ? p.id::text else z.last_sign_in_at is not null end
        order by z.active_at desc nulls last
        limit 500
      ) a
    ), '[]'),
    'total', case when v_known then (select count(*) from public.profiles p where v_sessions ? p.id::text)
                  else (select count(*) from public.profiles p join auth.users u on u.id = p.id where u.last_sign_in_at is not null) end
  );
end $$;

revoke execute on function public.admin_signed_in() from public, anon;
grant execute on function public.admin_signed_in() to authenticated;

-- ────────────── 61_exact_time.sql ──────────────

-- 61 · rent and subscriptions are counted to the exact time (safe to run again; no data is deleted)
--
--  A day is 24 complete hours from the moment the time started, not a calendar day.
--    • Subscription: starts the moment Renta UG confirms the payment. 30 days later at that same time it ends.
--    • Rent: starts the moment the first payment is confirmed (recorded by the landlord with an earlier date: that
--      date, at the time it was recorded). Months run on from each other, so the time of day never changes.
--  The dates stay as they are; only the time of day is kept beside them, and it is never shown to anyone:
--    tenants.rent_clock            lease_end + rent_clock                     = the moment the rent ends
--    profiles.subscription_clock   subscription_until + 1 day + that clock    = the moment the subscription ends
--  Only the triggers below write these columns.

create or replace function public.rent_ends_at(p_end date, p_clock time) returns timestamptz
language sql immutable set search_path = '' as $$
  select (p_end + coalesce(p_clock, time '24:00')) at time zone 'Africa/Kampala';
$$;
create or replace function public.subscription_ends_at(p_until date, p_clock time) returns timestamptz
language sql immutable set search_path = '' as $$
  select (p_until + 1 + coalesce(p_clock, time '00:00')) at time zone 'Africa/Kampala';
$$;
revoke execute on function public.rent_ends_at(date, time) from public, anon;
revoke execute on function public.subscription_ends_at(date, time) from public, anon;
grant execute on function public.rent_ends_at(date, time) to authenticated, service_role;
grant execute on function public.subscription_ends_at(date, time) to authenticated, service_role;

-- ── The columns. What is already running gets the time its first payment was confirmed, once ──
do $$
begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'tenants' and column_name = 'rent_clock') then
    alter table public.tenants add column rent_clock time;
    update public.tenants t
    set rent_clock = date_trunc('second', coalesce(
      (select min(c.reviewed_at) from public.cash_payments c where c.tenant_id = t.id and c.status = 'confirmed'),
      t.created_at) at time zone 'Africa/Kampala')::time
    where t.lease_end is not null;
  end if;
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'profiles' and column_name = 'subscription_clock') then
    alter table public.profiles add column subscription_clock time;
    update public.profiles p
    set subscription_clock = coalesce(
      -- the payment that started the running subscription (the ones after it were added on top)
      (select date_trunc('second', s.reviewed_at at time zone 'Africa/Kampala')::time
       from public.subscription_payments s
       where s.landlord_id = p.id and s.status = 'confirmed' and s.period_start = (s.reviewed_at at time zone 'Africa/Kampala')::date
       order by s.reviewed_at desc limit 1),
      time '00:00')
    where p.subscription_until is not null;
  end if;
end $$;

-- ── Rent: the time of day is set once, when the rental time starts ──
create or replace function public.keep_rent_clock() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.lease_end is null then
    new.rent_clock := null;
  elsif tg_op = 'INSERT' then
    new.rent_clock := date_trunc('second', now() at time zone 'Africa/Kampala')::time;
  elsif old.lease_end is null then
    new.rent_clock := date_trunc('second', now() at time zone 'Africa/Kampala')::time;
  else
    new.rent_clock := old.rent_clock;
  end if;
  return new;
end $$;
drop trigger if exists tenants_rent_clock on public.tenants;
create trigger tenants_rent_clock before insert or update on public.tenants
  for each row execute function public.keep_rent_clock();

-- ── Subscription: set when it starts (first payment, or the first after it ended). Renewed in time: it runs on ──
create or replace function public.keep_subscription_clock() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.subscription_until is null then
    new.subscription_clock := null;
  elsif tg_op = 'INSERT' then
    new.subscription_clock := date_trunc('second', now() at time zone 'Africa/Kampala')::time;
  elsif new.subscription_until is distinct from old.subscription_until
    and (old.subscription_until is null or public.subscription_ends_at(old.subscription_until, old.subscription_clock) <= now()) then
    new.subscription_clock := date_trunc('second', now() at time zone 'Africa/Kampala')::time;
  else
    new.subscription_clock := old.subscription_clock;
  end if;
  return new;
end $$;
drop trigger if exists profiles_zz_subscription_clock on public.profiles;
create trigger profiles_zz_subscription_clock before insert or update on public.profiles
  for each row execute function public.keep_subscription_clock();

-- ── Is this landlord's subscription running right now? ──
create or replace function public.landlord_subscribed(p_user uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select p.role <> 'landlord' or p.subscription_exempt
            or coalesce(public.subscription_ends_at(p.subscription_until, p.subscription_clock) > now(), false)
     from public.profiles p where p.id = p_user),
    true);
$$;

-- ── Confirming a subscription: the same rules, and the date told is the day it really ends ──
create or replace function public.admin_confirm_subscription_payment(p_id uuid) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  r public.subscription_payments;
  p record;
  v_start date;
  v_end date;
begin
  perform public.admin_require();
  select * into r from public.subscription_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if r.status <> 'pending' then raise exception 'This payment has already been %.', r.status; end if;
  select * into p from public.profiles where id = r.landlord_id for update;

  v_start := case when p.subscription_until >= public.kampala_today() then p.subscription_until + 1 else public.kampala_today() end;
  v_end := v_start + public.subscription_days(r.months) - 1;

  update public.profiles set subscription_until = v_end, subscription_plan = r.plan, subscription_tier = r.tier where id = r.landlord_id;
  update public.subscription_payments
  set status = 'confirmed', period_start = v_start, period_end = v_end, reviewed_by = auth.uid(), reviewed_at = now()
  where id = r.id;

  insert into public.staff_notifications (user_id, type, title, body, url)
  values (r.landlord_id, 'subscription', 'Subscription renewed',
    format('Thank you! Your %s scale %s payment of %s was received. Your Renta UG subscription now runs until %s (%s days).',
      initcap(r.tier), r.plan, public.ugx(r.amount), to_char(v_end + 1, 'FMDD Mon YYYY'), public.subscription_days(r.months)),
    '/landlord/subscription');
  perform public.admin_log('subscription.confirm', 'landlord', r.landlord_id,
    format('Confirmed %s %s scale %s subscription from %s, now runs to %s', public.ugx(r.amount), r.tier, r.plan,
      coalesce(nullif(p.full_name, ''), p.email), to_char(v_end + 1, 'FMDD Mon YYYY')));
  return json_build_object('until', v_end + 1, 'start', v_start);
end $$;

create or replace function public.admin_record_subscription_cash(
  p_landlord uuid, p_tier text, p_plan text, p_paid_on date default null, p_note text default null
) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  s public.billing_settings;
  p record;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_note text := nullif(left(trim(coalesce(p_note, '')), 200), '');
  v_units int;
  v_amount bigint;
  v_months int;
  v_start date;
  v_end date;
  v_id uuid;
begin
  perform public.admin_require();
  select * into p from public.profiles where id = p_landlord and role = 'landlord' for update;
  if not found then raise exception 'Landlord not found.'; end if;
  if p.subscription_exempt then raise exception 'This is the permanent free account: there is nothing to pay.'; end if;
  if p_tier not in ('small', 'big') then raise exception 'Choose Small scale or Big scale.'; end if;
  if p_plan not in ('monthly', 'yearly') then raise exception 'Choose monthly or yearly.'; end if;
  if v_paid_on > public.kampala_today() then raise exception 'The payment date cannot be in the future.'; end if;
  if v_paid_on < public.kampala_today() - 366 then raise exception 'The payment date is more than a year ago.'; end if;

  select * into s from public.billing_settings where id = 1;
  v_units := public.landlord_unit_count(p_landlord);
  if p_tier = 'small' and v_units > s.small_max_units then
    raise exception 'This landlord has % houses and rooms. Small scale covers up to %, so choose Big scale.', v_units, s.small_max_units;
  end if;

  v_amount := case
    when p_tier = 'big' and p_plan = 'yearly' then s.big_yearly
    when p_tier = 'big' then s.big_monthly
    when p_plan = 'yearly' then s.small_yearly
    else s.small_monthly end;
  v_months := case p_plan when 'yearly' then 12 else 1 end;

  v_start := case when p.subscription_until >= public.kampala_today() then p.subscription_until + 1 else public.kampala_today() end;
  v_end := v_start + public.subscription_days(v_months) - 1;

  insert into public.subscription_payments (
    landlord_id, tier, plan, months, amount, network, sender_phone, sender_name, reference, paid_on,
    status, period_start, period_end, reviewed_by, reviewed_at, note
  ) values (
    p_landlord, p_tier, p_plan, v_months, v_amount, 'cash', null, 'CASH', null, v_paid_on,
    'confirmed', v_start, v_end, auth.uid(), now(), v_note
  ) returning id into v_id;

  update public.profiles set subscription_until = v_end, subscription_plan = p_plan, subscription_tier = p_tier where id = p_landlord;

  insert into public.staff_notifications (user_id, type, title, body, url)
  values (p_landlord, 'subscription', 'Subscription paid in cash',
    format('Thank you! Renta UG received your cash payment of %s for %s scale, %s. Your subscription now runs until %s (%s days).',
      public.ugx(v_amount), initcap(p_tier), p_plan, to_char(v_end + 1, 'FMDD Mon YYYY'), public.subscription_days(v_months)),
    '/landlord/subscription');
  perform public.admin_log('subscription.cash', 'landlord', p_landlord,
    format('Recorded %s cash for %s scale %s subscription from %s, now runs to %s%s', public.ugx(v_amount), p_tier, p_plan,
      coalesce(nullif(p.full_name, ''), p.email), to_char(v_end + 1, 'FMDD Mon YYYY'), coalesce(' (' || v_note || ')', '')));

  return json_build_object('id', v_id, 'amount', v_amount, 'start', v_start, 'until', v_end + 1);
end $$;

create or replace function public.admin_grant_subscription(p_landlord uuid, p_days int, p_note text default null) returns date
language plpgsql volatile security definer set search_path = '' as $$
declare
  p record;
  v_end date;
begin
  perform public.admin_require();
  if p_days is null or p_days < 1 or p_days > 730 then raise exception 'Choose between 1 and 730 days.'; end if;
  select * into p from public.profiles where id = p_landlord and role = 'landlord' for update;
  if not found then raise exception 'Landlord not found.'; end if;
  v_end := greatest(coalesce(p.subscription_until, public.kampala_today() - 1), public.kampala_today() - 1) + p_days;
  update public.profiles set subscription_until = v_end where id = p_landlord;
  insert into public.staff_notifications (user_id, type, title, body, url)
  values (p_landlord, 'subscription', 'Subscription extended',
    format('Renta UG added %s day%s to your subscription%s. It now runs until %s.',
      p_days, case when p_days = 1 then '' else 's' end, coalesce(': ' || nullif(trim(p_note), ''), ''), to_char(v_end + 1, 'FMDD Mon YYYY')),
    '/landlord/subscription');
  perform public.admin_log('subscription.grant', 'landlord', p_landlord,
    format('Added %s days to %s''s subscription (now to %s)%s', p_days, coalesce(nullif(p.full_name, ''), p.email),
      to_char(v_end + 1, 'FMDD Mon YYYY'), coalesce(': ' || nullif(trim(p_note), ''), '')));
  return v_end + 1;
end $$;

create or replace function public.send_subscription_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  today date := public.kampala_today();
  n integer;
begin
  insert into public.staff_notifications (user_id, type, title, body, url)
  select p.id, 'subscription',
    case when d.ended then 'Subscription ended' else 'Subscription ending soon' end,
    case
      when d.ended then format('Your Renta UG subscription ended on %s. Your account is locked until you renew and Renta UG confirms the payment.',
        to_char(p.subscription_until + 1, 'FMDD Mon YYYY'))
      when d.left_days = 0 then 'Your Renta UG subscription ends today. Renew now to keep managing your properties without a break.'
      else format('Your Renta UG subscription ends in %s day%s, on %s. Renew any time: the new period is added on top.',
        d.left_days, case when d.left_days = 1 then '' else 's' end, to_char(p.subscription_until + 1, 'FMDD Mon YYYY'))
    end,
    '/landlord/subscription'
  from public.profiles p
  cross join lateral (select p.subscription_until + 1 - today as left_days, public.subscription_ends_at(p.subscription_until, p.subscription_clock) <= now() as ended) d
  where p.role = 'landlord' and p.active and not p.subscription_exempt and p.subscription_until is not null
    and (d.left_days in (7, 3, 1, 0) or (d.ended and d.left_days = -1))
    and not exists (
      select 1 from public.staff_notifications x
      where x.user_id = p.id and x.type = 'subscription' and x.title in ('Subscription ending soon', 'Subscription ended')
        and x.created_at > now() - interval '20 hours'
    );
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.send_subscription_reminders() from public, anon, authenticated;

-- ── Confirming rent ──
create or replace function public.confirm_cash_payment(p_id uuid, p_amount bigint default null) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.cash_payments;
  v_reviewer text;
  v_amount bigint;
  v_left bigint;
  v_take bigint;
  v_completed text[] := '{}';
  v_ahead int := 0;
  v_balance_after bigint;
  v_tenant record;
  v_rent bigint;
  v_period text;
  v_charge uuid;
  v_label text;
  v_paid_at timestamptz;
  v_old_end date;
  v_new_end date;
  v_debt int := 0;
  v_days int;
  v_day date;
  v_ends timestamptz;
  r record;
begin
  select * into c from public.cash_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment has already been %.', c.status; end if;
  v_reviewer := public.can_review_cash(c);

  v_amount := coalesce(p_amount, c.amount);
  if v_amount <= 0 then raise exception 'Enter an amount greater than zero.'; end if;
  -- Saved on the receipt and the rent month: "MTN Mobile Money", "Airtel Money" or "Cash"
  v_label := case when c.method = 'mobile_money'
    then case c.network when 'mtn' then 'MTN Mobile Money' when 'airtel' then 'Airtel Money' else 'Mobile money' end
    else 'Cash' end;
  v_paid_at := c.paid_on::timestamptz + interval '12 hours';

  select * into v_tenant from public.tenants where id = c.tenant_id;
  select rent into v_rent from public.properties where id = v_tenant.property_id;
  if v_amount > public.tenant_outstanding(c.tenant_id) then
    if v_tenant.property_id is null or coalesce(v_rent, 0) <= 0 then
      raise exception 'That is more than the unpaid rent of %, and there is no monthly rent to pay ahead.', public.ugx(public.tenant_outstanding(c.tenant_id));
    end if;
    if v_amount - public.tenant_outstanding(c.tenant_id) > v_rent * 24 then
      raise exception 'That pays more than 2 years ahead.';
    end if;
  end if;

  -- First payment. Sent by the tenant: their time starts the moment it is confirmed. Recorded by the landlord: on
  -- the day they chose. The time of day is kept by tenants_rent_clock (below).
  v_old_end := v_tenant.lease_end;
  v_day := case when v_old_end is null and c.submitted_role = 'tenant' then public.kampala_today() else c.paid_on end;
  v_ends := public.rent_ends_at(v_tenant.lease_end, v_tenant.rent_clock);
  if v_old_end is null and v_tenant.property_id is not null then
    update public.tenants set lease_start = v_day where id = c.tenant_id;
  end if;

  v_left := v_amount;

  -- 1. Unpaid rent, oldest first
  for r in
    select * from public.payments
    where tenant_id = c.tenant_id and status = 'pending'
    order by due_date, period
    for update
  loop
    exit when v_left <= 0;
    v_take := least(v_left, r.amount - r.amount_paid);
    v_left := v_left - v_take;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, note, received_at, recorded_by)
    values (r.id, c.tenant_id, c.landlord_id, v_take, v_label, c.note, v_paid_at, me);

    update public.payments
    set amount_paid = amount_paid + v_take,
        status = case when amount_paid + v_take >= amount then 'paid' else 'pending' end,
        paid_at = case when amount_paid + v_take >= amount then v_paid_at else paid_at end,
        method = v_label
    where id = r.id;

    if r.amount_paid + v_take >= r.amount then
      v_completed := v_completed || to_char(to_date(r.period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
  end loop;

  -- 2. Whatever is left pays the next months ahead
  while v_left > 0 loop
    v_period := public.next_rent_period(c.tenant_id);
    v_take := least(v_left, v_rent);

    insert into public.payments (landlord_id, tenant_id, property_id, period, amount, amount_paid, due_date, status, paid_at, method)
    values (
      c.landlord_id, c.tenant_id, v_tenant.property_id, v_period, v_rent, v_take,
      to_date(v_period || '-05', 'YYYY-MM-DD'),
      case when v_take >= v_rent then 'paid' else 'pending' end,
      case when v_take >= v_rent then v_paid_at end,
      v_label)
    returning id into v_charge;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, note, received_at, recorded_by)
    values (v_charge, c.tenant_id, c.landlord_id, v_take, v_label, c.note, v_paid_at, me);

    if v_take >= v_rent then
      v_completed := v_completed || to_char(to_date(v_period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
    v_left := v_left - v_take;
  end loop;

  update public.cash_payments
  set status = 'confirmed', confirmed_amount = v_amount, reviewed_by = me, reviewed_role = v_reviewer, reviewed_at = now()
  where id = c.id;

  v_balance_after := public.tenant_outstanding(c.tenant_id);
  select lease_end into v_new_end from public.tenants where id = c.tenant_id;
  -- Debt days: whole 24 hours since the exact end
  if v_ends is not null then
    v_debt := greatest(0, floor(extract(epoch from (
      case when c.paid_on >= public.kampala_today() then now()
           else (c.paid_on + coalesce(v_tenant.rent_clock, time '24:00')) at time zone 'Africa/Kampala' end - v_ends)) / 86400)::int);
  end if;
  if v_new_end is not null then
    v_days := v_new_end - greatest(v_day, coalesce(v_old_end, v_day));
    -- Whole months paid beyond the month running today (from the real rent cycle, not calendar months)
    if v_new_end is distinct from v_old_end then
      select (extract(year from a) * 12 + extract(month from a))::int into v_ahead
      from (select age(v_new_end, public.kampala_today()) as a) x;
      v_ahead := greatest(0, v_ahead);
    end if;
  end if;

  -- Tenant (also sent by SMS when SMS is switched on)
  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'payment', 'Payment confirmation',
    format('Your %s payment of %s made on %s has been successfully received and confirmed by %s%s.%s%s%s %s',
      case when c.method = 'mobile_money' then 'mobile money' else 'cash' end,
      public.ugx(v_amount),
      to_char(c.paid_on, 'FMDD Mon YYYY'),
      case when v_reviewer = 'superadmin' then 'Renta UG' else 'your landlord' end,
      case when v_amount <> c.amount then format(' (you reported %s)', public.ugx(c.amount)) else '' end,
      case when v_debt > 0 and v_new_end is distinct from v_old_end then format(' You paid %s day%s late: those debt days were taken from your new month.',
        v_debt, case when v_debt = 1 then '' else 's' end) else '' end,
      case when v_new_end is not null and v_new_end is distinct from v_old_end
        then format(' Your rent now runs to %s.', to_char(v_new_end, 'FMDD Mon YYYY')) else '' end,
      case when v_ahead > 0 then format(' That includes %s month%s paid ahead.', v_ahead, case when v_ahead = 1 then '' else 's' end) else '' end,
      case when v_balance_after = 0 then 'You have no outstanding balance. Thank you.'
           else format('Outstanding balance: %s.', public.ugx(v_balance_after)) end));

  return json_build_object(
    'applied', v_amount, 'balance_after', v_balance_after, 'completed', array_to_json(v_completed),
    'months_ahead', v_ahead, 'debt_days', v_debt, 'paid_to', v_new_end, 'days', v_days);
end $$;

-- ── Overdue reminder: from the first complete debt day ──
create or replace function public.send_overdue_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  today date := public.kampala_today();
  v_hour integer := extract(hour from now() at time zone 'Africa/Kampala');
  n integer;
begin
  if v_hour < 8 or v_hour >= 20 then return 0; end if;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  select t.landlord_id, t.id, 'rent_due', 'Rent reminder',
    case when o.amount > 0
      then format('%s for %s has been unpaid since %s. Please pay on the Payments page.',
             public.ugx(o.amount::bigint), p.name, to_char(o.since, 'FMDD Mon YYYY'))
      else format('Your rent month for %s ended on %s. You now have %s debt day%s: they will be taken from your next month, which still runs from %s. Please pay soon.',
             p.name, to_char(t.lease_end, 'FMDD Mon YYYY'), d.debt,
             case when d.debt = 1 then '' else 's' end, to_char(t.lease_end, 'FMDD Mon')) end
  from public.tenants t
  join public.properties p on p.id = t.property_id
  cross join lateral (
    select coalesce(sum(amount - amount_paid), 0) as amount, min(due_date) as since
    from public.payments where tenant_id = t.id and status = 'pending' and due_date < today
  ) o
  cross join lateral (
    select floor(extract(epoch from now() - public.rent_ends_at(t.lease_end, t.rent_clock)) / 86400)::int as debt
  ) d
  where t.property_id is not null
    and t.user_id is not null
    and (o.amount > 0 or d.debt >= 1)
    and not exists (
      select 1 from public.notifications x
      where x.tenant_id = t.id and x.type = 'rent_due' and x.created_at > now() - interval '71 hours'
    );
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.send_overdue_reminders() from public, anon, authenticated;

-- ────────────── 62_tenant_payment_details.sql ──────────────

-- 62 · a tenant's mobile money payment: the number and the registered name they paid from (safe to run again)
--
--  Renta UG has no payment provider: it cannot see mobile money. The tenant pays from their own phone, then submits
--  the number they paid from and the name registered to it. Both are TYPED BY THE TENANT and NOT CHECKED by anyone:
--  the landlord checks the money against their own MTN / Airtel messages before approving. Nothing is credited until
--  the landlord approves (confirm_cash_payment, as before).
--    cash_payments.payer_phone   the number the tenant says they paid from (international format)
--    cash_payments.payer_name    the name the tenant says is registered to it (not verified)

alter table public.cash_payments add column if not exists payer_phone text;
alter table public.cash_payments add column if not exists payer_name text;
comment on column public.cash_payments.payer_phone is 'Typed by the tenant, not verified';
comment on column public.cash_payments.payer_name is 'Typed by the tenant, not verified';

create or replace function public.submit_mobile_payment(
  p_amount bigint,
  p_network text,
  p_payer_phone text,
  p_payer_name text
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_digits text := regexp_replace(coalesce(p_payer_phone, ''), '\D', '', 'g');
  v_phone text;
  v_name text := upper(regexp_replace(trim(coalesce(p_payer_name, '')), '\s+', ' ', 'g'));
  v_id uuid;
begin
  if not exists (select 1 from public.profiles where id = auth.uid() and role = 'tenant') then
    raise exception 'Only tenants can submit a mobile money payment here.';
  end if;
  -- A Ugandan mobile number: 07XXXXXXXX, 7XXXXXXXX or 2567XXXXXXXX
  if v_digits ~ '^0?7\d{8}$' then v_phone := '+256' || right(v_digits, 9);
  elsif v_digits ~ '^2567\d{8}$' then v_phone := '+' || v_digits;
  else raise exception 'Enter the Ugandan mobile money number you paid from, for example 0772 123 456.';
  end if;
  if array_length(array_remove(string_to_array(v_name, ' '), ''), 1) is null
     or (select count(*) from unnest(string_to_array(v_name, ' ')) w where length(w) >= 2) < 2 then
    raise exception 'Enter the name registered to that number (at least two names).';
  end if;
  if length(v_name) > 80 then raise exception 'That name is too long.'; end if;

  v_id := public.submit_payment(
    null, p_amount, null,
    format('Sent from %s, registered to %s (given by the tenant, not checked)', v_phone, v_name),
    'mobile_money', p_network);
  update public.cash_payments set payer_phone = v_phone, payer_name = v_name where id = v_id;
  return v_id;
end $$;

revoke execute on function public.submit_mobile_payment(bigint, text, text, text) from public, anon;
grant execute on function public.submit_mobile_payment(bigint, text, text, text) to authenticated;

-- ────────────── 63_reverse_payment.sql ──────────────

-- 63 · reverse a payment · money paid with debt days pays those days first (safe to run again)
--
--  REVERSE A PAYMENT (the tenant's landlord, or the main admin). "A payment" is everything one confirmation saved:
--  its receipts, one per rent month it paid, all written together (same tenant, same moment, same date received),
--  and the cash / mobile money record it came from. Reversing it undoes exactly what it did:
--    • every rent month it paid has that money taken off again: amount_paid, status, paid_at and the days it gave
--      (the same rules as 52 and 55). A month ahead that this payment created, and nothing else paid, is removed.
--    • the tenant's rental time goes back by the days it gave. Their only payment → no paid time, as before it.
--    • the cash / mobile money record stays, marked 'reversed' (when, and by whom)
--    • the tenant gets a notification (and the landlord too, when the main admin did it)
--  Its receipts are deleted, so Transactions, totals and reports no longer count it. Browsers still cannot write
--  payments themselves (54); only this function can.
--
--  DEBT DAYS FIRST. A tenant whose paid time has run out has debt days. Money they pay covers those days first and
--  only the rest is added (52 already counts it so: the new time runs on from the old end). The confirmation now
--  says it plainly: "Your 9 debt days have been paid for first, so the remaining 21 days were added to your rental
--  time." The payment itself stays one payment of the amount paid.

-- ── A reversed payment keeps its record ──
alter table public.cash_payments add column if not exists reversed_at timestamptz;
alter table public.cash_payments add column if not exists reversed_by uuid references auth.users (id) on delete set null;
alter table public.cash_payments add column if not exists reversed_role text;
do $$
declare c record;
begin
  for c in
    select conname from pg_constraint
    where conrelid = 'public.cash_payments'::regclass and contype = 'c'
      and pg_get_constraintdef(oid) ~ '\mstatus\M' and pg_get_constraintdef(oid) !~ 'reversed'
  loop
    execute format('alter table public.cash_payments drop constraint %I', c.conname);
  end loop;
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.cash_payments'::regclass and contype = 'c' and pg_get_constraintdef(oid) ~ 'reversed'
  ) then
    alter table public.cash_payments add constraint cash_payments_status_check
      check (status in ('pending', 'confirmed', 'rejected', 'reversed'));
  end if;
end $$;

-- ── Reverse one payment. p_receipt_id: any one of its receipts ──
create or replace function public.reverse_payment(p_receipt_id uuid) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
  r0 public.payment_receipts%rowtype;
  t public.tenants%rowtype;
  rc public.payment_receipts%rowtype;
  p public.payments%rowtype;
  c public.cash_payments%rowtype;
  v_paid bigint;
  v_full boolean;
  v_mc boolean;
  v_old_days int;
  v_new_days int;
  v_back int := 0;
  v_total bigint := 0;
  v_periods text[] := '{}';
  v_removed int := 0;
  v_end date;
  v_method text;
  v_months text;
  v_day text;
begin
  select * into r0 from public.payment_receipts where id = p_receipt_id;
  if not found then
    raise exception 'This payment was not found. It may have been reversed already.';
  end if;
  if public.is_superadmin() then
    v_role := 'superadmin';
  elsif public.is_landlord() and r0.landlord_id = me then
    v_role := 'landlord';
  else
    raise exception 'This payment was not found. It may have been reversed already.';
  end if;

  select * into t from public.tenants where id = r0.tenant_id for update;
  v_end := t.lease_end;
  v_day := to_char((r0.received_at at time zone 'Africa/Kampala')::date, 'FMDD Mon YYYY');

  -- The cash / mobile money record it came from: confirmed in that same moment
  select * into c from public.cash_payments
  where tenant_id = r0.tenant_id and status = 'confirmed' and reviewed_at = r0.created_at
  order by created_at
  limit 1
  for update;

  -- Every receipt of this payment (one per rent month it paid): each month goes back to what it was without it
  for rc in
    select * from public.payment_receipts
    where tenant_id = r0.tenant_id and created_at = r0.created_at and received_at = r0.received_at
    order by id
    for update
  loop
    select * into p from public.payments where id = rc.payment_id for update;
    v_total := v_total + rc.amount;
    v_periods := v_periods || p.period;

    -- Days the month gave with this money, and without it (the same rules as 52 and 55)
    v_old_days := case when p.month_credited then 30 else coalesce(p.credited_days, 0) end;
    v_paid := greatest(0, p.amount_paid - rc.amount);
    v_full := p.amount > 0 and v_paid >= p.amount;
    if v_full then
      v_new_days := 30; v_mc := true;
    elsif p.month_credited and p.amount > 0 and p.amount_paid < p.amount and v_paid * 10 >= p.amount * 6 then
      v_new_days := 30; v_mc := true; -- counted under the old 60% rule and never paid in full: it keeps its month
    elsif p.amount > 0 then
      v_new_days := floor(v_paid::numeric * 30 / p.amount)::int; v_mc := false;
    else
      v_new_days := v_old_days; v_mc := p.month_credited;
    end if;
    v_back := v_back + greatest(0, v_old_days - v_new_days);

    delete from public.payment_receipts where id = rc.id;

    if v_paid = 0
       and not exists (select 1 from public.payment_receipts where payment_id = p.id)
       and (p.created_at = rc.created_at
            or exists (select 1 from public.cash_payments x
                       where x.tenant_id = p.tenant_id and x.status = 'reversed' and x.reviewed_at = p.created_at)) then
      -- A month that this payment created (or one reversed before it), and nothing else pays: it goes with it.
      -- Months are only ever created by payments (28, 41, 61); older unpaid months are kept.
      delete from public.payments where id = p.id;
      v_removed := v_removed + 1;
    else
      v_method := null;
      select method into v_method from public.payment_receipts
      where payment_id = p.id order by received_at desc, created_at desc limit 1;
      -- The days are set in the same update, so the rental-time trigger (52) has nothing to add
      update public.payments
      set amount_paid = v_paid,
          status = case when v_full then 'paid' else 'pending' end,
          credited_days = case when v_mc then p.credited_days else v_new_days end,
          month_credited = v_mc,
          paid_at = case when v_full then (select max(received_at) from public.payment_receipts where payment_id = p.id) else null end,
          method = coalesce(v_method, p.method)
      where id = p.id;
    end if;
  end loop;

  -- Rental time goes back by the days this payment gave
  if t.property_id is not null and t.lease_end is not null and v_back > 0 then
    v_end := t.lease_end - v_back;
    if not exists (select 1 from public.payment_receipts where tenant_id = t.id)
       and (t.lease_start is null or v_end <= t.lease_start) then
      v_end := null; -- it was their only payment: no paid time, as before it
    elsif t.lease_start is not null and v_end < t.lease_start then
      v_end := t.lease_start;
    end if;
    update public.tenants set lease_end = v_end where id = t.id;
  end if;

  -- The cash / mobile money record stays, marked reversed
  if c.id is not null then
    update public.cash_payments
    set status = 'reversed', reversed_at = now(), reversed_by = me, reversed_role = v_role
    where id = c.id;
  end if;

  select string_agg(to_char(to_date(x || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY'), ', ' order by x)
  into v_months from unnest(v_periods) x;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (r0.landlord_id, r0.tenant_id, 'payment', 'Payment reversed',
    format('Your payment of %s made on %s has been reversed by %s. It no longer pays the rent of %s.%s',
      public.ugx(v_total),
      v_day,
      case when v_role = 'superadmin' then 'Renta UG' else 'your landlord' end,
      v_months,
      case
        when t.property_id is null or t.lease_end is null or v_back = 0 then ''
        when v_end is null then ' You have no paid rental time now.'
        else format(' Your rent now runs to %s.', to_char(v_end, 'FMDD Mon YYYY'))
      end));

  -- The main admin did it: the landlord is told, and it is in the activity log
  if v_role = 'superadmin' then
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (r0.landlord_id, 'payment', 'Payment reversed',
      format('Renta UG reversed a payment of %s from %s, made on %s.', public.ugx(v_total), t.full_name, v_day),
      '/landlord/payments');
    perform public.admin_log('reverse_payment', 'payment', r0.id, format('Reversed a payment of %s from %s', public.ugx(v_total), t.full_name));
  end if;

  return json_build_object(
    'reversed', v_total,
    'months', (select coalesce(json_agg(x order by x), '[]'::json) from unnest(v_periods) x),
    'removed_months', v_removed,
    'days_back', v_back,
    'paid_to', v_end,
    'cash_payment', c.id);
end $$;

revoke execute on function public.reverse_payment(uuid) from public, anon;
grant execute on function public.reverse_payment(uuid) to authenticated;

-- ── Confirming rent (as in 61). The tenant is told which debt days were paid and how many days were added ──
create or replace function public.confirm_cash_payment(p_id uuid, p_amount bigint default null) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.cash_payments;
  v_reviewer text;
  v_amount bigint;
  v_left bigint;
  v_take bigint;
  v_completed text[] := '{}';
  v_ahead int := 0;
  v_balance_after bigint;
  v_tenant record;
  v_rent bigint;
  v_period text;
  v_charge uuid;
  v_label text;
  v_paid_at timestamptz;
  v_old_end date;
  v_new_end date;
  v_debt int := 0;
  v_given int := 0;
  v_added int := 0;
  v_days int;
  v_day date;
  v_ends timestamptz;
  r record;
begin
  select * into c from public.cash_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment has already been %.', c.status; end if;
  v_reviewer := public.can_review_cash(c);

  v_amount := coalesce(p_amount, c.amount);
  if v_amount <= 0 then raise exception 'Enter an amount greater than zero.'; end if;
  -- Saved on the receipt and the rent month: "MTN Mobile Money", "Airtel Money" or "Cash"
  v_label := case when c.method = 'mobile_money'
    then case c.network when 'mtn' then 'MTN Mobile Money' when 'airtel' then 'Airtel Money' else 'Mobile money' end
    else 'Cash' end;
  v_paid_at := c.paid_on::timestamptz + interval '12 hours';

  select * into v_tenant from public.tenants where id = c.tenant_id;
  select rent into v_rent from public.properties where id = v_tenant.property_id;
  if v_amount > public.tenant_outstanding(c.tenant_id) then
    if v_tenant.property_id is null or coalesce(v_rent, 0) <= 0 then
      raise exception 'That is more than the unpaid rent of %, and there is no monthly rent to pay ahead.', public.ugx(public.tenant_outstanding(c.tenant_id));
    end if;
    if v_amount - public.tenant_outstanding(c.tenant_id) > v_rent * 24 then
      raise exception 'That pays more than 2 years ahead.';
    end if;
  end if;

  -- First payment. Sent by the tenant: their time starts the moment it is confirmed. Recorded by the landlord: on
  -- the day they chose. The time of day is kept by tenants_rent_clock (61).
  v_old_end := v_tenant.lease_end;
  v_day := case when v_old_end is null and c.submitted_role = 'tenant' then public.kampala_today() else c.paid_on end;
  v_ends := public.rent_ends_at(v_tenant.lease_end, v_tenant.rent_clock);
  if v_old_end is null and v_tenant.property_id is not null then
    update public.tenants set lease_start = v_day where id = c.tenant_id;
  end if;

  v_left := v_amount;

  -- 1. Unpaid rent, oldest first
  for r in
    select * from public.payments
    where tenant_id = c.tenant_id and status = 'pending'
    order by due_date, period
    for update
  loop
    exit when v_left <= 0;
    v_take := least(v_left, r.amount - r.amount_paid);
    v_left := v_left - v_take;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, note, received_at, recorded_by)
    values (r.id, c.tenant_id, c.landlord_id, v_take, v_label, c.note, v_paid_at, me);

    update public.payments
    set amount_paid = amount_paid + v_take,
        status = case when amount_paid + v_take >= amount then 'paid' else 'pending' end,
        paid_at = case when amount_paid + v_take >= amount then v_paid_at else paid_at end,
        method = v_label
    where id = r.id;

    if r.amount_paid + v_take >= r.amount then
      v_completed := v_completed || to_char(to_date(r.period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
  end loop;

  -- 2. Whatever is left pays the next months ahead
  while v_left > 0 loop
    v_period := public.next_rent_period(c.tenant_id);
    v_take := least(v_left, v_rent);

    insert into public.payments (landlord_id, tenant_id, property_id, period, amount, amount_paid, due_date, status, paid_at, method)
    values (
      c.landlord_id, c.tenant_id, v_tenant.property_id, v_period, v_rent, v_take,
      to_date(v_period || '-05', 'YYYY-MM-DD'),
      case when v_take >= v_rent then 'paid' else 'pending' end,
      case when v_take >= v_rent then v_paid_at end,
      v_label)
    returning id into v_charge;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, note, received_at, recorded_by)
    values (v_charge, c.tenant_id, c.landlord_id, v_take, v_label, c.note, v_paid_at, me);

    if v_take >= v_rent then
      v_completed := v_completed || to_char(to_date(v_period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
    v_left := v_left - v_take;
  end loop;

  update public.cash_payments
  set status = 'confirmed', confirmed_amount = v_amount, reviewed_by = me, reviewed_role = v_reviewer, reviewed_at = now()
  where id = c.id;

  v_balance_after := public.tenant_outstanding(c.tenant_id);
  select lease_end into v_new_end from public.tenants where id = c.tenant_id;
  -- Debt days: whole 24 hours since the exact end
  if v_ends is not null then
    v_debt := greatest(0, floor(extract(epoch from (
      case when c.paid_on >= public.kampala_today() then now()
           else (c.paid_on + coalesce(v_tenant.rent_clock, time '24:00')) at time zone 'Africa/Kampala' end - v_ends)) / 86400)::int);
  end if;
  -- Every day this payment gave runs on from the old end: the debt days first, then what is left is added
  if v_old_end is not null and v_new_end is not null then
    v_given := v_new_end - v_old_end;
    v_added := greatest(0, v_given - v_debt);
  end if;
  if v_new_end is not null then
    v_days := v_new_end - greatest(v_day, coalesce(v_old_end, v_day));
    -- Whole months paid beyond the month running today (from the real rent cycle, not calendar months)
    if v_new_end is distinct from v_old_end then
      select (extract(year from a) * 12 + extract(month from a))::int into v_ahead
      from (select age(v_new_end, public.kampala_today()) as a) x;
      v_ahead := greatest(0, v_ahead);
    end if;
  end if;

  -- Tenant (also sent by SMS when SMS is switched on)
  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'payment', 'Payment confirmation',
    format('Your %s payment of %s made on %s has been successfully received and confirmed by %s%s.%s%s%s %s',
      case when c.method = 'mobile_money' then 'mobile money' else 'cash' end,
      public.ugx(v_amount),
      to_char(c.paid_on, 'FMDD Mon YYYY'),
      case when v_reviewer = 'superadmin' then 'Renta UG' else 'your landlord' end,
      case when v_amount <> c.amount then format(' (you reported %s)', public.ugx(c.amount)) else '' end,
      case when v_debt > 0 and v_new_end is distinct from v_old_end then
        case when v_given >= v_debt then
          format(' Your %s debt day%s %s been paid for first, so %s.',
            v_debt, case when v_debt = 1 then '' else 's' end, case when v_debt = 1 then 'has' else 'have' end,
            case when v_added = 0 then 'no more days were added to your rental time'
                 else format('the remaining %s day%s %s added to your rental time',
                   v_added, case when v_added = 1 then '' else 's' end, case when v_added = 1 then 'was' else 'were' end) end)
        else format(' It paid %s of your %s debt days, so you are still %s day%s behind.',
          v_given, v_debt, v_debt - v_given, case when v_debt - v_given = 1 then '' else 's' end)
        end
      else '' end,
      case when v_new_end is not null and v_new_end is distinct from v_old_end
        then format(' Your rent now runs to %s.', to_char(v_new_end, 'FMDD Mon YYYY')) else '' end,
      case when v_ahead > 0 then format(' That includes %s month%s paid ahead.', v_ahead, case when v_ahead = 1 then '' else 's' end) else '' end,
      case when v_balance_after = 0 then 'You have no outstanding balance. Thank you.'
           else format('Outstanding balance: %s.', public.ugx(v_balance_after)) end));

  return json_build_object(
    'applied', v_amount, 'balance_after', v_balance_after, 'completed', array_to_json(v_completed),
    'months_ahead', v_ahead, 'debt_days', v_debt, 'days_given', v_given, 'days_added', v_added,
    'paid_to', v_new_end, 'days', v_days);
end $$;

-- ────────────── 64_remove_app_access.sql ──────────────

-- 64 · a landlord takes back a tenant's app access (safe to run again; no data is deleted)
--
--  The tenant goes back to being a tenant without a smartphone, managed by their landlord: their login is unlinked
--  from the tenant record (managed_by_landlord = true, user_id = null). Rent, payments and notices all stay. Their
--  login itself is kept, so the landlord can give app access again later.

create or replace function public.remove_app_access(p_tenant_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  t public.tenants%rowtype;
begin
  if not public.is_landlord() then
    raise exception 'Only landlords can do this.';
  end if;
  select * into t from public.tenants where id = p_tenant_id and landlord_id = auth.uid() for update;
  if not found then raise exception 'Tenant not found.'; end if;
  if t.property_id is null then raise exception 'This tenant no longer rents from you.'; end if;
  update public.tenants set user_id = null, managed_by_landlord = true where id = t.id;
end $$;

revoke execute on function public.remove_app_access(uuid) from public, anon;
grant execute on function public.remove_app_access(uuid) to authenticated;

-- ────────────── 65_refs_issues_agreements_photos_sms.sql ──────────────

-- 65 · "report a problem" on a payment + tenancy agreements (with expiry reminders) + house photos + SMS delivery
--      marks. Safe to run again; no data is deleted.
--
--  1. Tenants submit mobile money without a transaction ID (the 4-value submit_mobile_payment stays).
--  2. payment_issues: a tenant reports that a payment record is wrong; the landlord answers and closes it.
--  3. tenant_agreements + private storage bucket "agreements": the landlord uploads the signed agreement
--     (PDF or photo). The tenant can open their own. Reminders go out 30, 7 and 1 day(s) before it ends, and on
--     the day (agreement_reminders(), run by the server every minute: each reminder is sent once).
--  4. properties.photo_path + private storage bucket "property-photos" (the landlord's own folder only).
--  5. notifications.sms_sent_at / sms_status: each tenant notice is texted at most once (server/sms.js).

-- ── 1. No transaction ID: the tenant submits without typing one (the landlord checks their own messages) ──
-- (An earlier draft of this file asked for it; anything it made is taken away again.)
drop function if exists public.submit_mobile_payment(bigint, text, text, text, text);
drop function if exists public.txn_ref_taken(text, text);
drop function if exists public.clean_txn_ref(text);
drop index if exists public.cash_payments_txn_ref_key;

-- The registered name is no longer asked: only the number the tenant paid from (the name is kept when given)
create or replace function public.submit_mobile_payment(
  p_amount bigint,
  p_network text,
  p_payer_phone text,
  p_payer_name text
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_digits text := regexp_replace(coalesce(p_payer_phone, ''), '\D', '', 'g');
  v_phone text;
  v_name text := nullif(left(upper(regexp_replace(trim(coalesce(p_payer_name, '')), '\s+', ' ', 'g')), 80), '');
  v_id uuid;
begin
  if not exists (select 1 from public.profiles where id = auth.uid() and role = 'tenant') then
    raise exception 'Only tenants can submit a mobile money payment here.';
  end if;
  if v_digits ~ '^0?7\d{8}$' then v_phone := '+256' || right(v_digits, 9);
  elsif v_digits ~ '^2567\d{8}$' then v_phone := '+' || v_digits;
  else raise exception 'Enter the Ugandan mobile money number you paid from, for example 0772 123 456.';
  end if;

  v_id := public.submit_payment(
    null, p_amount, null,
    format('Sent from %s%s (given by the tenant, not checked)', v_phone, coalesce(', registered to ' || v_name, '')),
    'mobile_money', p_network);
  update public.cash_payments set payer_phone = v_phone, payer_name = v_name where id = v_id;
  return v_id;
end $$;
revoke execute on function public.submit_mobile_payment(bigint, text, text, text) from public, anon;
grant execute on function public.submit_mobile_payment(bigint, text, text, text) to authenticated;

-- ── 2. Report a problem with a payment ──
create table if not exists public.payment_issues (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  landlord_id uuid not null references auth.users (id) on delete cascade,
  receipt_id uuid references public.payment_receipts (id) on delete set null,
  cash_payment_id uuid references public.cash_payments (id) on delete set null,
  about text not null,                       -- what the payment was, at the time ("USh 300,000 · 4 Dec 2026 · MTN")
  message text not null check (length(message) between 5 and 1000),
  status text not null default 'open' check (status in ('open', 'resolved')),
  reply text,
  resolved_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists payment_issues_landlord_idx on public.payment_issues (landlord_id, status);
create index if not exists payment_issues_tenant_idx on public.payment_issues (tenant_id);
alter table public.payment_issues enable row level security;

drop policy if exists "issues tenant read" on public.payment_issues;
drop policy if exists "issues landlord read" on public.payment_issues;
drop policy if exists "issues admin read" on public.payment_issues;
create policy "issues tenant read" on public.payment_issues for select to authenticated using (tenant_id = public.my_tenant_id());
create policy "issues landlord read" on public.payment_issues for select to authenticated using (landlord_id = auth.uid());
create policy "issues admin read" on public.payment_issues for select to authenticated using (public.is_superadmin());
revoke all on public.payment_issues from anon;
grant select on public.payment_issues to authenticated; -- changes only through the two functions below
grant all on public.payment_issues to service_role;

do $$ begin
  alter publication supabase_realtime add table public.payment_issues;
exception when duplicate_object then null; end $$;

-- Tenant: report a problem with one of their payments (a receipt, or a submission)
create or replace function public.report_payment_issue(p_receipt_id uuid, p_cash_payment_id uuid, p_message text)
returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_tenant public.tenants%rowtype;
  v_about text;
  v_msg text := trim(coalesce(p_message, ''));
  v_id uuid;
begin
  select * into v_tenant from public.tenants where id = public.my_tenant_id();
  if v_tenant.id is null then raise exception 'Only tenants can report a payment problem.'; end if;
  if length(v_msg) < 5 then raise exception 'Say what is wrong (at least a few words).'; end if;
  if length(v_msg) > 1000 then raise exception 'Keep it under 1,000 characters.'; end if;

  if p_receipt_id is not null then
    select format('USh %s · %s · %s', to_char(r.amount, 'FM999,999,999,999'), to_char(r.received_at at time zone 'Africa/Kampala', 'DD Mon YYYY'), r.method)
      into v_about from public.payment_receipts r where r.id = p_receipt_id and r.tenant_id = v_tenant.id;
  elsif p_cash_payment_id is not null then
    select format('USh %s · %s · %s (%s)', to_char(c.amount, 'FM999,999,999,999'), to_char(c.paid_on, 'DD Mon YYYY'),
                  case c.method when 'mobile_money' then upper(coalesce(c.network, 'mobile money')) else 'Cash' end, c.status)
      into v_about from public.cash_payments c where c.id = p_cash_payment_id and c.tenant_id = v_tenant.id;
  end if;
  if v_about is null then raise exception 'That payment was not found on your account.'; end if;

  if exists (select 1 from public.payment_issues where tenant_id = v_tenant.id and status = 'open'
             and (receipt_id = p_receipt_id or cash_payment_id = p_cash_payment_id)) then
    raise exception 'You already reported this payment. Your landlord will answer it.';
  end if;

  insert into public.payment_issues (tenant_id, landlord_id, receipt_id, cash_payment_id, about, message)
  values (v_tenant.id, v_tenant.landlord_id, p_receipt_id, p_cash_payment_id, v_about, v_msg)
  returning id into v_id;

  insert into public.staff_notifications (user_id, type, title, body, url)
  values (v_tenant.landlord_id, 'payment', format('%s reported a payment problem', v_tenant.full_name),
          format('%s: "%s"', v_about, left(v_msg, 160)), '/landlord/payments?issues=1');
  return v_id;
end $$;
revoke execute on function public.report_payment_issue(uuid, uuid, text) from public, anon;
grant execute on function public.report_payment_issue(uuid, uuid, text) to authenticated;

-- Landlord: answer and close a reported problem. The tenant is told.
create or replace function public.resolve_payment_issue(p_id uuid, p_reply text)
returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  i public.payment_issues%rowtype;
  v_reply text := trim(coalesce(p_reply, ''));
begin
  select * into i from public.payment_issues where id = p_id and landlord_id = auth.uid() for update;
  if i.id is null then raise exception 'That report was not found.'; end if;
  if i.status = 'resolved' then raise exception 'This report is already closed.'; end if;
  if length(v_reply) < 2 then raise exception 'Write a short answer for your tenant.'; end if;
  if length(v_reply) > 1000 then raise exception 'Keep the answer under 1,000 characters.'; end if;

  update public.payment_issues set status = 'resolved', reply = v_reply, resolved_at = now() where id = p_id;
  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (i.landlord_id, i.tenant_id, 'payment', 'Payment problem answered',
          format('About %s: %s', i.about, v_reply));
end $$;
revoke execute on function public.resolve_payment_issue(uuid, text) from public, anon;
grant execute on function public.resolve_payment_issue(uuid, text) to authenticated;

-- ── 3. Tenancy agreements ──
create table if not exists public.tenant_agreements (
  id uuid primary key default gen_random_uuid(),
  landlord_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  file_path text not null unique,            -- in the "agreements" bucket: <landlord id>/<tenant id>/<file>
  file_name text not null,
  starts_on date,
  ends_on date,
  reminders_sent text[] not null default '{}', -- '30', '7', '1', '0' once sent
  created_at timestamptz not null default now(),
  check (ends_on is null or starts_on is null or ends_on >= starts_on)
);
create index if not exists tenant_agreements_tenant_idx on public.tenant_agreements (tenant_id);
create index if not exists tenant_agreements_ends_idx on public.tenant_agreements (ends_on) where ends_on is not null;
alter table public.tenant_agreements enable row level security;

drop policy if exists "agreements landlord" on public.tenant_agreements;
drop policy if exists "agreements tenant read" on public.tenant_agreements;
create policy "agreements landlord" on public.tenant_agreements for all to authenticated
  using (public.is_landlord() and landlord_id = auth.uid())
  with check (public.is_landlord() and landlord_id = auth.uid()
              and exists (select 1 from public.tenants t where t.id = tenant_id and t.landlord_id = auth.uid())
              and file_path like auth.uid()::text || '/%');
create policy "agreements tenant read" on public.tenant_agreements for select to authenticated
  using (tenant_id = public.my_tenant_id());
revoke all on public.tenant_agreements from anon;
grant select, insert, update, delete on public.tenant_agreements to authenticated;
grant all on public.tenant_agreements to service_role;

do $$ begin
  alter publication supabase_realtime add table public.tenant_agreements;
exception when duplicate_object then null; end $$;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('agreements', 'agreements', false, 10485760, array['application/pdf', 'image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "agreements files landlord" on storage.objects;
drop policy if exists "agreements files tenant read" on storage.objects;
create policy "agreements files landlord" on storage.objects for all to authenticated
  using (bucket_id = 'agreements' and public.is_landlord() and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'agreements' and public.is_landlord() and (storage.foldername(name))[1] = auth.uid()::text);
create policy "agreements files tenant read" on storage.objects for select to authenticated
  using (bucket_id = 'agreements' and name in (select a.file_path from public.tenant_agreements a where a.tenant_id = public.my_tenant_id()));

-- Expiry reminders: 30, 7 and 1 day(s) before the end, and on the day. Each one once. Run by the server
-- (service role) every minute; returns how many were sent.
create or replace function public.agreement_reminders() returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  a record;
  v_left int;
  v_key text;
  v_n int := 0;
  v_today date := (now() at time zone 'Africa/Kampala')::date;
begin
  for a in
    select g.*, t.full_name as tenant_name
    from public.tenant_agreements g join public.tenants t on t.id = g.tenant_id
    where g.ends_on is not null and g.ends_on between v_today and v_today + 30
  loop
    v_left := a.ends_on - v_today;
    v_key := case when v_left = 0 then '0' when v_left <= 1 then '1' when v_left <= 7 then '7' else '30' end;
    continue when v_key = any (a.reminders_sent);
    update public.tenant_agreements set reminders_sent = array(select distinct unnest(reminders_sent || v_key)) where id = a.id;
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (a.landlord_id, 'reminder',
            case when v_left = 0 then format('%s''s agreement ends today', a.tenant_name)
                 else format('%s''s agreement ends in %s day%s', a.tenant_name, v_left, case when v_left = 1 then '' else 's' end) end,
            format('The tenancy agreement ends on %s. Renew it or plan the move-out.', to_char(a.ends_on, 'DD Mon YYYY')),
            '/landlord/tenants/' || a.tenant_id);
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (a.landlord_id, a.tenant_id, 'reminder', 'Tenancy agreement',
            case when v_left = 0 then 'Your tenancy agreement ends today. Talk to your landlord about renewing it.'
                 else format('Your tenancy agreement ends on %s (in %s day%s). Talk to your landlord about renewing it.',
                             to_char(a.ends_on, 'DD Mon YYYY'), v_left, case when v_left = 1 then '' else 's' end) end);
    v_n := v_n + 1;
  end loop;
  return v_n;
end $$;
revoke execute on function public.agreement_reminders() from public, anon, authenticated;
grant execute on function public.agreement_reminders() to service_role;

-- ── 4. House photos ──
alter table public.properties add column if not exists photo_path text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('property-photos', 'property-photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "property photos landlord" on storage.objects;
create policy "property photos landlord" on storage.objects for all to authenticated
  using (bucket_id = 'property-photos' and public.is_landlord() and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'property-photos' and public.is_landlord() and (storage.foldername(name))[1] = auth.uid()::text);
-- A tenant can see the photo of the house they live in
drop policy if exists "property photos tenant read" on storage.objects;
create policy "property photos tenant read" on storage.objects for select to authenticated
  using (bucket_id = 'property-photos' and name in (
    select p.photo_path from public.properties p join public.tenants t on t.property_id = p.id
    where t.id = public.my_tenant_id() and p.photo_path is not null));

-- ── 5. SMS delivery marks ──
alter table public.notifications add column if not exists sms_sent_at timestamptz;
alter table public.notifications add column if not exists sms_status text;

-- ────────────── 66_cancel_payment_request.sql ──────────────

-- 66 · a tenant cancels a payment request they submitted (safe to run again; no data is deleted)
--
--  While the landlord has not confirmed or rejected it yet, the tenant can cancel their own request. It stays in the
--  records as 'cancelled' (nothing was credited, so nothing is undone), the landlord is told, and their "to confirm"
--  list no longer shows it. Once confirmed or rejected it can no longer be cancelled.

alter table public.cash_payments drop constraint if exists cash_payments_status_check;
alter table public.cash_payments add constraint cash_payments_status_check
  check (status in ('pending', 'confirmed', 'rejected', 'reversed', 'cancelled'));

create or replace function public.cancel_payment_request(p_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  c public.cash_payments%rowtype;
  v_name text;
begin
  select * into c from public.cash_payments
  where id = p_id and tenant_id = public.my_tenant_id() and submitted_role = 'tenant'
  for update;
  if not found then raise exception 'That payment request was not found.'; end if;
  if c.status <> 'pending' then
    raise exception 'This payment is already %, so it can no longer be cancelled.', c.status;
  end if;

  update public.cash_payments set status = 'cancelled', reviewed_at = now() where id = c.id;

  select full_name into v_name from public.tenants where id = c.tenant_id;
  insert into public.staff_notifications (user_id, type, title, body, url)
  values (c.landlord_id, 'cash', 'Payment request cancelled',
    format('%s cancelled their %s payment request of %s. There is nothing to confirm.',
      coalesce(v_name, 'A tenant'), case when c.method = 'mobile_money' then 'mobile money' else 'cash' end, public.ugx(c.amount)),
    '/landlord/payments');
end $$;

revoke execute on function public.cancel_payment_request(uuid) from public, anon;
grant execute on function public.cancel_payment_request(uuid) to authenticated;

-- ────────────── 67_notification_timing.sql ──────────────

-- 67 · notifications at the right time, with the right words (safe to run again; no data is deleted)
--
--  1. Payment request sent (tenant): says it was SENT to the landlord, not "received" (nobody has checked the money
--     yet). Cash requests now get the same note (before: nothing).
--  2. Payment request cancelled: the tenant's own inbox records it too (not texted: they did it themselves).
--  3. Rent reminders (overdue / debt days) and "rental time ending" reminders wait while the tenant has a payment
--     request waiting for their landlord: they have paid, the landlord just has not confirmed yet.
--  4. "Your rental time ends today" is only sent while it has not ended yet (the daily job runs at 09:00; a rent
--     clock earlier in the morning has already passed by then, and the overdue reminder covers it).
--  5. Tenancy agreement reminders: daytime only (08:00–20:00 Kampala), and not for tenants who have moved out.
--  6. NEW: a landlord with payment requests waiting more than 24 hours is reminded once a day (daytime).

-- ── 1. Submit a payment: the tenant is told it was sent ──
create or replace function public.submit_payment(
  p_tenant_id uuid,
  p_amount bigint,
  p_paid_on date default null,
  p_note text default null,
  p_method text default 'cash',
  p_network text default null
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
  v_tenant record;
  v_house text;
  v_rent bigint;
  v_outstanding bigint;
  v_pending bigint;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_method text := coalesce(nullif(p_method, ''), 'cash');
  v_network text := nullif(lower(p_network), '');
  v_net_label text;
  v_note text := nullif(trim(p_note), '');
  v_id uuid;
begin
  if v_method not in ('cash', 'mobile_money') then raise exception 'Choose cash or mobile money.'; end if;
  if v_method = 'mobile_money' and v_network is not null and v_network not in ('mtn', 'airtel') then
    raise exception 'Choose MTN or Airtel.';
  end if;
  v_net_label := case v_network when 'mtn' then 'MTN' when 'airtel' then 'Airtel' end;

  select role into v_role from public.profiles where id = me;
  if v_role = 'tenant' then
    select * into v_tenant from public.tenants where id = coalesce(p_tenant_id, public.my_tenant_id()) and user_id = me;
    if not found or v_tenant.property_id is null then raise exception 'You are not connected to a house.'; end if;
    if (select count(*) from public.cash_payments where tenant_id = v_tenant.id and status = 'pending') >= 3 then
      raise exception 'You already have payments waiting for your landlord. Wait for them to be checked first.';
    end if;
    if v_method = 'mobile_money' and not exists (
      select 1 from public.landlord_pay_accounts where landlord_id = v_tenant.landlord_id and network = v_network
    ) then
      raise exception 'Your landlord has not added a number for this network.';
    end if;
    if v_method = 'mobile_money' and coalesce(length(v_note), 0) < 5 then
      raise exception 'Enter the full names registered on the line you paid from.';
    end if;
  elsif public.is_landlord() then
    select * into v_tenant from public.tenants where id = p_tenant_id and landlord_id = me;
    if not found then raise exception 'Tenant not found.'; end if;
    if v_tenant.property_id is null then raise exception 'This tenant no longer rents from you.'; end if;
    v_role := 'landlord';
  else
    raise exception 'Only tenants and landlords can record payments.';
  end if;

  if p_amount is null or p_amount <= 0 then raise exception 'Enter an amount greater than zero.'; end if;
  if v_paid_on > public.kampala_today() then raise exception 'The payment date cannot be in the future.'; end if;
  if v_paid_on < public.kampala_today() - 366 then raise exception 'The payment date is more than a year ago.'; end if;

  select name, rent into v_house, v_rent from public.properties where id = v_tenant.property_id;
  v_outstanding := public.tenant_outstanding(v_tenant.id);
  select coalesce(sum(amount), 0) into v_pending from public.cash_payments where tenant_id = v_tenant.id and status = 'pending';

  if p_amount + v_pending > v_outstanding then
    if coalesce(v_rent, 0) <= 0 then
      raise exception 'This house has no monthly rent set, so money beyond what is owed cannot be recorded.';
    end if;
    if p_amount + v_pending - v_outstanding > v_rent * 24 then
      raise exception '%', format('That pays more than 2 years ahead (rent is %s a month).', public.ugx(v_rent));
    end if;
  end if;

  insert into public.cash_payments (tenant_id, landlord_id, amount, paid_on, note, submitted_by, submitted_role, method, network)
  values (v_tenant.id, v_tenant.landlord_id, p_amount, v_paid_on, v_note, me, v_role, v_method, v_network)
  returning id into v_id;

  if v_role = 'tenant' then
    if v_method = 'mobile_money' then
      insert into public.staff_notifications (user_id, type, title, body, url)
      values (v_tenant.landlord_id, 'cash', 'Mobile money to confirm',
        format('%s says they sent you %s on %s%s. %s. Check your phone, then confirm it.',
          v_tenant.full_name, public.ugx(p_amount), coalesce(v_net_label, 'mobile money'),
          coalesce(' (' || v_house || ')', ''), coalesce(v_note, 'No sender details given')),
        '/landlord/payments');
    else
      insert into public.staff_notifications (user_id, type, title, body, url)
      values (v_tenant.landlord_id, 'cash', 'Cash payment to confirm',
        format('%s says they paid you %s in cash on %s%s. Please confirm the amount you received.',
          v_tenant.full_name, public.ugx(p_amount), to_char(v_paid_on, 'FMDD Mon YYYY'), coalesce(' for ' || v_house, '')),
        '/landlord/payments');
    end if;
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (v_tenant.landlord_id, v_tenant.id, 'payment', 'Payment request sent',
      format('Your %s payment of %s was sent to your landlord for confirmation. It is added to your rent as soon as they confirm it.',
        case when v_method = 'mobile_money' then coalesce(v_net_label, 'mobile money') else 'cash' end, public.ugx(p_amount)));
  else
    perform public.confirm_cash_payment(v_id, null); -- the landlord received it: it counts now
  end if;

  return v_id;
end $$;
revoke execute on function public.submit_payment(uuid, bigint, date, text, text, text) from public, anon;
grant execute on function public.submit_payment(uuid, bigint, date, text, text, text) to authenticated;

-- ── 2. Cancel a payment request: the tenant's inbox records it too ──
create or replace function public.cancel_payment_request(p_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  c public.cash_payments%rowtype;
  v_name text;
  v_kind text;
begin
  select * into c from public.cash_payments
  where id = p_id and tenant_id = public.my_tenant_id() and submitted_role = 'tenant'
  for update;
  if not found then raise exception 'That payment request was not found.'; end if;
  if c.status <> 'pending' then
    raise exception 'This payment is already %, so it can no longer be cancelled.', c.status;
  end if;

  update public.cash_payments set status = 'cancelled', reviewed_at = now() where id = c.id;

  v_kind := case when c.method = 'mobile_money' then 'mobile money' else 'cash' end;
  select full_name into v_name from public.tenants where id = c.tenant_id;
  insert into public.staff_notifications (user_id, type, title, body, url)
  values (c.landlord_id, 'cash', 'Payment request cancelled',
    format('%s cancelled their %s payment request of %s. There is nothing to confirm.',
      coalesce(v_name, 'A tenant'), v_kind, public.ugx(c.amount)),
    '/landlord/payments');
  -- 'general': shown in the app, never texted (the tenant did it themselves)
  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'general', 'Payment request cancelled',
    format('You cancelled your %s payment request of %s. Nothing was added to your rent.', v_kind, public.ugx(c.amount)));
end $$;
revoke execute on function public.cancel_payment_request(uuid) from public, anon;
grant execute on function public.cancel_payment_request(uuid) to authenticated;

-- ── 3. Overdue / debt-day reminders: not while a payment request is waiting for the landlord ──
create or replace function public.send_overdue_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  today date := public.kampala_today();
  v_hour integer := extract(hour from now() at time zone 'Africa/Kampala');
  n integer;
begin
  if v_hour < 8 or v_hour >= 20 then return 0; end if;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  select t.landlord_id, t.id, 'rent_due', 'Rent reminder',
    case when o.amount > 0
      then format('%s for %s has been unpaid since %s. Please pay on the Payments page.',
             public.ugx(o.amount::bigint), p.name, to_char(o.since, 'FMDD Mon YYYY'))
      else format('Your rent month for %s ended on %s. You now have %s debt day%s: they will be taken from your next month, which still runs from %s. Please pay soon.',
             p.name, to_char(t.lease_end, 'FMDD Mon YYYY'), d.debt,
             case when d.debt = 1 then '' else 's' end, to_char(t.lease_end, 'FMDD Mon')) end
  from public.tenants t
  join public.properties p on p.id = t.property_id
  cross join lateral (
    select coalesce(sum(amount - amount_paid), 0) as amount, min(due_date) as since
    from public.payments where tenant_id = t.id and status = 'pending' and due_date < today
  ) o
  cross join lateral (
    select floor(extract(epoch from now() - public.rent_ends_at(t.lease_end, t.rent_clock)) / 86400)::int as debt
  ) d
  where t.property_id is not null
    and t.user_id is not null
    and (o.amount > 0 or d.debt >= 1)
    and not exists (select 1 from public.cash_payments c where c.tenant_id = t.id and c.status = 'pending')
    and not exists (
      select 1 from public.notifications x
      where x.tenant_id = t.id and x.type = 'rent_due' and x.created_at > now() - interval '71 hours'
    );
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.send_overdue_reminders() from public, anon, authenticated;

-- ── 3 + 4. Rental time ending: 3 days before, the day before, and on the day while it has not ended yet ──
create or replace function public.send_lease_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  today date := public.kampala_today();
  n integer;
begin
  insert into public.notifications (landlord_id, tenant_id, type, title, body, dedupe_key)
  select t.landlord_id, t.id, 'reminder', 'Rental time',
    case d.days_left
      when 0 then format('Your paid rental time for %s ends today. Pay now to continue: your next month runs on from today.', p.name)
      when 1 then format('Your paid rental time for %s ends tomorrow, %s. Pay before then to continue without a gap.', p.name, to_char(t.lease_end, 'FMDD Mon YYYY'))
      else format('Your paid rental time for %s ends in 3 days, on %s. Recharge any time: the new month is added on top.', p.name, to_char(t.lease_end, 'FMDD Mon YYYY'))
    end,
    format('lease_end:%s:%s', t.id, today)
  from public.tenants t
  join public.properties p on p.id = t.property_id
  cross join lateral (select (t.lease_end - today) as days_left) d
  where t.property_id is not null
    and t.user_id is not null
    and t.lease_end is not null
    and d.days_left in (0, 1, 3)
    and (d.days_left > 0 or public.rent_ends_at(t.lease_end, t.rent_clock) > now())
    and not exists (select 1 from public.cash_payments c where c.tenant_id = t.id and c.status = 'pending')
  on conflict (dedupe_key) do nothing;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.send_lease_reminders() from public, anon, authenticated;

-- ── 5. Agreement reminders: daytime only, current tenants only ──
create or replace function public.agreement_reminders() returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  a record;
  v_left int;
  v_key text;
  v_n int := 0;
  v_today date := (now() at time zone 'Africa/Kampala')::date;
  v_hour int := extract(hour from now() at time zone 'Africa/Kampala');
begin
  if v_hour < 8 or v_hour >= 20 then return 0; end if;
  for a in
    select g.*, t.full_name as tenant_name
    from public.tenant_agreements g join public.tenants t on t.id = g.tenant_id
    where g.ends_on is not null and g.ends_on between v_today and v_today + 30
      and t.property_id is not null
  loop
    v_left := a.ends_on - v_today;
    v_key := case when v_left = 0 then '0' when v_left <= 1 then '1' when v_left <= 7 then '7' else '30' end;
    continue when v_key = any (a.reminders_sent);
    update public.tenant_agreements set reminders_sent = array(select distinct unnest(reminders_sent || v_key)) where id = a.id;
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (a.landlord_id, 'reminder',
            case when v_left = 0 then format('%s''s agreement ends today', a.tenant_name)
                 else format('%s''s agreement ends in %s day%s', a.tenant_name, v_left, case when v_left = 1 then '' else 's' end) end,
            format('The tenancy agreement ends on %s. Renew it or plan the move-out.', to_char(a.ends_on, 'DD Mon YYYY')),
            '/landlord/tenants/' || a.tenant_id);
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (a.landlord_id, a.tenant_id, 'reminder', 'Tenancy agreement',
            case when v_left = 0 then 'Your tenancy agreement ends today. Talk to your landlord about renewing it.'
                 else format('Your tenancy agreement ends on %s (in %s day%s). Talk to your landlord about renewing it.',
                             to_char(a.ends_on, 'DD Mon YYYY'), v_left, case when v_left = 1 then '' else 's' end) end);
    v_n := v_n + 1;
  end loop;
  return v_n;
end $$;
revoke execute on function public.agreement_reminders() from public, anon, authenticated;
grant execute on function public.agreement_reminders() to service_role;

-- ── 6. NEW: landlord reminded about payment requests waiting more than 24 hours (once a day, daytime) ──
create or replace function public.remind_pending_payments() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_hour integer := extract(hour from now() at time zone 'Africa/Kampala');
  n integer;
begin
  if v_hour < 8 or v_hour >= 20 then return 0; end if;

  insert into public.staff_notifications (user_id, type, title, body, url)
  select w.landlord_id, 'cash', 'Payments waiting for you',
    format('%s payment request%s from your tenants %s waiting (%s in total, the oldest since %s). Check your phone, then confirm or reject %s.',
      w.n, case when w.n = 1 then '' else 's' end, case when w.n = 1 then 'is' else 'are' end,
      public.ugx(w.total), to_char(w.oldest at time zone 'Africa/Kampala', 'FMDD Mon'),
      case when w.n = 1 then 'it' else 'them' end),
    '/landlord/payments'
  from (
    select c.landlord_id, count(*)::int as n, sum(c.amount)::bigint as total, min(c.created_at) as oldest
    from public.cash_payments c
    where c.status = 'pending' and c.submitted_role = 'tenant'
    group by c.landlord_id
    having min(c.created_at) < now() - interval '24 hours'
  ) w
  where not exists (
    select 1 from public.staff_notifications x
    where x.user_id = w.landlord_id and x.title = 'Payments waiting for you' and x.created_at > now() - interval '23 hours'
  );
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.remind_pending_payments() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'renta-pending-payments';
    perform cron.schedule('renta-pending-payments', '30 * * * *', 'select public.remind_pending_payments()');
  end if;
exception when others then null;
end $$;

-- ────────────── 68_bank_preferred_30day.sql ──────────────

-- 68 · bank payments · preferred way to pay · 30-day months everywhere · yearly price = 12 months − 10% · debt days on
--      receipts (safe to run again; no data is deleted)
--
--  1. Subscriptions: the main admin types only the MONTHLY price. The yearly price is always 12 × monthly − 10%,
--     worked out here (whatever the browser sends). A month is 30 days, so a year is 12 × 30 = 360 days.
--  2. Bank: a landlord can add ONE bank account (landlord_pay_accounts.network = 'bank': bank name, account name and
--     number). A tenant who paid by bank submits it with what the landlord needs to check it: the bank they paid
--     from, the name on that account, the transaction / deposit slip reference and the date. It waits for the
--     landlord exactly like mobile money (cash_payments.method = 'bank'), then counts as "Bank transfer".
--  3. Preferred way to pay (profiles.preferred_payment: mobile_money | bank | cash), chosen when the tenant first
--     opens the app, shown on their profile, changeable; the Pay page opens on it.
--  4. Confirming a payment keeps its debt days and the days it added (cash_payments.debt_days / days_added) so the
--     receipt can show them. "Months paid ahead" counts 30-day months.

-- ── 1. Subscriptions ──
create or replace function public.subscription_days(p_months int) returns int
language sql immutable set search_path = '' as $$
  select 30 * greatest(coalesce(p_months, 1), 1);
$$;

create or replace function public.yearly_price(p_monthly bigint) returns bigint
language sql immutable set search_path = '' as $$
  select round(coalesce(p_monthly, 0) * 12 * 0.9)::bigint;
$$;
revoke execute on function public.yearly_price(bigint) from public, anon;
grant execute on function public.yearly_price(bigint) to authenticated, service_role;

update public.billing_settings
set small_yearly = public.yearly_price(small_monthly), big_yearly = public.yearly_price(big_monthly),
    yearly_price = public.yearly_price(small_monthly)
where id = 1 and (small_yearly <> public.yearly_price(small_monthly) or big_yearly <> public.yearly_price(big_monthly));

create or replace function public.admin_save_billing_settings(
  p_small_monthly bigint, p_small_yearly bigint, p_big_monthly bigint, p_big_yearly bigint,
  p_small_max_units int, p_trial_days int,
  p_mtn_phone text, p_mtn_name text, p_airtel_phone text, p_airtel_name text
) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  perform public.admin_require();
  if least(p_small_monthly, p_big_monthly) is null or least(p_small_monthly, p_big_monthly) < 500 then
    raise exception 'Every monthly price must be at least UGX 500.';
  end if;
  if p_small_max_units is null or p_small_max_units < 1 or p_small_max_units > 10000 then raise exception 'Enter how many houses and rooms Small scale covers.'; end if;
  if p_trial_days is null or p_trial_days < 0 or p_trial_days > 365 then raise exception 'The free trial must be 0 to 365 days.'; end if;
  if nullif(trim(p_mtn_phone), '') is not null and length(trim(coalesce(p_mtn_name, ''))) < 3 then
    raise exception 'Enter the name MTN shows for that number.';
  end if;
  if nullif(trim(p_airtel_phone), '') is not null and length(trim(coalesce(p_airtel_name, ''))) < 3 then
    raise exception 'Enter the name Airtel shows for that number.';
  end if;
  -- p_small_yearly / p_big_yearly are ignored: the yearly price is always 12 months less 10%
  update public.billing_settings
  set small_monthly = p_small_monthly, small_yearly = public.yearly_price(p_small_monthly),
      big_monthly = p_big_monthly, big_yearly = public.yearly_price(p_big_monthly),
      small_max_units = p_small_max_units, trial_days = p_trial_days,
      monthly_price = p_small_monthly, yearly_price = public.yearly_price(p_small_monthly),
      mtn_phone = nullif(trim(p_mtn_phone), ''), mtn_name = nullif(upper(trim(p_mtn_name)), ''),
      airtel_phone = nullif(trim(p_airtel_phone), ''), airtel_name = nullif(upper(trim(p_airtel_name)), ''),
      updated_at = now()
  where id = 1;
  perform public.admin_log('billing.settings', 'billing', null,
    format('Subscription prices: small %s / month (%s / year), up to %s units; big %s / month (%s / year). Yearly = 12 months less 10%%',
      public.ugx(p_small_monthly), public.ugx(public.yearly_price(p_small_monthly)), p_small_max_units,
      public.ugx(p_big_monthly), public.ugx(public.yearly_price(p_big_monthly))));
end $$;
revoke execute on function public.admin_save_billing_settings(bigint, bigint, bigint, bigint, int, int, text, text, text, text) from public, anon;
grant execute on function public.admin_save_billing_settings(bigint, bigint, bigint, bigint, int, int, text, text, text, text) to authenticated;

-- ── 2. Bank: the landlord's account ──
alter table public.landlord_pay_accounts add column if not exists bank_name text;
alter table public.landlord_pay_accounts drop constraint if exists landlord_pay_accounts_network_check;
-- (every bank place of 69 and 83 is allowed, so running this again keeps the accounts landlords added since)
alter table public.landlord_pay_accounts add constraint landlord_pay_accounts_network_check
  check (network in ('mtn', 'airtel', 'bank', 'bank2', 'bank3', 'bank4'));
alter table public.landlord_pay_accounts drop constraint if exists pay_accounts_phone_length;
alter table public.landlord_pay_accounts add constraint pay_accounts_phone_length check (char_length(phone) between 5 and 34) not valid;
alter table public.landlord_pay_accounts drop constraint if exists pay_accounts_bank_name;
alter table public.landlord_pay_accounts add constraint pay_accounts_bank_name
  check (network <> 'bank' or char_length(trim(coalesce(bank_name, ''))) between 2 and 80) not valid;

-- ── 2. Bank: what the tenant gives so the landlord can check it ──
alter table public.cash_payments add column if not exists payer_bank text;
alter table public.cash_payments add column if not exists txn_ref text;
alter table public.cash_payments add column if not exists debt_days int;
alter table public.cash_payments add column if not exists days_added int;
alter table public.cash_payments drop constraint if exists cash_payments_method_check;
alter table public.cash_payments add constraint cash_payments_method_check check (method in ('cash', 'mobile_money', 'bank'));

-- ── 3. Preferred way to pay ──
alter table public.profiles add column if not exists preferred_payment text;
alter table public.profiles drop constraint if exists profiles_preferred_payment_check;
alter table public.profiles add constraint profiles_preferred_payment_check
  check (preferred_payment is null or preferred_payment in ('mobile_money', 'bank', 'cash'));

create or replace function public.set_preferred_payment(p_method text) returns void
language plpgsql volatile security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'Please sign in first.'; end if;
  if p_method not in ('mobile_money', 'bank', 'cash') then raise exception 'Choose mobile money, bank or cash.'; end if;
  update public.profiles set preferred_payment = p_method where id = auth.uid();
end $$;
revoke execute on function public.set_preferred_payment(text) from public, anon;
grant execute on function public.set_preferred_payment(text) to authenticated;

-- A word for each way of paying, used in messages
create or replace function public.method_word(p_method text) returns text
language sql immutable set search_path = '' as $$
  select case p_method when 'mobile_money' then 'mobile money' when 'bank' then 'bank' else 'cash' end;
$$;

-- ── Submit a payment: cash, mobile money or bank ──
create or replace function public.submit_payment(
  p_tenant_id uuid,
  p_amount bigint,
  p_paid_on date default null,
  p_note text default null,
  p_method text default 'cash',
  p_network text default null
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
  v_tenant record;
  v_house text;
  v_rent bigint;
  v_outstanding bigint;
  v_pending bigint;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_method text := coalesce(nullif(p_method, ''), 'cash');
  v_network text := nullif(lower(p_network), '');
  v_net_label text;
  v_note text := nullif(trim(p_note), '');
  v_id uuid;
begin
  if v_method not in ('cash', 'mobile_money', 'bank') then raise exception 'Choose cash, mobile money or bank.'; end if;
  if v_method = 'mobile_money' and v_network is not null and v_network not in ('mtn', 'airtel') then
    raise exception 'Choose MTN or Airtel.';
  end if;
  if v_method <> 'mobile_money' then v_network := null; end if;
  v_net_label := case v_network when 'mtn' then 'MTN' when 'airtel' then 'Airtel' end;

  select role into v_role from public.profiles where id = me;
  if v_role = 'tenant' then
    select * into v_tenant from public.tenants where id = coalesce(p_tenant_id, public.my_tenant_id()) and user_id = me;
    if not found or v_tenant.property_id is null then raise exception 'You are not connected to a house.'; end if;
    if (select count(*) from public.cash_payments where tenant_id = v_tenant.id and status = 'pending') >= 3 then
      raise exception 'You already have payments waiting for your landlord. Wait for them to be checked first.';
    end if;
    if v_method = 'mobile_money' and not exists (
      select 1 from public.landlord_pay_accounts where landlord_id = v_tenant.landlord_id and network = v_network
    ) then
      raise exception 'Your landlord has not added a number for this network.';
    end if;
    if v_method = 'bank' and not exists (
      select 1 from public.landlord_pay_accounts where landlord_id = v_tenant.landlord_id and network = 'bank'
    ) then
      raise exception 'Your landlord has not added a bank account.';
    end if;
    if v_method in ('mobile_money', 'bank') and coalesce(length(v_note), 0) < 5 then
      raise exception 'Enter the details of the account you paid from.';
    end if;
  elsif public.is_landlord() then
    select * into v_tenant from public.tenants where id = p_tenant_id and landlord_id = me;
    if not found then raise exception 'Tenant not found.'; end if;
    if v_tenant.property_id is null then raise exception 'This tenant no longer rents from you.'; end if;
    v_role := 'landlord';
  else
    raise exception 'Only tenants and landlords can record payments.';
  end if;

  if p_amount is null or p_amount <= 0 then raise exception 'Enter an amount greater than zero.'; end if;
  if v_paid_on > public.kampala_today() then raise exception 'The payment date cannot be in the future.'; end if;
  if v_paid_on < public.kampala_today() - 366 then raise exception 'The payment date is more than a year ago.'; end if;

  select name, rent into v_house, v_rent from public.properties where id = v_tenant.property_id;
  v_outstanding := public.tenant_outstanding(v_tenant.id);
  select coalesce(sum(amount), 0) into v_pending from public.cash_payments where tenant_id = v_tenant.id and status = 'pending';

  if p_amount + v_pending > v_outstanding then
    if coalesce(v_rent, 0) <= 0 then
      raise exception 'This house has no monthly rent set, so money beyond what is owed cannot be recorded.';
    end if;
    if p_amount + v_pending - v_outstanding > v_rent * 24 then
      raise exception '%', format('That pays more than 2 years ahead (rent is %s a month).', public.ugx(v_rent));
    end if;
  end if;

  insert into public.cash_payments (tenant_id, landlord_id, amount, paid_on, note, submitted_by, submitted_role, method, network)
  values (v_tenant.id, v_tenant.landlord_id, p_amount, v_paid_on, v_note, me, v_role, v_method, v_network)
  returning id into v_id;

  if v_role = 'tenant' then
    if v_method = 'mobile_money' then
      insert into public.staff_notifications (user_id, type, title, body, url)
      values (v_tenant.landlord_id, 'cash', 'Mobile money to confirm',
        format('%s says they sent you %s on %s%s. %s. Check your phone, then confirm it.',
          v_tenant.full_name, public.ugx(p_amount), coalesce(v_net_label, 'mobile money'),
          coalesce(' (' || v_house || ')', ''), coalesce(v_note, 'No sender details given')),
        '/landlord/payments');
    elsif v_method = 'bank' then
      insert into public.staff_notifications (user_id, type, title, body, url)
      values (v_tenant.landlord_id, 'cash', 'Bank payment to confirm',
        format('%s says they paid %s into your bank account on %s%s. %s. Check your bank statement, then confirm it.',
          v_tenant.full_name, public.ugx(p_amount), to_char(v_paid_on, 'FMDD Mon YYYY'),
          coalesce(' (' || v_house || ')', ''), v_note),
        '/landlord/payments');
    else
      insert into public.staff_notifications (user_id, type, title, body, url)
      values (v_tenant.landlord_id, 'cash', 'Cash payment to confirm',
        format('%s says they paid you %s in cash on %s%s. Please confirm the amount you received.',
          v_tenant.full_name, public.ugx(p_amount), to_char(v_paid_on, 'FMDD Mon YYYY'), coalesce(' for ' || v_house, '')),
        '/landlord/payments');
    end if;
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (v_tenant.landlord_id, v_tenant.id, 'payment', 'Payment request sent',
      format('Your %s payment of %s was sent to your landlord for confirmation. It is added to your rent as soon as they confirm it.',
        case when v_method = 'mobile_money' then coalesce(v_net_label, 'mobile money') else public.method_word(v_method) end, public.ugx(p_amount)));
  else
    perform public.confirm_cash_payment(v_id, null); -- the landlord received it: it counts now
  end if;

  return v_id;
end $$;
revoke execute on function public.submit_payment(uuid, bigint, date, text, text, text) from public, anon;
grant execute on function public.submit_payment(uuid, bigint, date, text, text, text) to authenticated;

-- ── Tenant: a bank payment, with what the landlord needs to check it (typed by the tenant, not verified) ──
create or replace function public.submit_bank_payment(
  p_amount bigint,
  p_paid_on date,
  p_payer_bank text,
  p_payer_name text,
  p_reference text
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_bank text := nullif(left(regexp_replace(trim(coalesce(p_payer_bank, '')), '\s+', ' ', 'g'), 80), '');
  v_name text := nullif(left(upper(regexp_replace(trim(coalesce(p_payer_name, '')), '\s+', ' ', 'g')), 80), '');
  v_ref text := nullif(left(upper(regexp_replace(trim(coalesce(p_reference, '')), '\s+', ' ', 'g')), 60), '');
  v_id uuid;
begin
  if not exists (select 1 from public.profiles where id = auth.uid() and role = 'tenant') then
    raise exception 'Only tenants can submit a bank payment here.';
  end if;
  if v_bank is null or length(v_bank) < 2 then raise exception 'Enter the bank you paid from.'; end if;
  if v_name is null or (select count(*) from unnest(string_to_array(v_name, ' ')) w where length(w) >= 2) < 2 then
    raise exception 'Enter the name on the account you paid from (at least two names).';
  end if;
  if v_ref is null or length(v_ref) < 4 then
    raise exception 'Enter the transaction or deposit slip reference (at least 4 characters).';
  end if;
  if exists (select 1 from public.cash_payments where method = 'bank' and upper(txn_ref) = v_ref and status in ('pending', 'confirmed')) then
    raise exception 'A payment with this reference has already been submitted.';
  end if;

  v_id := public.submit_payment(
    null, p_amount, p_paid_on,
    format('Paid from %s, account name %s, reference %s (given by the tenant, not checked)', v_bank, v_name, v_ref),
    'bank', null);
  update public.cash_payments set payer_bank = v_bank, payer_name = v_name, txn_ref = v_ref where id = v_id;
  return v_id;
end $$;
revoke execute on function public.submit_bank_payment(bigint, date, text, text, text) from public, anon;
grant execute on function public.submit_bank_payment(bigint, date, text, text, text) to authenticated;

-- ── Confirm (as in 63): bank label, 30-day months ahead, debt days kept for the receipt ──
create or replace function public.confirm_cash_payment(p_id uuid, p_amount bigint default null) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.cash_payments;
  v_reviewer text;
  v_amount bigint;
  v_left bigint;
  v_take bigint;
  v_completed text[] := '{}';
  v_ahead int := 0;
  v_balance_after bigint;
  v_tenant record;
  v_rent bigint;
  v_period text;
  v_charge uuid;
  v_label text;
  v_paid_at timestamptz;
  v_old_end date;
  v_new_end date;
  v_debt int := 0;
  v_given int := 0;
  v_added int := 0;
  v_days int;
  v_day date;
  v_ends timestamptz;
  r record;
begin
  select * into c from public.cash_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment has already been %.', c.status; end if;
  v_reviewer := public.can_review_cash(c);

  v_amount := coalesce(p_amount, c.amount);
  if v_amount <= 0 then raise exception 'Enter an amount greater than zero.'; end if;
  -- Saved on the receipt and the rent month: "MTN Mobile Money", "Airtel Money", "Bank transfer" or "Cash"
  v_label := case
    when c.method = 'mobile_money' then case c.network when 'mtn' then 'MTN Mobile Money' when 'airtel' then 'Airtel Money' else 'Mobile money' end
    when c.method = 'bank' then 'Bank transfer'
    else 'Cash' end;
  v_paid_at := c.paid_on::timestamptz + interval '12 hours';

  select * into v_tenant from public.tenants where id = c.tenant_id;
  select rent into v_rent from public.properties where id = v_tenant.property_id;
  if v_amount > public.tenant_outstanding(c.tenant_id) then
    if v_tenant.property_id is null or coalesce(v_rent, 0) <= 0 then
      raise exception 'That is more than the unpaid rent of %, and there is no monthly rent to pay ahead.', public.ugx(public.tenant_outstanding(c.tenant_id));
    end if;
    if v_amount - public.tenant_outstanding(c.tenant_id) > v_rent * 24 then
      raise exception 'That pays more than 2 years ahead.';
    end if;
  end if;

  v_old_end := v_tenant.lease_end;
  v_day := case when v_old_end is null and c.submitted_role = 'tenant' then public.kampala_today() else c.paid_on end;
  v_ends := public.rent_ends_at(v_tenant.lease_end, v_tenant.rent_clock);
  if v_old_end is null and v_tenant.property_id is not null then
    update public.tenants set lease_start = v_day where id = c.tenant_id;
  end if;

  v_left := v_amount;

  -- 1. Unpaid rent, oldest first
  for r in
    select * from public.payments
    where tenant_id = c.tenant_id and status = 'pending'
    order by due_date, period
    for update
  loop
    exit when v_left <= 0;
    v_take := least(v_left, r.amount - r.amount_paid);
    v_left := v_left - v_take;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, reference, note, received_at, recorded_by)
    values (r.id, c.tenant_id, c.landlord_id, v_take, v_label, c.txn_ref, c.note, v_paid_at, me);

    update public.payments
    set amount_paid = amount_paid + v_take,
        status = case when amount_paid + v_take >= amount then 'paid' else 'pending' end,
        paid_at = case when amount_paid + v_take >= amount then v_paid_at else paid_at end,
        method = v_label
    where id = r.id;

    if r.amount_paid + v_take >= r.amount then
      v_completed := v_completed || to_char(to_date(r.period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
  end loop;

  -- 2. Whatever is left pays the next months ahead
  while v_left > 0 loop
    v_period := public.next_rent_period(c.tenant_id);
    v_take := least(v_left, v_rent);

    insert into public.payments (landlord_id, tenant_id, property_id, period, amount, amount_paid, due_date, status, paid_at, method)
    values (
      c.landlord_id, c.tenant_id, v_tenant.property_id, v_period, v_rent, v_take,
      to_date(v_period || '-05', 'YYYY-MM-DD'),
      case when v_take >= v_rent then 'paid' else 'pending' end,
      case when v_take >= v_rent then v_paid_at end,
      v_label)
    returning id into v_charge;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, reference, note, received_at, recorded_by)
    values (v_charge, c.tenant_id, c.landlord_id, v_take, v_label, c.txn_ref, c.note, v_paid_at, me);

    if v_take >= v_rent then
      v_completed := v_completed || to_char(to_date(v_period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
    v_left := v_left - v_take;
  end loop;

  v_balance_after := public.tenant_outstanding(c.tenant_id);
  select lease_end into v_new_end from public.tenants where id = c.tenant_id;
  -- Debt days: whole 24 hours since the exact end
  if v_ends is not null then
    v_debt := greatest(0, floor(extract(epoch from (
      case when c.paid_on >= public.kampala_today() then now()
           else (c.paid_on + coalesce(v_tenant.rent_clock, time '24:00')) at time zone 'Africa/Kampala' end - v_ends)) / 86400)::int);
  end if;
  -- Every day this payment gave runs on from the old end: the debt days first, then what is left is added
  if v_old_end is not null and v_new_end is not null then
    v_given := v_new_end - v_old_end;
    v_added := greatest(0, v_given - v_debt);
  elsif v_new_end is not null then
    v_given := v_new_end - v_day;
    v_added := v_given;
  end if;
  if v_new_end is not null then
    v_days := v_new_end - greatest(v_day, coalesce(v_old_end, v_day));
    -- Whole 30-day months paid beyond the month running today
    if v_new_end is distinct from v_old_end then
      v_ahead := greatest(0, floor((v_new_end - public.kampala_today()) / 30.0)::int);
    end if;
  end if;

  update public.cash_payments
  set status = 'confirmed', confirmed_amount = v_amount, reviewed_by = me, reviewed_role = v_reviewer, reviewed_at = now(),
      debt_days = case when v_new_end is distinct from v_old_end then least(v_debt, v_given) else 0 end,
      days_added = v_added
  where id = c.id;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'payment', 'Payment confirmation',
    format('Your %s payment of %s made on %s has been successfully received and confirmed by %s%s.%s%s%s %s',
      public.method_word(c.method),
      public.ugx(v_amount),
      to_char(c.paid_on, 'FMDD Mon YYYY'),
      case when v_reviewer = 'superadmin' then 'Renta UG' else 'your landlord' end,
      case when v_amount <> c.amount then format(' (you reported %s)', public.ugx(c.amount)) else '' end,
      case when v_debt > 0 and v_new_end is distinct from v_old_end then
        case when v_given >= v_debt then
          format(' Your %s debt day%s %s been paid for first, so %s.',
            v_debt, case when v_debt = 1 then '' else 's' end, case when v_debt = 1 then 'has' else 'have' end,
            case when v_added = 0 then 'no more days were added to your rental time'
                 else format('the remaining %s day%s %s added to your rental time',
                   v_added, case when v_added = 1 then '' else 's' end, case when v_added = 1 then 'was' else 'were' end) end)
        else format(' It paid %s of your %s debt days, so you are still %s day%s behind.',
          v_given, v_debt, v_debt - v_given, case when v_debt - v_given = 1 then '' else 's' end)
        end
      else '' end,
      case when v_new_end is not null and v_new_end is distinct from v_old_end
        then format(' Your rent now runs to %s.', to_char(v_new_end, 'FMDD Mon YYYY')) else '' end,
      case when v_ahead > 0 then format(' That includes %s month%s paid ahead.', v_ahead, case when v_ahead = 1 then '' else 's' end) else '' end,
      case when v_balance_after = 0 then 'You have no outstanding balance. Thank you.'
           else format('Outstanding balance: %s.', public.ugx(v_balance_after)) end));

  return json_build_object(
    'applied', v_amount, 'balance_after', v_balance_after, 'completed', array_to_json(v_completed),
    'months_ahead', v_ahead, 'debt_days', v_debt, 'days_given', v_given, 'days_added', v_added,
    'paid_to', v_new_end, 'days', v_days);
end $$;
revoke execute on function public.confirm_cash_payment(uuid, bigint) from public, anon;
grant execute on function public.confirm_cash_payment(uuid, bigint) to authenticated;

-- ── Reject: the right word for bank ──
create or replace function public.reject_cash_payment(p_id uuid, p_reason text default null) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.cash_payments;
  v_reviewer text;
  v_reason text := nullif(trim(p_reason), '');
begin
  select * into c from public.cash_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment has already been %.', c.status; end if;
  v_reviewer := public.can_review_cash(c);

  update public.cash_payments
  set status = 'rejected', reject_reason = v_reason, reviewed_by = me, reviewed_role = v_reviewer, reviewed_at = now()
  where id = c.id;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'payment', 'Payment not confirmed',
    format('Your %s payment of %s from %s could not be confirmed by your landlord%s. Please contact them.',
      public.method_word(c.method), public.ugx(c.amount), to_char(c.paid_on, 'FMDD Mon YYYY'), coalesce(': ' || v_reason, '')));
end $$;
revoke execute on function public.reject_cash_payment(uuid, text) from public, anon;
grant execute on function public.reject_cash_payment(uuid, text) to authenticated;

-- ── Cancel a request (as in 67): the right word for bank ──
create or replace function public.cancel_payment_request(p_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  c public.cash_payments%rowtype;
  v_name text;
begin
  select * into c from public.cash_payments
  where id = p_id and tenant_id = public.my_tenant_id() and submitted_role = 'tenant'
  for update;
  if not found then raise exception 'That payment request was not found.'; end if;
  if c.status <> 'pending' then
    raise exception 'This payment is already %, so it can no longer be cancelled.', c.status;
  end if;

  update public.cash_payments set status = 'cancelled', reviewed_at = now() where id = c.id;

  select full_name into v_name from public.tenants where id = c.tenant_id;
  insert into public.staff_notifications (user_id, type, title, body, url)
  values (c.landlord_id, 'cash', 'Payment request cancelled',
    format('%s cancelled their %s payment request of %s. There is nothing to confirm.',
      coalesce(v_name, 'A tenant'), public.method_word(c.method), public.ugx(c.amount)),
    '/landlord/payments');
  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'general', 'Payment request cancelled',
    format('You cancelled your %s payment request of %s. Nothing was added to your rent.', public.method_word(c.method), public.ugx(c.amount)));
end $$;
revoke execute on function public.cancel_payment_request(uuid) from public, anon;
grant execute on function public.cancel_payment_request(uuid) to authenticated;

-- ────────────── 69_second_bank.sql ──────────────

-- 69 · a landlord can add up to TWO bank accounts (safe to run again; no data is deleted)
--
--  Bank accounts are optional: none, one or two. The first is landlord_pay_accounts.network = 'bank', the second
--  network = 'bank2'. The app keeps 'bank' filled first (removing the first moves the second into its place), so
--  submit_payment's check for a 'bank' account still means "the landlord has a bank account".

alter table public.landlord_pay_accounts drop constraint if exists landlord_pay_accounts_network_check;
-- (the third and fourth places of 83 are allowed too, so running this again keeps them)
alter table public.landlord_pay_accounts add constraint landlord_pay_accounts_network_check
  check (network in ('mtn', 'airtel', 'bank', 'bank2', 'bank3', 'bank4'));
alter table public.landlord_pay_accounts drop constraint if exists pay_accounts_bank_name;
alter table public.landlord_pay_accounts add constraint pay_accounts_bank_name
  check (network not in ('bank', 'bank2', 'bank3', 'bank4') or char_length(trim(coalesce(bank_name, ''))) between 2 and 80) not valid;

-- A second account left on its own (e.g. the first removed outside the app) becomes the first
update public.landlord_pay_accounts b set network = 'bank'
where b.network = 'bank2'
  and not exists (select 1 from public.landlord_pay_accounts a where a.landlord_id = b.landlord_id and a.network = 'bank');

-- ────────────── 70_room_codes.sql ──────────────

-- 70 · room codes: each house and room can have its own 8-digit code and QR code (a sticker), given by the main admin
--      (safe to run again; no data is deleted)
--
--  • properties.room_code   8 digits, never starting with 0. The QR sticker on the wall opens https://<site>/r/<room_code>.
--  • Only the MAIN ADMIN gives them: blank QR stickers are printed in batches, then each one is scanned and given a room
--    (database/71). After that nobody can change it from the app, not a landlord and not the main admin directly.
--  • Replacing a sticker needs a 20-digit code that the server emails to the owner (server/roomCodes.js). Only with it
--    does the server call admin_release_room_code (database/71); the old sticker then stops working.
--  • Someone moving in scans it (or types the code): a welcome page for that room, then sign up, and the new account
--    is put in the room straight away (claim_room). No connection code from the landlord is needed.
--  • It works only while the room has no registered tenant. Once a tenant has an account there, nobody else can use it
--    until that tenancy ends (the room is free again).
--  • A room the landlord already gave a tenant (added without an account yet): only an account with the SAME email the
--    landlord saved can take it.
--  • Wrong codes are counted (login_failures, database/44): 8 wrong ones in a row lock that account out for 15 minutes.
--    Opening the welcome page without an account goes through the server, which limits wrong codes per connection.
--  • A website visit that came from a room's QR code is marked (site_visits.via = 'qr') on Downloads & visits.

alter table public.properties add column if not exists room_code text;
alter table public.properties add column if not exists room_code_at timestamptz; -- when its current code was made
create unique index if not exists properties_room_code_key on public.properties (room_code) where room_code is not null;
do $$ begin
  alter table public.properties add constraint properties_room_code_check check (room_code is null or room_code ~ '^[1-9][0-9]{7}$');
exception when duplicate_object then null; end $$;

-- A code can only be written by admin_set_sticker / admin_change_room_code (database/71: they switch renta.room_code on
-- for their own update). Anything else (a browser, a landlord, the server writing the table) keeps the code as it was.
create or replace function public.keep_room_code() returns trigger
language plpgsql set search_path = '' as $$
declare
  v_allowed boolean := coalesce(current_setting('renta.room_code', true), '') = 'on';
begin
  if tg_op = 'INSERT' then
    if v_allowed and new.room_code is not null then
      new.room_code_at := now();
    else
      new.room_code := null;
      new.room_code_at := null;
    end if;
  elsif new.room_code is distinct from old.room_code or new.room_code_at is distinct from old.room_code_at then
    if v_allowed then
      new.room_code_at := case when new.room_code is null then null when new.room_code is distinct from old.room_code then now() else new.room_code_at end;
    else
      new.room_code := old.room_code;
      new.room_code_at := old.room_code_at;
    end if;
  end if;
  return new;
end $$;

drop trigger if exists properties_room_code on public.properties;
create trigger properties_room_code before insert or update on public.properties
  for each row execute function public.keep_room_code();

-- An earlier draft gave codes to landlords: they can no longer make them
drop function if exists public.new_room_code_for(uuid);

-- Codes made by that draft: note when (today)
do $$
begin
  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code_at = now() where room_code is not null and room_code_at is null;
  perform set_config('renta.room_code', 'off', true);
end $$;

-- ── Changing a code: 20-digit codes emailed to the owner, kept here (server only; only a hash of each) ──
create table if not exists public.room_code_changes (
  property_id uuid primary key references public.properties (id) on delete cascade,
  code_hash text not null,
  expires_at timestamptz not null,
  attempts int not null default 0,
  requested_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.room_code_changes enable row level security; -- no policies: closed to the app
revoke all on public.room_code_changes from public, anon, authenticated;
grant all on public.room_code_changes to service_role;

-- ── Tenant (signed in, not renting anywhere): move into the room with this code ──
-- Answers { status } and never raises for a wrong code, so the wrong-code count is kept:
--   ok (+ tenant_id, room) | invalid | taken | reserved | already_renting | other_house | locked (+ minutes) | not_tenant
create or replace function public.claim_room(p_code text) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_key text := 'room-user:' || coalesce(auth.uid()::text, '');
  v_code text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
  v_email text;
  v_lock timestamptz;
  v_fails int;
  v_person uuid;
  v_id uuid;
  prof record;
  p record;
  t record;
begin
  if me is null then
    raise exception 'Please sign in first.';
  end if;
  select id, role, email, phone, full_name, active into prof from public.profiles where id = me;
  if not found or prof.role <> 'tenant' then
    return json_build_object('status', 'not_tenant');
  end if;
  if exists (select 1 from public.tenants where user_id = me and property_id is not null) then
    return json_build_object('status', 'already_renting');
  end if;

  select fails, locked_until into v_fails, v_lock from public.login_failures where key = v_key;
  if v_lock > now() then
    return json_build_object('status', 'locked', 'minutes', ceil(extract(epoch from v_lock - now()) / 60)::int);
  end if;

  select pr.id, pr.landlord_id, pr.name, pr.rental_id into p
  from public.properties pr
  join public.profiles l on l.id = pr.landlord_id and l.role = 'landlord' and l.active
  where length(v_code) = 8 and pr.room_code = v_code
  for update of pr;

  if not found then
    v_fails := case when v_lock is not null then 0 else coalesce(v_fails, 0) end + 1;
    insert into public.login_failures (key, fails, locked_until, updated_at)
    values (v_key, case when v_fails >= 8 then 0 else v_fails end, case when v_fails >= 8 then now() + interval '15 minutes' end, now())
    on conflict (key) do update set fails = excluded.fails, locked_until = excluded.locked_until, updated_at = now();
    return json_build_object('status', case when v_fails >= 8 then 'locked' else 'invalid' end, 'minutes', 15);
  end if;

  v_email := case when prof.email like '%@phone-signin.example.com' then null else lower(btrim(prof.email)) end;

  -- Someone is already in this room
  select id, user_id, email into t from public.tenants where property_id = p.id order by created_at limit 1 for update;
  if t.id is not null and t.user_id is not null then
    return json_build_object('status', 'taken');
  end if;
  -- Added by the landlord without an account: only the person the landlord saved (same, verified email)
  if t.id is not null and (v_email is null or t.email is null or lower(t.email) <> v_email) then
    return json_build_object('status', 'reserved');
  end if;

  -- One house or room per person (database/27): checked here without naming anyone
  if exists (
    select 1 from public.tenants x
    where x.property_id is not null
      and x.id is distinct from t.id
      and ((v_email is not null and lower(x.email) = v_email)
        or (public.phone_key(prof.phone) <> '' and public.phone_key(x.phone) = public.phone_key(prof.phone)))
  ) then
    return json_build_object('status', 'other_house');
  end if;

  if t.id is not null then
    update public.tenants set user_id = null where user_id = me; -- an older stay keeps its history
    update public.tenants set user_id = me, phone = coalesce(phone, nullif(btrim(prof.phone), '')) where id = t.id;
    delete from public.login_failures where key = v_key;
    return json_build_object('status', 'ok', 'tenant_id', t.id, 'room', p.name);
  end if;

  -- Their earlier stay with the same landlord, if any, so it is the same person in Records
  select person_id into v_person from public.tenants where user_id = me and landlord_id = p.landlord_id limit 1;
  update public.tenants set user_id = null where user_id = me;

  insert into public.tenants (landlord_id, person_id, property_id, full_name, email, phone)
  values (p.landlord_id, v_person, p.id, coalesce(nullif(btrim(prof.full_name), ''), 'Tenant'), v_email, nullif(btrim(prof.phone), ''))
  returning id into v_id;
  -- Linking the account here sends the welcome to the tenant and "Tenant connected" to the landlord (database/31)
  update public.tenants set user_id = me where id = v_id;

  delete from public.login_failures where key = v_key;
  return json_build_object('status', 'ok', 'tenant_id', v_id, 'room', p.name);
end $$;
revoke execute on function public.claim_room(text) from public, anon;
grant execute on function public.claim_room(text) to authenticated;

-- ── Visits from a room's QR code (builds on 59) ──
alter table public.site_visits add column if not exists via text;
do $$ begin
  alter table public.site_visits add constraint site_visits_via_check check (via is null or via in ('qr'));
exception when duplicate_object then null; end $$;

-- p_via = 'qr': this visit came from a room's QR code (the welcome page). Already in a visit: that visit is marked.
drop function if exists public.record_visit(text, text, text, boolean);
create or replace function public.record_visit(p_visitor text, p_system text, p_device text, p_new boolean, p_via text default null)
returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_today date := public.kampala_today();
  v_device text := left(coalesce(p_device, ''), 80);
  v_via text := case when p_via = 'qr' then 'qr' end;
  v_user uuid := auth.uid();
  v_role text;
  v_last timestamptz;
  v_new_today boolean;
begin
  if p_visitor is null or p_visitor !~ '^[A-Za-z0-9]{16,64}$'
    or p_system is null or p_system not in ('android', 'ios', 'windows', 'mac', 'other') then
    return;
  end if;
  if v_user is not null then
    select role into v_role from public.profiles where id = v_user;
    if v_role = 'superadmin' then return; end if; -- the main admin's own pages are not visits
  end if;

  select last_visit into v_last from public.site_visitors where visitor = p_visitor for update;
  if found then
    -- Still the same visit: only note who signed in, and that it came through a room's QR code
    if p_new is not true and v_last > now() - interval '12 hours' or v_last > now() - interval '25 minutes' then
      if v_user is not null or v_via is not null then
        update public.site_visits v
        set signed_in_at = case when v_user is not null and v.user_id is distinct from v_user then now() else v.signed_in_at end,
            user_id = coalesce(v_user, v.user_id),
            role = case when v_user is not null then v_role else v.role end,
            via = coalesce(v_via, v.via)
        where v.id = (select id from public.site_visits where visitor = p_visitor order by at desc, id desc limit 1)
          and (v.user_id is distinct from coalesce(v_user, v.user_id) or v.via is distinct from coalesce(v_via, v.via));
      end if;
      return;
    end if;
    update public.site_visitors set last_visit = now(), visits = visits + 1 where visitor = p_visitor;
    v_new_today := (v_last at time zone 'Africa/Kampala')::date < v_today;
  else
    if coalesce((select visitors from public.site_visit_days where day = v_today), 0) >= 50000 then return; end if;
    insert into public.site_visitors (visitor) values (p_visitor) on conflict do nothing;
    if not found then return; end if; -- counted by another tab at the same moment
    v_new_today := true;
  end if;

  insert into public.site_visit_days as d (day, visits, visitors) values (v_today, 1, v_new_today::int)
  on conflict (day) do update set visits = d.visits + 1, visitors = d.visitors + excluded.visitors;
  insert into public.site_visits (visitor, system, device, user_id, role, signed_in_at, via)
  values (p_visitor, p_system, v_device, v_user, v_role, case when v_user is not null then now() end, v_via);
  delete from public.site_visits where at < now() - interval '90 days';
end $$;
revoke execute on function public.record_visit(text, text, text, boolean, text) from public;
grant execute on function public.record_visit(text, text, text, boolean, text) to anon, authenticated;

-- Main admin: the numbers (as in 59, plus visits from room QR codes)
create or replace function public.site_stats() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_today date := public.kampala_today();
  v_start timestamptz := (v_today::timestamp at time zone 'Africa/Kampala');
begin
  if not public.is_superadmin() then raise exception 'Only the main admin can see this.'; end if;
  return jsonb_build_object(
    'visits', (select coalesce(sum(visits), 0) from public.site_visit_days),
    'visitors', (select count(*) from public.site_visitors),
    'today', (select coalesce(sum(visits), 0) from public.site_visit_days where day = v_today),
    'todayVisitors', (select coalesce(sum(visitors), 0) from public.site_visit_days where day = v_today),
    'week', (select coalesce(sum(visits), 0) from public.site_visit_days where day > v_today - 7),
    'weekVisitors', (select count(*) from public.site_visitors where (last_visit at time zone 'Africa/Kampala')::date > v_today - 7),
    'month', (select coalesce(sum(visits), 0) from public.site_visit_days where day > v_today - 30),
    'monthVisitors', (select count(*) from public.site_visitors where (last_visit at time zone 'Africa/Kampala')::date > v_today - 30),
    'now', (select count(distinct visitor) from public.site_visits where greatest(at, signed_in_at) > now() - interval '5 minutes'),
    'day', v_today,
    'days', coalesce((select jsonb_agg(jsonb_build_object('day', day, 'visits', visits, 'visitors', visitors) order by day)
                      from public.site_visit_days where day > v_today - 14), '[]'),
    'systems', coalesce((select jsonb_object_agg(system, n) from (
                  select system, count(*) n from public.site_visits where at > now() - interval '30 days' group by system) x), '{}'),
    'signedIn', (select count(*) from public.site_visits where at > now() - interval '30 days' and signed_in_at is not null),
    'signedInToday', (select count(*) from public.site_visits where signed_in_at >= v_start),
    -- visits that came from a room's QR code (and how many of them signed in), last 30 days and today
    'qrVisits', (select count(*) from public.site_visits where via = 'qr' and at > now() - interval '30 days'),
    'qrSignedIn', (select count(*) from public.site_visits where via = 'qr' and at > now() - interval '30 days' and signed_in_at is not null),
    'qrToday', (select count(*) from public.site_visits where via = 'qr' and at >= v_start),
    'downloads', (select count(distinct device_id) from public.app_devices),
    'downloadsToday', (select count(*) from (select device_id from public.app_devices group by device_id having min(first_at) >= v_start) x),
    'downloadsActive', (select count(distinct device_id) from public.app_devices where last_at > now() - interval '30 days'),
    'downloadsWebsite', (select count(distinct device_id) from public.app_devices where source = 'website'),
    'downloadsPlay', (select count(distinct device_id) from public.app_devices where source = 'play'),
    'downloadsLandlords', (select count(distinct device_id) from public.app_devices where role = 'landlord'),
    'downloadsTenants', (select count(distinct device_id) from public.app_devices where role = 'tenant'),
    'installedOnly', (select count(*) from public.web_installs w where w.platform = 'android'
                      and not exists (select 1 from public.app_devices d where d.device_id = w.device_id)),
    'ratings', (select count(*) from public.app_ratings),
    'average', (select round(avg(stars), 1) from public.app_ratings)
  );
end $$;

-- Main admin: the proof behind the numbers (as in 59, each visit also says if it came from a room's QR code)
create or replace function public.site_details() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_superadmin() then raise exception 'Only the main admin can see this.'; end if;
  return jsonb_build_object(
    'downloads', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', d.id, 'userId', d.user_id, 'role', d.role, 'source', d.source, 'device', d.device, 'phoneCode', left(d.device_id, 8),
        'firstAt', d.first_at, 'lastAt', d.last_at, 'name', p.full_name, 'phone', p.phone,
        'email', case when p.email like '%@phone-signin.example.com' then null else p.email end,
        'tenantId', (select t.id from public.tenants t where t.user_id = d.user_id order by t.property_id is null limit 1)
      ) order by d.first_at desc)
      from (select * from public.app_devices order by first_at desc limit 200) d
      left join public.profiles p on p.id = d.user_id
    ), '[]'),
    'visits', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', v.id, 'at', v.at, 'signedInAt', v.signed_in_at, 'system', v.system, 'device', v.device,
        'userId', v.user_id, 'role', v.role, 'name', p.full_name, 'via', v.via,
        'tenantId', (select t.id from public.tenants t where t.user_id = v.user_id order by t.property_id is null limit 1)
      ) order by v.at desc, v.id desc)
      from (select * from public.site_visits order by at desc, id desc limit 200) v
      left join public.profiles p on p.id = v.user_id
    ), '[]'),
    'installed', coalesce((
      select jsonb_agg(jsonb_build_object('code', left(w.device_id, 8), 'at', w.first_seen, 'lastAt', w.last_seen) order by w.first_seen desc)
      from (select * from public.web_installs w where w.platform = 'android'
            and not exists (select 1 from public.app_devices d where d.device_id = w.device_id)
            order by first_seen desc limit 100) w
    ), '[]')
  );
end $$;

revoke execute on function public.site_stats(), public.site_details() from public, anon;
grant execute on function public.site_stats(), public.site_details() to authenticated;

-- ────────────── 71_room_stickers.sql ──────────────

-- 71 · QR stickers: the main admin prints BLANK QR stickers in batches of 200, then gives each one a room by scanning it
--      (safe to run again; no data is deleted)
--
--  • A batch is made only by the server, after the main admin typed the 10-digit code that was emailed to the owner
--    (server/roomStickers.js → admin_make_stickers). Its PDF downloads straight away. Each sticker is the QR code,
--    "Scan to connect to this room" and its own 8-digit code: nothing else is printed on it.
--  • A blank sticker does nothing yet: scanning it says so. The main admin scans it on the QR stickers page and types
--    the room's name to pick the room (admin_set_sticker). The room's code becomes the sticker's code and the sticker is
--    LOCKED to that room: moving it to another room needs the 8-digit code emailed to the owner (database/73). Only a
--    room without a QR code can get one.
--  • The landlord sees the room's details (what a tenant sees after scanning) on the room's page and can change them.
--  • Replacing a room's sticker needs the 20-digit code emailed to the owner (server/roomCodes.js →
--    admin_release_room_code): the old sticker stops working for good and the room can be given a new blank sticker.
--  • A sticker whose room is deleted becomes blank again, so it can be given another room.

create table if not exists public.room_sticker_batches (
  id int generated always as identity primary key,
  size int not null check (size between 1 and 500),
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.room_stickers (
  code text primary key check (code ~ '^[1-9][0-9]{7}$'),
  batch_id int not null references public.room_sticker_batches (id) on delete cascade,
  seq int not null, -- 1 … 200 in its batch
  property_id uuid references public.properties (id) on delete set null, -- set = locked to that room
  assigned_at timestamptz,
  assigned_by uuid references auth.users (id) on delete set null,
  retired_at timestamptz, -- replaced: never works again
  unique (batch_id, seq)
);
create unique index if not exists room_stickers_property_key on public.room_stickers (property_id) where property_id is not null;
create index if not exists room_stickers_batch_idx on public.room_stickers (batch_id, seq);

-- Only the main admin can read them; nobody writes them except the functions below
alter table public.room_sticker_batches enable row level security;
alter table public.room_stickers enable row level security;
drop policy if exists "sticker batches main admin read" on public.room_sticker_batches;
create policy "sticker batches main admin read" on public.room_sticker_batches for select to authenticated using (public.is_superadmin());
drop policy if exists "stickers main admin read" on public.room_stickers;
create policy "stickers main admin read" on public.room_stickers for select to authenticated using (public.is_superadmin());
revoke all on public.room_sticker_batches, public.room_stickers from public, anon, authenticated;
grant select on public.room_sticker_batches, public.room_stickers to authenticated;
grant all on public.room_sticker_batches, public.room_stickers to service_role;

-- Codes of stickers that were deleted (database/72): never given out again, so a deleted sticker that is still
-- printed somewhere can never start working by chance
create table if not exists public.room_codes_retired (
  code text primary key,
  retired_at timestamptz not null default now()
);
alter table public.room_codes_retired enable row level security; -- no policies: closed to the app
revoke all on public.room_codes_retired from public, anon, authenticated;
grant all on public.room_codes_retired to service_role;

-- A free 8-digit code: not used by any house, room or sticker, now or before. Only for the functions below.
create or replace function public.new_room_code() returns text
language plpgsql volatile security definer set search_path = '' as $$
declare
  b bytea;
  c text;
begin
  loop
    b := extensions.gen_random_bytes(4);
    c := (10000000 + ((get_byte(b, 0)::bigint << 24) | (get_byte(b, 1) << 16) | (get_byte(b, 2) << 8) | get_byte(b, 3)) % 90000000)::text;
    exit when not exists (select 1 from public.properties where room_code = c)
          and not exists (select 1 from public.room_stickers where code = c)
          and not exists (select 1 from public.room_codes_retired where code = c);
  end loop;
  return c;
end $$;
revoke execute on function public.new_room_code() from public, anon, authenticated;

-- Earlier ways of making codes: replaced by stickers
drop function if exists public.admin_create_room_codes(uuid);
drop function if exists public.admin_change_room_code(uuid, uuid);

-- ── Server only, after the right 10-digit code: a batch of blank stickers → { batch, createdAt, codes } ──
create or replace function public.admin_make_stickers(p_count int, p_actor uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_batch int;
  v_at timestamptz;
  v_codes text[] := '{}';
  c text;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'superadmin') then
    raise exception 'Only the main admin can do this.';
  end if;
  if p_count is null or p_count < 1 or p_count > 500 then raise exception 'A batch has 1 to 500 stickers.'; end if;
  insert into public.room_sticker_batches (size, created_by) values (p_count, p_actor) returning id, created_at into v_batch, v_at;
  for i in 1 .. p_count loop
    c := public.new_room_code();
    insert into public.room_stickers (code, batch_id, seq) values (c, v_batch, i);
    v_codes := v_codes || c;
  end loop;
  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (p_actor, 'room_stickers.make', 'sticker_batch', null, format('Made batch %s: %s blank QR stickers', v_batch, p_count));
  return jsonb_build_object('batch', v_batch, 'createdAt', v_at, 'codes', to_jsonb(v_codes));
end $$;
revoke execute on function public.admin_make_stickers(int, uuid) from public, anon, authenticated;
grant execute on function public.admin_make_stickers(int, uuid) to service_role;

-- ── Main admin: give a blank sticker its room. After this it is locked to that room. → { roomCode, roomCodeAt } ──
create or replace function public.admin_set_sticker(p_code text, p_property_id uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_code text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
  s record;
  p record;
  v_at timestamptz;
begin
  perform public.admin_require();
  select * into s from public.room_stickers where code = v_code for update;
  if not found then raise exception 'This QR code is not a Renta sticker.'; end if;
  if s.retired_at is not null then raise exception 'This sticker was replaced and no longer works. Use another one.'; end if;
  if s.property_id is not null then raise exception 'This sticker is already locked to a room.'; end if;

  select id, name, room_code into p from public.properties where id = p_property_id for update;
  if not found then raise exception 'House or room not found.'; end if;
  if p.room_code is not null then raise exception '% already has a QR code.', p.name; end if;

  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code = s.code where id = p.id returning room_code_at into v_at;
  perform set_config('renta.room_code', 'off', true);
  update public.room_stickers set property_id = p.id, assigned_at = now(), assigned_by = auth.uid() where code = s.code;
  perform public.admin_log('room_stickers.set', 'property', p.id, format('Put QR sticker %s of batch %s on %s', s.seq, s.batch_id, p.name));
  return jsonb_build_object('roomCode', s.code, 'roomCodeAt', v_at);
end $$;
revoke execute on function public.admin_set_sticker(text, uuid) from public, anon;
grant execute on function public.admin_set_sticker(text, uuid) to authenticated;

-- ── Server only, after the right 20-digit code: the room's sticker stops working; the room can get a new one ──
create or replace function public.admin_release_room_code(p_property_id uuid, p_actor uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  p record;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'superadmin') then
    raise exception 'Only the main admin can do this.';
  end if;
  select id, name, room_code into p from public.properties where id = p_property_id for update;
  if not found then raise exception 'House or room not found.'; end if;
  if p.room_code is null then raise exception 'This place has no QR code yet.'; end if;
  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code = null where id = p.id;
  perform set_config('renta.room_code', 'off', true);
  update public.room_stickers set property_id = null, retired_at = now() where code = p.room_code or property_id = p.id;
  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (p_actor, 'room_stickers.replace', 'property', p.id, format('Took the QR sticker off %s (the old one no longer works)', p.name));
end $$;
revoke execute on function public.admin_release_room_code(uuid, uuid) from public, anon, authenticated;
grant execute on function public.admin_release_room_code(uuid, uuid) to service_role;

-- ── 10-digit codes for making a batch, emailed to the owner (server only; only a hash of each) ──
create table if not exists public.room_sticker_requests (
  requested_by uuid primary key references auth.users (id) on delete cascade,
  code_hash text not null,
  expires_at timestamptz not null,
  attempts int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.room_sticker_requests enable row level security; -- no policies: closed to the app
revoke all on public.room_sticker_requests from public, anon, authenticated;
grant all on public.room_sticker_requests to service_role;

-- ────────────── 72_stickers_fresh_start.sql ──────────────

-- 72 · QR stickers start fresh: every sticker made so far is switched off and deleted
--      (safe to run again: the clean-up below runs ONCE, the first time; later runs change nothing)
--
--  • Every sticker made so far (all downloaded batches) is DELETED, with its batch. Scanning one of them afterwards
--    says the sticker no longer works; it can never work again (its code is kept in room_codes_retired, so no new
--    sticker is ever given the same code).
--  • No room has a code any more: a room only gets one when a sticker from a NEW batch is registered for it on the
--    QR stickers page (database/71). Batches are numbered from 1 again.
--  • The houses and rooms, their tenants and payments are not touched.

-- Things that must happen only once, and when they happened
create table if not exists public.renta_once (
  name text primary key,
  ran_at timestamptz not null default now()
);
alter table public.renta_once enable row level security; -- no policies: closed to the app
revoke all on public.renta_once from public, anon, authenticated;
grant all on public.renta_once to service_role;

do $$
declare
  v_rooms int;
  v_stickers int;
  v_batches int;
begin
  if exists (select 1 from public.renta_once where name = 'stickers_deleted') then
    return;
  end if;

  -- Their codes never work again, and are never given out again
  insert into public.room_codes_retired (code)
  select code from public.room_stickers
  union
  select room_code from public.properties where room_code is not null
  on conflict (code) do nothing;

  -- No room has a code any more
  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code = null where room_code is not null;
  get diagnostics v_rooms = row_count;
  perform set_config('renta.room_code', 'off', true);

  -- Every sticker and batch made so far is deleted
  select count(*) into v_stickers from public.room_stickers;
  select count(*) into v_batches from public.room_sticker_batches;
  delete from public.room_code_changes;
  delete from public.room_sticker_requests;
  delete from public.room_stickers;
  delete from public.room_sticker_batches;
  alter table public.room_sticker_batches alter column id restart with 1;

  insert into public.renta_once (name) values ('stickers_deleted');
  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (null, 'room_stickers.fresh_start', 'sticker_batch', null,
    format('QR stickers start fresh: deleted %s sticker%s in %s batch%s; %s room%s no longer %s a code',
      v_stickers, case when v_stickers = 1 then '' else 's' end, v_batches, case when v_batches = 1 then '' else 'es' end,
      v_rooms, case when v_rooms = 1 then '' else 's' end, case when v_rooms = 1 then 'has' else 'have' end));
end $$;

-- ────────────── 73_sticker_download_and_move.sql ──────────────

-- 73 · a sticker's download and moving it to another room each need a code emailed to the owner · sticker 1 works again
--      (safe to run again; no data is deleted)
--
--  • Download one registered sticker (its PDF): a 10-digit code is emailed to the owner first (server/roomStickers.js).
--  • Change a sticker's room: an 8-digit code is emailed to the owner first, for that sticker and that new room only.
--    The sticker keeps its code; the new room gets it and the old room no longer has a sticker (admin_move_sticker).
--  • Sticker 1 of batch 1 was switched off with "Replace sticker": it works again, on the room it was on (ONCE, the first
--    time this file runs; if that room has been given another sticker since, it becomes blank and can be registered).

-- ── Codes for a download or a move (server only; only a hash of each) ──
create table if not exists public.room_sticker_checks (
  requested_by uuid not null references auth.users (id) on delete cascade,
  purpose text not null check (purpose in ('download', 'move')),
  target text not null, -- the sticker's code (a move: "<code>><new room id>")
  code_hash text not null,
  expires_at timestamptz not null,
  attempts int not null default 0,
  created_at timestamptz not null default now(),
  primary key (requested_by, purpose)
);
alter table public.room_sticker_checks enable row level security; -- no policies: closed to the app
revoke all on public.room_sticker_checks from public, anon, authenticated;
grant all on public.room_sticker_checks to service_role;

-- ── Server only, after the right 8-digit code: the sticker moves to another room → { roomCode, roomCodeAt, propertyId, fromId } ──
create or replace function public.admin_move_sticker(p_code text, p_property_id uuid, p_actor uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_code text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
  s record;
  a record;
  b record;
  v_at timestamptz;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'superadmin') then
    raise exception 'Only the main admin can do this.';
  end if;
  select * into s from public.room_stickers where code = v_code for update;
  if not found then raise exception 'This QR code is not a Renta sticker.'; end if;
  if s.retired_at is not null then raise exception 'This sticker was replaced and no longer works.'; end if;
  select id, name into a from public.properties where room_code = v_code for update;
  if not found then raise exception 'This sticker has no room yet. Scan it to register it.'; end if;
  select id, name, room_code into b from public.properties where id = p_property_id for update;
  if not found then raise exception 'House or room not found.'; end if;
  if b.id = a.id then raise exception 'The sticker is already on %.', b.name; end if;
  if b.room_code is not null then raise exception '% already has a QR code.', b.name; end if;

  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code = null where id = a.id;
  update public.properties set room_code = v_code where id = b.id returning room_code_at into v_at;
  perform set_config('renta.room_code', 'off', true);
  update public.room_stickers set property_id = b.id, assigned_at = now(), assigned_by = p_actor where code = v_code;
  delete from public.room_code_changes where property_id = a.id; -- a replace that was waiting for the old room

  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (p_actor, 'room_stickers.move', 'property', b.id,
    format('Moved QR sticker %s of batch %s from %s to %s', s.seq, s.batch_id, a.name, b.name));
  return jsonb_build_object('roomCode', v_code, 'roomCodeAt', v_at, 'propertyId', b.id, 'fromId', a.id);
end $$;
revoke execute on function public.admin_move_sticker(text, uuid, uuid) from public, anon, authenticated;
grant execute on function public.admin_move_sticker(text, uuid, uuid) to service_role;

-- ── Sticker 1 of batch 1 works again (once) ──
do $$
declare
  s record;
  v_room uuid;
  v_by uuid;
  v_name text;
begin
  if exists (select 1 from public.renta_once where name = 'sticker_1_back') then
    return;
  end if;
  insert into public.renta_once (name) values ('sticker_1_back');

  select * into s from public.room_stickers where batch_id = 1 and seq = 1 and retired_at is not null for update;
  if not found then return; end if;

  -- The room it was on: the last time it was registered (after its batch was made)
  select x.target_id, x.actor into v_room, v_by
  from public.admin_audit x
  where x.action = 'room_stickers.set'
    and x.summary like format('Put QR sticker %s of batch %s on %%', s.seq, s.batch_id)
    and x.created_at >= (select created_at from public.room_sticker_batches where id = s.batch_id)
  order by x.created_at desc
  limit 1;

  update public.room_stickers set retired_at = null, property_id = null, assigned_at = null, assigned_by = null where code = s.code;
  delete from public.room_codes_retired where code = s.code;

  if v_room is not null and exists (select 1 from public.properties where id = v_room and room_code is null) then
    perform set_config('renta.room_code', 'on', true);
    update public.properties set room_code = s.code where id = v_room returning name into v_name;
    perform set_config('renta.room_code', 'off', true);
    update public.room_stickers set property_id = v_room, assigned_at = now(), assigned_by = v_by where code = s.code;
  end if;

  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (null, 'room_stickers.restore', 'property', v_room,
    case when v_name is not null then format('QR sticker %s of batch %s works again, on %s', s.seq, s.batch_id, v_name)
         else format('QR sticker %s of batch %s works again (blank: register it for a room)', s.seq, s.batch_id) end);
end $$;

-- ────────────── 74_sticker_unassign.sql ──────────────

-- 74 · take the room off a QR sticker (the sticker is blank again) after a 6-digit code emailed to the owner
--      (safe to run again; no room, tenant or payment is deleted)
--
--  • Sticker details → "Remove room": a 6-digit code is emailed to the owner first (server/roomStickers.js).
--  • Once the right code is entered the room no longer has a sticker, and the sticker is blank: scanning it again
--    registers it for any room. The room itself keeps its tenants, payments and everything else.

-- ── Codes can now also be for taking a room off a sticker ──
alter table public.room_sticker_checks drop constraint if exists room_sticker_checks_purpose_check;
alter table public.room_sticker_checks
  add constraint room_sticker_checks_purpose_check check (purpose in ('download', 'move', 'unassign'));

-- ── Server only, after the right 6-digit code: the sticker is blank again → { fromId } ──
create or replace function public.admin_unassign_sticker(p_code text, p_actor uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_code text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
  s record;
  a record;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'superadmin') then
    raise exception 'Only the main admin can do this.';
  end if;
  select * into s from public.room_stickers where code = v_code for update;
  if not found then raise exception 'This QR code is not a Renta sticker.'; end if;
  if s.retired_at is not null then raise exception 'This sticker was replaced and no longer works.'; end if;
  select id, name into a from public.properties where room_code = v_code for update;
  if not found then raise exception 'This sticker has no room. It is already blank.'; end if;

  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code = null where id = a.id;
  perform set_config('renta.room_code', 'off', true);
  update public.room_stickers set property_id = null, assigned_at = null, assigned_by = null where code = v_code;
  delete from public.room_code_changes where property_id = a.id; -- a replace that was waiting for this room

  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (p_actor, 'room_stickers.unassign', 'property', a.id,
    format('Took QR sticker %s of batch %s off %s: it is blank again', s.seq, s.batch_id, a.name));
  return jsonb_build_object('fromId', a.id);
end $$;
revoke execute on function public.admin_unassign_sticker(text, uuid) from public, anon, authenticated;
grant execute on function public.admin_unassign_sticker(text, uuid) to service_role;

-- ────────────── 75_google_sign_in.sql ──────────────

-- 75 · Continue with Google (safe to run again; no data is changed or deleted)
--
--  Supabase Auth stays the only list of users and the only sign-in system. This only remembers which Google account
--  belongs to which Renta account, checked by the server (server/googleAuth.js), never by the browser.
--
--  • google_identities: one Google account per Renta account, found by Google's permanent id (google_sub), never by
--    the email alone. Written only by the server. Each person can read their own row (Settings → Account).
--  • google_token_uses: each Google sign-in token works once (a copied token can't be used again). Server only.
--  • profiles.auth_provider: how the account was made ('email' = email and password, or registered by the main admin /
--    a landlord; 'google' = Continue with Google). profiles.avatar_url: the Google picture, set only when empty, so a
--    picture chosen later is never replaced. Neither can be changed from the app (08 lets users edit only name + phone).
--  • sign_in_methods(): whether the account has a password and which Google account is linked. A Google-only account
--    can't unlink Google (it would have no way to sign in).

create table if not exists public.google_identities (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  google_sub text not null,
  google_email text not null,
  email_verified boolean not null default false,
  picture_url text,
  linked_at timestamptz not null default now(),
  last_login_at timestamptz
);
create unique index if not exists google_identities_sub_key on public.google_identities (google_sub);
do $$ begin
  alter table public.google_identities add constraint google_identities_sub_check check (google_sub ~ '^[A-Za-z0-9_-]{1,255}$');
exception when duplicate_object then null; end $$;

alter table public.google_identities enable row level security;
revoke all on public.google_identities from public, anon, authenticated;
grant select on public.google_identities to authenticated;
grant all on public.google_identities to service_role;
drop policy if exists "google identity own" on public.google_identities;
create policy "google identity own" on public.google_identities for select to authenticated using (user_id = auth.uid());

create table if not exists public.google_token_uses (
  token_hash text primary key,
  expires_at timestamptz not null
);
alter table public.google_token_uses enable row level security;
revoke all on public.google_token_uses from public, anon, authenticated;
grant all on public.google_token_uses to service_role;

alter table public.profiles add column if not exists auth_provider text not null default 'email';
alter table public.profiles add column if not exists avatar_url text;
do $$ begin
  alter table public.profiles add constraint profiles_auth_provider_check check (auth_provider in ('email', 'google'));
exception when duplicate_object then null; end $$;

-- { password: true|false, google: { email, linkedAt } | null }
create or replace function public.sign_in_methods(p_user uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'password', coalesce((select coalesce(u.encrypted_password, '') <> '' from auth.users u where u.id = p_user), false),
    'google', (select jsonb_build_object('email', g.google_email, 'linkedAt', g.linked_at)
               from public.google_identities g where g.user_id = p_user)
  );
$$;
revoke execute on function public.sign_in_methods(uuid) from public, anon, authenticated;
grant execute on function public.sign_in_methods(uuid) to service_role;

create or replace function public.my_sign_in_methods() returns jsonb
language sql stable security definer set search_path = '' as $$
  select public.sign_in_methods(auth.uid());
$$;
revoke execute on function public.my_sign_in_methods() from public, anon;
grant execute on function public.my_sign_in_methods() to authenticated;

-- ────────────── 76_sticker_remove_reason.sql ──────────────

-- 76 · "Remove room" from a QR sticker: WHY, and can the sticker still be used?
--      (safe to run again; no room, tenant or payment is deleted)
--
--  • The 6-digit code emailed to the owner is checked FIRST (database/74). Only then does the main admin choose:
--      1. why the room is coming off the sticker: from a list they can search, or "Other" and type it. A typed reason
--         joins the list for next time (room_sticker_reasons).
--      2. can the sticker still be used?
--           yes → the room comes off and the sticker is blank: scanning it registers it for any room (as in 74)
--           no  → the room comes off and the sticker is DELETED: it never works again. Its code is kept in
--                 room_codes_retired (database/71), so no new sticker is ever given it, and scanning it says so.
--  • The reason and what was done are written in the activity log.
--  • Between the code and the choice the server keeps a one-time pass for 15 minutes (room_sticker_checks with
--    purpose 'unassign_ok'), so the emailed code is checked once and the choice can't be made without it.

-- ── The pass between the code and the choice ──
alter table public.room_sticker_checks drop constraint if exists room_sticker_checks_purpose_check;
alter table public.room_sticker_checks
  add constraint room_sticker_checks_purpose_check check (purpose in ('download', 'move', 'unassign', 'unassign_ok'));

-- ── Reasons a room comes off a sticker ──
create table if not exists public.room_sticker_reasons (
  id uuid primary key default gen_random_uuid(),
  label text not null check (char_length(label) between 3 and 120),
  custom boolean not null default true, -- typed by the main admin ("Other"), not one of the list below
  position int, -- the order of the list below
  uses int not null default 0,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create unique index if not exists room_sticker_reasons_label_key on public.room_sticker_reasons (lower(label));

alter table public.room_sticker_reasons enable row level security;
drop policy if exists "sticker reasons main admin read" on public.room_sticker_reasons;
create policy "sticker reasons main admin read" on public.room_sticker_reasons for select to authenticated using (public.is_superadmin());
revoke all on public.room_sticker_reasons from public, anon, authenticated;
grant select on public.room_sticker_reasons to authenticated;
grant all on public.room_sticker_reasons to service_role;

insert into public.room_sticker_reasons (label, custom, position) values
  ('Torn or damaged', false, 1),
  ('Faded or hard to scan', false, 2),
  ('Peeled off or fell off the wall', false, 3),
  ('Lost or missing', false, 4),
  ('Stolen', false, 5),
  ('Painted over or covered', false, 6),
  ('Water, sun or weather damage', false, 7),
  ('Printed badly: the QR code does not scan', false, 8),
  ('Stuck on the wrong door', false, 9),
  ('Registered to the wrong room by mistake', false, 10),
  ('Moving it to another room', false, 11),
  ('Room renovated or repainted', false, 12),
  ('Room merged, split or rebuilt', false, 13),
  ('Room no longer rented out', false, 14),
  ('House sold or demolished', false, 15),
  ('Landlord asked for it to be removed', false, 16),
  ('Landlord left Renta UG', false, 17),
  ('Tenant removed or damaged it', false, 18),
  ('Used for testing', false, 19)
on conflict do nothing;

-- ── Server only, after the 6-digit code: take the room off, keep the sticker blank or delete it → { fromId, kept } ──
create or replace function public.admin_remove_sticker_room(p_code text, p_actor uuid, p_reason text, p_keep boolean)
returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_code text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
  v_reason text := regexp_replace(btrim(coalesce(p_reason, '')), '\s+', ' ', 'g');
  s record;
  a record;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'superadmin') then
    raise exception 'Only the main admin can do this.';
  end if;
  if char_length(v_reason) not between 3 and 120 then
    raise exception 'Choose why the room is coming off, or type the reason (3 to 120 characters).';
  end if;
  if p_keep is null then
    raise exception 'Choose whether the sticker can still be used.';
  end if;
  select * into s from public.room_stickers where code = v_code for update;
  if not found then raise exception 'This QR code is not a Renta sticker.'; end if;
  if s.retired_at is not null then raise exception 'This sticker was replaced and no longer works.'; end if;
  select id, name into a from public.properties where room_code = v_code for update;
  if not found then raise exception 'This sticker has no room. It is already blank.'; end if;

  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code = null where id = a.id;
  perform set_config('renta.room_code', 'off', true);
  delete from public.room_code_changes where property_id = a.id; -- a replace that was waiting for this room

  if p_keep then
    update public.room_stickers set property_id = null, assigned_at = null, assigned_by = null where code = v_code;
  else
    -- Never works again, and its code is never given to a new sticker
    insert into public.room_codes_retired (code) values (v_code) on conflict (code) do nothing;
    delete from public.room_stickers where code = v_code;
  end if;

  -- The reason joins the list, or is counted once more
  insert into public.room_sticker_reasons as r (label, custom, uses, created_by)
  values (v_reason, true, 1, p_actor)
  on conflict ((lower(label))) do update set uses = r.uses + 1;

  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (p_actor, case when p_keep then 'room_stickers.unassign' else 'room_stickers.delete' end, 'property', a.id,
    format('Took QR sticker %s of batch %s off %s: %s. Reason: %s', s.seq, s.batch_id, a.name,
      case when p_keep then 'it is blank again' else 'the sticker was deleted and never works again' end, v_reason));
  return jsonb_build_object('fromId', a.id, 'kept', p_keep);
end $$;
revoke execute on function public.admin_remove_sticker_room(text, uuid, text, boolean) from public, anon, authenticated;
grant execute on function public.admin_remove_sticker_room(text, uuid, text, boolean) to service_role;

-- ────────────── 77_receipt_saved_agreement_photos.sql ──────────────

-- 77 · "Download receipt" once per new payment + tenancy agreements as photos, for the whole stay
--      (safe to run again; no payment, receipt, tenant or agreement is deleted or changed)
--
--  1. Receipts: when the landlord or the tenant downloads the receipt of a payment, the database remembers it
--     (landlord_saved_at / tenant_saved_at on every receipt of that payment).
--       • Landlord, Payments list: a new confirmed payment shows a one-time "download receipt" button. It goes away
--         once the receipt is downloaded (the payment's own page always keeps its "Download receipt" button).
--       • Tenant, dashboard: a card asks them to download the receipt of their latest confirmed payment, until they do.
--     Payments made BEFORE this update count as downloaded already, so old payments show no button or card.
--     The browser still cannot write receipts (database/54): mark_receipt_saved() does it, for the caller's own side
--     only (landlord → landlord_saved_at, tenant → tenant_saved_at).
--  2. Tenancy agreements: a photo (from the phone or taken with the camera), no start / end dates typed. The
--     agreement runs for the tenant's stay: from moving into the room until they are removed. So:
--       • new uploads: photos only (JPG, PNG, WebP). Agreements already uploaded (PDFs too) still open.
--       • no more reminders from typed end dates (agreement_reminders() now sends nothing). Dates already saved are
--         kept in the table but are no longer used or shown.
--     Who can open an agreement is unchanged (database/65): the landlord who uploaded it and the tenant it is for.

-- ── 1. Receipts downloaded ──
-- Added with "now" so every receipt that exists today counts as downloaded; new receipts start empty (null).
-- (When the column already exists, nothing here runs again: receipts are never re-marked.)
alter table public.payment_receipts add column if not exists landlord_saved_at timestamptz default now();
alter table public.payment_receipts alter column landlord_saved_at drop default;
alter table public.payment_receipts add column if not exists tenant_saved_at timestamptz default now();
alter table public.payment_receipts alter column tenant_saved_at drop default;

-- Mark one payment's receipt as downloaded. p_receipt_id: any one of its receipts. The whole payment is marked:
-- every receipt saved in the same moment for the same tenant (the same rule as reverse_payment, database/63).
-- Returns how many receipts were marked (0 when it was already marked, or for the main admin).
create or replace function public.mark_receipt_saved(p_receipt_id uuid) returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  r0 public.payment_receipts%rowtype;
  v_n int := 0;
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = '42501';
  end if;
  select * into r0 from public.payment_receipts where id = p_receipt_id;
  if not found then
    return 0;
  end if;

  if public.is_landlord() and r0.landlord_id = me then
    update public.payment_receipts set landlord_saved_at = now()
    where tenant_id = r0.tenant_id and created_at = r0.created_at and received_at = r0.received_at
      and landlord_saved_at is null;
    get diagnostics v_n = row_count;
  elsif r0.tenant_id = public.my_tenant_id() then
    update public.payment_receipts set tenant_saved_at = now()
    where tenant_id = r0.tenant_id and created_at = r0.created_at and received_at = r0.received_at
      and tenant_saved_at is null;
    get diagnostics v_n = row_count;
  elsif public.is_superadmin() then
    return 0; -- the main admin's downloads mark nothing
  else
    raise exception 'This receipt is not yours.' using errcode = '42501';
  end if;
  return v_n;
end $$;
revoke execute on function public.mark_receipt_saved(uuid) from public, anon;
grant execute on function public.mark_receipt_saved(uuid) to authenticated;

-- ── 2. Tenancy agreements: photos, for the whole stay ──
update storage.buckets
set allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp']
where id = 'agreements';

-- No reminders from typed end dates any more (the server still calls this every minute: it now sends nothing)
create or replace function public.agreement_reminders() returns int
language sql volatile security definer set search_path = '' as $$
  select 0;
$$;
revoke execute on function public.agreement_reminders() from public, anon, authenticated;
grant execute on function public.agreement_reminders() to service_role;

-- ────────────── 78_report_reminders.sql ──────────────

-- 78 · Reminders to download the records (safe to run again; no data is changed or deleted)
--
--  Two messages in the landlord's inbox (staff_notifications, type 'report'; they also arrive as push notifications):
--   • every month, from the 1st: "Download your November 2026 payments". Opens Payments with that month chosen
--     (/landlord/payments?month=2026-11), where ⋮ → Download list makes the PDF.
--   • every year, from 1 January: "Download your 2026 general report". Opens Reports with the download for that
--     year (/landlord/reports?report=2026).
--  Only landlords who can open those pages (subscription running, or the free account) and who have something
--  for that month / year. Each landlord gets each one once (the link is the key), so running this again, or the job
--  running every day, never sends it twice. Sent in the first week of the month (the first two weeks of January),
--  so a day the job missed is made up the next morning.

create or replace function public.send_report_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_today date := public.kampala_today();
  v_month date := (date_trunc('month', v_today) - interval '1 month')::date; -- the month that just ended
  v_period text := to_char(v_month, 'YYYY-MM');
  v_month_name text := to_char(v_month, 'FMMonth YYYY');
  v_year int := extract(year from v_today)::int - 1; -- the year that just ended
  v_url text;
  n integer := 0;
  k integer;
begin
  -- Monthly: last month's rent charges and payments
  if extract(day from v_today) <= 7 then
    v_url := '/landlord/payments?month=' || v_period;
    insert into public.staff_notifications (user_id, type, title, body, url)
    select p.id, 'report',
      format('Download your %s payments', v_month_name),
      format('%s has ended: %s rent charge%s, %s collected. Keep a copy for your records: open Payments (%s is already chosen), tap ⋮ at the top right, then Download list.',
        to_char(v_month, 'FMMonth'), s.charges, case when s.charges = 1 then '' else 's' end, public.ugx(s.collected), v_month_name),
      v_url
    from public.profiles p
    cross join lateral (
      select count(*)::int as charges, coalesce(sum(c.amount_paid), 0)::bigint as collected
      from public.payments c
      where c.landlord_id = p.id and c.period = v_period
    ) s
    where p.role = 'landlord' and p.active
      and (p.subscription_exempt or coalesce(p.subscription_until >= v_today, false))
      and s.charges > 0
      and not exists (
        select 1 from public.staff_notifications x
        where x.user_id = p.id and x.type = 'report' and x.url = v_url
      );
    get diagnostics k = row_count;
    n := n + k;
  end if;

  -- Yearly: last year's general report
  if extract(month from v_today) = 1 and extract(day from v_today) <= 14 then
    v_url := '/landlord/reports?report=' || v_year;
    insert into public.staff_notifications (user_id, type, title, body, url)
    select p.id, 'report',
      format('Download your %s general report', v_year),
      format('%s has ended: %s rent charge%s, %s collected in the year. Download the general report (every rent charge, payment and utility fee of %s in one PDF) and keep it safe.',
        v_year, s.charges, case when s.charges = 1 then '' else 's' end, public.ugx(s.collected), v_year),
      v_url
    from public.profiles p
    cross join lateral (
      select count(*)::int as charges, coalesce(sum(c.amount_paid), 0)::bigint as collected
      from public.payments c
      where c.landlord_id = p.id and c.period like v_year || '-%'
    ) s
    where p.role = 'landlord' and p.active
      and (p.subscription_exempt or coalesce(p.subscription_until >= v_today, false))
      and s.charges > 0
      and not exists (
        select 1 from public.staff_notifications x
        where x.user_id = p.id and x.type = 'report' and x.url = v_url
      );
    get diagnostics k = row_count;
    n := n + k;
  end if;

  return n;
end $$;
revoke execute on function public.send_report_reminders() from public, anon, authenticated;
grant execute on function public.send_report_reminders() to service_role;

-- Every morning at 05:00 UTC = 08:00 in Kampala
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'renta-report-reminders';
    perform cron.schedule('renta-report-reminders', '0 5 * * *', 'select public.send_report_reminders()');
  end if;
exception when others then null;
end $$;

-- ────────────── 79_utilities.sql ──────────────

-- 79 · utilities: water, electricity, garbage collection… that a landlord charges on top of rent
--      (safe to run again; no data is deleted)
--
--  • utilities: what a landlord charges (name, the amount, how often: every day, week, month, 3 months, 6 months or
--    year; the ways tenants may pay: mobile money, bank, cash) and who pays it: every tenant, or only the tenants of
--    some rentals / houses. A month is always 30 days and a year 360, as for rent (database/52, 53). Paused: nobody is
--    asked to pay it; turned on again, tenants pay from that day (the paused days are not owed).
--  • utility_payments: one payment of any amount of one utility. The amount pays for whole days (UGX 45,000 of
--    UGX 30,000 a month = 45 days): the oldest days not paid yet, from the day the utility started or the tenant moved
--    in, whichever is later; never more than a year ahead (covers: 'YYYY-MM-DD/YYYY-MM-DD' ranges, days: how many;
--    periods: the months they touch). Like rent (database/41, 68): a tenant's payment waits for the landlord to confirm
--    it; a payment the landlord records counts at once.
--  • Notifications (type 'utility'): the tenant when a utility is added, its amount or how often changes, or it is turned on
--    again, and when their payment is sent, confirmed, recorded or not confirmed; the landlord's inbox when a tenant
--    sends or cancels one.
--  • Receipts are downloaded like rent receipts: the landlord's Records list and the tenant's Payments list show a
--    one-time button on a new payment (landlord_saved_at / tenant_saved_at, as in database/77).
--  • The browser only reads these tables; every change goes through the functions below. The main admin reads all.

-- ── Tables ──
create table if not exists public.utilities (
  id uuid primary key default gen_random_uuid(),
  landlord_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null,
  amount bigint not null, -- for one period (frequency)
  frequency text not null default 'monthly', -- daily | weekly | monthly | quarterly | half_yearly | yearly
  methods text[] not null default array['mobile_money', 'cash'],
  rental_ids uuid[] not null default '{}', -- only these rentals' rooms (with property_ids; both empty = every tenant)
  property_ids uuid[] not null default '{}', -- only these houses / rooms
  note text,
  active boolean not null default true,
  starts_on date not null default public.kampala_today(), -- days are owed from this day
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.utilities add column if not exists frequency text not null default 'monthly';
create index if not exists utilities_landlord_idx on public.utilities (landlord_id);
alter table public.utilities drop constraint if exists utilities_frequency_check;
alter table public.utilities add constraint utilities_frequency_check
  check (frequency in ('daily', 'weekly', 'monthly', 'quarterly', 'half_yearly', 'yearly'));
alter table public.utilities drop constraint if exists utilities_name_length;
alter table public.utilities add constraint utilities_name_length check (char_length(name) between 2 and 60);
alter table public.utilities drop constraint if exists utilities_amount_range;
alter table public.utilities add constraint utilities_amount_range check (amount between 100 and 50000000);
alter table public.utilities drop constraint if exists utilities_methods_check;
alter table public.utilities add constraint utilities_methods_check
  check (cardinality(methods) between 1 and 3 and methods <@ array['mobile_money', 'bank', 'cash']);
alter table public.utilities drop constraint if exists utilities_note_length;
alter table public.utilities add constraint utilities_note_length check (note is null or char_length(note) <= 300);

create table if not exists public.utility_payments (
  id uuid primary key default gen_random_uuid(),
  utility_id uuid not null references public.utilities (id), -- a utility with payments is never deleted
  landlord_id uuid not null references auth.users (id) on delete cascade,
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  utility_name text not null, -- as it was named when paid (the receipt keeps it)
  amount bigint not null,
  periods text[] not null, -- the months the days it pays for touch, 'YYYY-MM'
  covers text[], -- the days it pays for: 'YYYY-MM-DD/YYYY-MM-DD' (first and last day, both paid), oldest first
  days int, -- how many days it pays for
  method text not null,
  network text,
  payer_phone text,
  note text,
  paid_on date not null default public.kampala_today(),
  status text not null default 'pending',
  submitted_by uuid,
  submitted_role text not null,
  reviewed_by uuid,
  reviewed_role text,
  reviewed_at timestamptz,
  reject_reason text,
  landlord_saved_at timestamptz,
  tenant_saved_at timestamptz,
  created_at timestamptz not null default now()
);
alter table public.utility_payments add column if not exists covers text[];
alter table public.utility_payments add column if not exists days int;
create index if not exists utility_payments_utility_idx on public.utility_payments (utility_id, tenant_id);
create index if not exists utility_payments_tenant_idx on public.utility_payments (tenant_id);
create index if not exists utility_payments_landlord_idx on public.utility_payments (landlord_id, created_at desc);
alter table public.utility_payments drop constraint if exists utility_payments_amount_range;
alter table public.utility_payments add constraint utility_payments_amount_range check (amount between 1 and 100000000);
alter table public.utility_payments drop constraint if exists utility_payments_periods_check;
alter table public.utility_payments add constraint utility_payments_periods_check check (cardinality(periods) >= 1);
alter table public.utility_payments drop constraint if exists utility_payments_days_check;
alter table public.utility_payments add constraint utility_payments_days_check check (days is null or days >= 1);
alter table public.utility_payments drop constraint if exists utility_payments_method_check;
alter table public.utility_payments add constraint utility_payments_method_check check (method in ('mobile_money', 'bank', 'cash'));
alter table public.utility_payments drop constraint if exists utility_payments_network_check;
alter table public.utility_payments add constraint utility_payments_network_check check (network is null or network in ('mtn', 'airtel'));
alter table public.utility_payments drop constraint if exists utility_payments_status_check;
alter table public.utility_payments add constraint utility_payments_status_check check (status in ('pending', 'confirmed', 'rejected', 'cancelled'));
alter table public.utility_payments drop constraint if exists utility_payments_role_check;
alter table public.utility_payments add constraint utility_payments_role_check check (submitted_role in ('tenant', 'landlord'));

-- ── Notifications: the 'utility' type (16 and 18 list it too, so re-running them never fails) ──
alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications add constraint notifications_type_check
  check (type in ('general', 'maintenance', 'payment', 'reminder', 'security', 'welcome', 'status', 'rent_due', 'utility'));

-- ── Helpers ──
-- Does a utility apply to a house / room? (no rentals and no houses chosen = every tenant)
create or replace function public.utility_applies(p_rental_ids uuid[], p_property_ids uuid[], p_property_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select p_property_id is not null and (
    (coalesce(cardinality(p_rental_ids), 0) = 0 and coalesce(cardinality(p_property_ids), 0) = 0)
    or p_property_id = any (coalesce(p_property_ids, '{}'))
    or exists (select 1 from public.properties p where p.id = p_property_id and p.rental_id = any (coalesce(p_rental_ids, '{}')))
  );
$$;
revoke execute on function public.utility_applies(uuid[], uuid[], uuid) from public, anon;
grant execute on function public.utility_applies(uuid[], uuid[], uuid) to authenticated, service_role;

-- How often → the days one amount pays for: a month is always 30 days and a year 360 (as rent: database/52, 53)
create or replace function public.utility_days(p_frequency text) returns int
language sql immutable set search_path = '' as $$
  select case p_frequency when 'daily' then 1 when 'weekly' then 7 when 'quarterly' then 90
    when 'half_yearly' then 180 when 'yearly' then 360 else 30 end;
$$;
-- "a day", "a week", "a month", "every 3 months", "every 6 months", "a year"
create or replace function public.utility_per_text(p_frequency text) returns text
language sql immutable set search_path = '' as $$
  select case p_frequency when 'daily' then 'a day' when 'weekly' then 'a week' when 'quarterly' then 'every 3 months'
    when 'half_yearly' then 'every 6 months' when 'yearly' then 'a year' else 'a month' end;
$$;

-- The days of whole months ('YYYY-MM'), months in a row joined: {2026-10, 2026-12, 2027-01} →
-- {2026-10-01/2026-10-31, 2026-12-01/2027-01-31} (payments made before days were counted)
create or replace function public.utility_month_covers(p_periods text[]) returns text[]
language sql stable set search_path = '' as $$
  with m as (
    select distinct to_date(x || '-01', 'YYYY-MM-DD') as d from unnest(coalesce(p_periods, '{}'::text[])) x
  ), g as (
    select d, d - make_interval(months => (row_number() over (order by d))::int) as grp from m
  ), r as (
    select min(d) as a, ((max(d) + interval '1 month')::date - 1) as b from g group by grp
  )
  select coalesce(array_agg(to_char(a, 'YYYY-MM-DD') || '/' || to_char(b, 'YYYY-MM-DD') order by a), '{}') from r;
$$;
-- How many days ranges hold
create or replace function public.utility_covers_days(p_covers text[]) returns int
language sql stable set search_path = '' as $$
  select coalesce(sum(split_part(c, '/', 2)::date - split_part(c, '/', 1)::date + 1), 0)::int
  from unnest(coalesce(p_covers, '{}'::text[])) c;
$$;
-- The days paid for, in full: "1 December 2026 – 14 January 2027" · one day: "13 December 2026" ·
-- apart: "1 October 2026 – 30 October 2026, 1 December 2026 – 30 December 2026"
create or replace function public.utility_covers_text(p_covers text[]) returns text
language sql stable set search_path = '' as $$
  select coalesce(string_agg(
    case when split_part(c, '/', 1) = split_part(c, '/', 2)
      then to_char(split_part(c, '/', 1)::date, 'FMDD FMMonth YYYY')
      else to_char(split_part(c, '/', 1)::date, 'FMDD FMMonth YYYY') || ' – ' || to_char(split_part(c, '/', 2)::date, 'FMDD FMMonth YYYY')
    end, ', ' order by c), '')
  from unnest(coalesce(p_covers, '{}'::text[])) c;
$$;

-- Payments made before days were counted: their days are their whole months
update public.utility_payments
set covers = public.utility_month_covers(periods), days = public.utility_covers_days(public.utility_month_covers(periods))
where covers is null and cardinality(periods) >= 1;

-- The first day a tenant owes a utility: the day it started, or the day they moved in, whichever is later
create or replace function public.utility_first_day(p_utility uuid, p_tenant uuid) returns date
language sql stable security definer set search_path = '' as $$
  select greatest(u.starts_on, coalesce(t.lease_start, (t.created_at at time zone 'Africa/Kampala')::date))
  from public.utilities u, public.tenants t
  where u.id = p_utility and t.id = p_tenant;
$$;
revoke execute on function public.utility_first_day(uuid, uuid) from public, anon, authenticated;

-- The days the next payment of p_days days pays for: the oldest days not paid (or waiting) yet, from the first day;
-- never past one year (365 days) from today. → 'YYYY-MM-DD/YYYY-MM-DD' ranges, oldest first
create or replace function public.utility_take_days(p_utility uuid, p_tenant uuid, p_days int) returns text[]
language plpgsql stable security definer set search_path = '' as $$
declare
  v_first date := public.utility_first_day(p_utility, p_tenant);
  v_at date;
  v_end date;
  v_left int := coalesce(p_days, 0);
  v_out text[] := '{}';
  r record;
begin
  if v_first is null then raise exception 'That utility was not found.'; end if;
  if v_left < 1 then raise exception 'That amount does not pay for one day. Enter more.'; end if;
  v_at := v_first;
  for r in
    select a, b from (
      select split_part(c, '/', 1)::date as a, split_part(c, '/', 2)::date as b
      from public.utility_payments x
      cross join lateral unnest(coalesce(x.covers, public.utility_month_covers(x.periods))) c
      where x.utility_id = p_utility and x.tenant_id = p_tenant and x.status in ('pending', 'confirmed')
    ) s
    where b >= v_first
    order by a, b
  loop
    exit when v_left = 0;
    if r.b < v_at then continue; end if;
    if r.a > v_at then
      v_end := least(r.a - 1, v_at + (v_left - 1));
      v_out := v_out || (to_char(v_at, 'YYYY-MM-DD') || '/' || to_char(v_end, 'YYYY-MM-DD'));
      v_left := v_left - (v_end - v_at + 1);
    end if;
    v_at := r.b + 1;
  end loop;
  if v_left > 0 then
    v_end := v_at + (v_left - 1);
    v_out := v_out || (to_char(v_at, 'YYYY-MM-DD') || '/' || to_char(v_end, 'YYYY-MM-DD'));
  end if;
  if v_end > public.kampala_today() + 365 then
    raise exception 'That pays up to %, more than a year ahead. Pay a smaller amount.', to_char(v_end, 'FMDD FMMonth YYYY');
  end if;
  return v_out;
end $$;
revoke execute on function public.utility_take_days(uuid, uuid, int) from public, anon, authenticated;

-- Made for whole months (before days were counted); nothing uses them now
drop function if exists public.utility_free_months(uuid, uuid, int);
drop function if exists public.utility_first_month(uuid, uuid);
drop function if exists public.utility_months_text(text[]);

-- "MTN Mobile Money", "Airtel Money", "mobile money", "bank", "cash"
create or replace function public.utility_method_text(p_method text, p_network text) returns text
language sql immutable set search_path = '' as $$
  select case
    when p_method = 'mobile_money' then coalesce(case p_network when 'mtn' then 'MTN Mobile Money' when 'airtel' then 'Airtel Money' end, 'mobile money')
    when p_method = 'bank' then 'bank'
    else 'cash' end;
$$;

-- ── Who can read what ──
alter table public.utilities enable row level security;
alter table public.utility_payments enable row level security;

drop policy if exists "utilities landlord read" on public.utilities;
drop policy if exists "utilities tenant read" on public.utilities;
drop policy if exists "utilities admin read" on public.utilities;
create policy "utilities landlord read" on public.utilities for select to authenticated using (landlord_id = auth.uid());
create policy "utilities tenant read" on public.utilities for select to authenticated
  using (landlord_id = public.my_landlord_id() and public.utility_applies(rental_ids, property_ids, public.my_property_id()));
create policy "utilities admin read" on public.utilities for select to authenticated using (public.is_superadmin());

drop policy if exists "utility payments landlord read" on public.utility_payments;
drop policy if exists "utility payments tenant read" on public.utility_payments;
drop policy if exists "utility payments admin read" on public.utility_payments;
create policy "utility payments landlord read" on public.utility_payments for select to authenticated using (landlord_id = auth.uid());
create policy "utility payments tenant read" on public.utility_payments for select to authenticated using (tenant_id = public.my_tenant_id());
create policy "utility payments admin read" on public.utility_payments for select to authenticated using (public.is_superadmin());

-- Written only by the functions below (08 grants every table to the browser; this file runs after it)
revoke all on public.utilities, public.utility_payments from anon, authenticated;
grant select on public.utilities, public.utility_payments to authenticated;
grant all on public.utilities, public.utility_payments to service_role;

-- An ended subscription stops the landlord's changes (as for properties and tenants, database/45)
drop trigger if exists utilities_require_subscription on public.utilities;
create trigger utilities_require_subscription before insert or update or delete on public.utilities
  for each row execute function public.require_active_subscription();

do $$ begin
  alter publication supabase_realtime add table public.utilities;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.utility_payments;
exception when duplicate_object then null; end $$;

-- ── Landlord: add or change a utility ──
-- p_amount: what tenants pay each period; p_frequency: how often (daily | weekly | monthly | quarterly | half_yearly | yearly)
drop function if exists public.save_utility(uuid, text, bigint, text[], uuid[], uuid[], text, boolean);
create or replace function public.save_utility(
  p_id uuid,
  p_name text,
  p_amount bigint,
  p_methods text[],
  p_rental_ids uuid[] default '{}',
  p_property_ids uuid[] default '{}',
  p_note text default null,
  p_active boolean default true,
  p_frequency text default 'monthly'
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_name text := regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g');
  v_freq text := coalesce(nullif(trim(p_frequency), ''), 'monthly');
  v_per text;
  v_methods text[];
  v_rentals uuid[];
  v_props uuid[];
  v_note text := nullif(left(trim(coalesce(p_note, '')), 300), '');
  v_active boolean := coalesce(p_active, true);
  v_old public.utilities%rowtype;
  v_id uuid;
begin
  if not public.is_landlord() then raise exception 'Only landlords can set utilities.'; end if;
  v_name := upper(left(v_name, 1)) || substr(v_name, 2);
  if char_length(v_name) < 2 or char_length(v_name) > 60 then
    raise exception 'Enter the name of the utility (2 to 60 letters).';
  end if;
  if v_freq not in ('daily', 'weekly', 'monthly', 'quarterly', 'half_yearly', 'yearly') then
    raise exception 'Choose how often tenants pay it.';
  end if;
  v_per := public.utility_per_text(v_freq);
  -- At least UGX 100, and at least UGX 1 a day
  if p_amount is null or p_amount < greatest(100, public.utility_days(v_freq)) then
    raise exception 'Enter the amount tenants pay % (at least %).', v_per, public.ugx(greatest(100, public.utility_days(v_freq)));
  end if;
  if p_amount > 50000000 then raise exception 'That amount is too large.'; end if;
  select coalesce(array_agg(distinct m order by m), '{}') into v_methods
  from unnest(coalesce(p_methods, '{}')) m where m in ('mobile_money', 'bank', 'cash');
  if cardinality(v_methods) = 0 then raise exception 'Choose at least one way tenants can pay.'; end if;
  select coalesce(array_agg(distinct r), '{}') into v_rentals from unnest(coalesce(p_rental_ids, '{}')) r where r is not null;
  select coalesce(array_agg(distinct r), '{}') into v_props from unnest(coalesce(p_property_ids, '{}')) r where r is not null;
  if exists (select 1 from unnest(v_rentals) r where not exists (select 1 from public.rentals x where x.id = r and x.landlord_id = me)) then
    raise exception 'Choose your own rentals.';
  end if;
  if exists (select 1 from unnest(v_props) r where not exists (select 1 from public.properties x where x.id = r and x.landlord_id = me)) then
    raise exception 'Choose your own houses.';
  end if;
  if exists (select 1 from public.utilities where landlord_id = me and lower(name) = lower(v_name) and id is distinct from p_id) then
    raise exception 'You already have a utility called %.', v_name;
  end if;

  if p_id is null then
    if (select count(*) from public.utilities where landlord_id = me) >= 40 then
      raise exception 'You can have up to 40 utilities.';
    end if;
    insert into public.utilities (landlord_id, name, amount, frequency, methods, rental_ids, property_ids, note, active)
    values (me, v_name, p_amount, v_freq, v_methods, v_rentals, v_props, v_note, v_active)
    returning id into v_id;
    if v_active then
      insert into public.notifications (landlord_id, tenant_id, type, title, body)
      select me, t.id, 'utility', 'New utility',
        format('Your landlord added %s: %s %s, from %s. You can pay it on the Utilities page.',
          v_name, public.ugx(p_amount), v_per, to_char(public.kampala_today(), 'FMDD FMMonth YYYY'))
      from public.tenants t
      where t.landlord_id = me and t.property_id is not null and public.utility_applies(v_rentals, v_props, t.property_id);
    end if;
    return v_id;
  end if;

  select * into v_old from public.utilities where id = p_id and landlord_id = me for update;
  if not found then raise exception 'That utility was not found.'; end if;
  update public.utilities
  set name = v_name, amount = p_amount, frequency = v_freq, methods = v_methods, rental_ids = v_rentals, property_ids = v_props,
      note = v_note, active = v_active, updated_at = now(),
      -- Turned on again: tenants pay from today (the paused days are not owed)
      starts_on = case when v_active and not v_old.active then greatest(v_old.starts_on, public.kampala_today()) else v_old.starts_on end
  where id = p_id;

  if v_active and (p_amount <> v_old.amount or v_freq <> v_old.frequency or not v_old.active) then
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    select me, t.id, 'utility',
      case when not v_old.active then 'Utility on again' when p_amount <> v_old.amount then 'Utility amount changed' else 'Utility changed' end,
      case when not v_old.active
        then format('%s is on again: %s %s, from %s. You can pay it on the Utilities page.',
          v_name, public.ugx(p_amount), v_per, to_char(public.kampala_today(), 'FMDD FMMonth YYYY'))
        else format('%s is now %s %s (it was %s %s). Days you already paid for are not affected.',
          v_name, public.ugx(p_amount), v_per, public.ugx(v_old.amount), public.utility_per_text(v_old.frequency)) end
    from public.tenants t
    where t.landlord_id = me and t.property_id is not null and public.utility_applies(v_rentals, v_props, t.property_id);
  end if;
  return p_id;
end $$;
revoke execute on function public.save_utility(uuid, text, bigint, text[], uuid[], uuid[], text, boolean, text) from public, anon;
grant execute on function public.save_utility(uuid, text, bigint, text[], uuid[], uuid[], text, boolean, text) to authenticated;

-- ── Landlord: delete a utility nobody has paid (one with payments is kept for the records: pause it instead) ──
create or replace function public.delete_utility(p_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
begin
  if not public.is_landlord() or not exists (select 1 from public.utilities where id = p_id and landlord_id = me) then
    raise exception 'That utility was not found.';
  end if;
  if exists (select 1 from public.utility_payments where utility_id = p_id and status in ('pending', 'confirmed')) then
    raise exception 'Tenants have paid for this utility, so it is kept for your records. Pause it instead.';
  end if;
  delete from public.utility_payments where utility_id = p_id; -- only requests that were cancelled or not confirmed
  delete from public.utilities where id = p_id;
end $$;
revoke execute on function public.delete_utility(uuid) from public, anon;
grant execute on function public.delete_utility(uuid) to authenticated;

-- ── Pay a utility ──
-- Any amount: it pays for whole days of the utility (its amount is for one period: a day, a week, 30 days…), the oldest
-- days not paid yet first, never more than a year ahead.
-- Tenant: by a way the landlord takes → waits for the landlord.
-- Landlord: records money a tenant paid them (p_tenant_id; any way) → counts at once.
-- → { id, covers, days, periods, amount, status }
drop function if exists public.submit_utility_payment(uuid, int, text, text, text, text, uuid, bigint);
create or replace function public.submit_utility_payment(
  p_utility_id uuid,
  p_amount bigint,
  p_method text default 'cash',
  p_network text default null,
  p_payer_phone text default null,
  p_note text default null,
  p_tenant_id uuid default null
) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
  u public.utilities%rowtype;
  t public.tenants%rowtype;
  v_amount bigint := p_amount;
  v_unit int;
  v_days bigint;
  v_method text := coalesce(nullif(trim(p_method), ''), 'cash');
  v_network text := nullif(lower(trim(coalesce(p_network, ''))), '');
  v_phone text := nullif(regexp_replace(coalesce(p_payer_phone, ''), '[^0-9+]', '', 'g'), '');
  v_note text := nullif(left(trim(coalesce(p_note, '')), 300), '');
  v_status text;
  v_covers text[];
  v_periods text[];
  v_id uuid;
  v_house text;
  v_how text;
begin
  if me is null then raise exception 'Sign in first.'; end if;
  select * into u from public.utilities where id = p_utility_id;
  if not found then raise exception 'That utility was not found.'; end if;
  if v_amount is null or v_amount < 1 then raise exception 'Enter the amount paid.'; end if;
  if v_amount > 100000000 then raise exception 'That amount is too large.'; end if;
  -- Whole days: UGX 45,000 of UGX 30,000 a month (30 days) = 45 days
  v_unit := public.utility_days(u.frequency);
  v_days := (v_amount * v_unit) / u.amount;
  if v_days < 1 then
    raise exception '% does not pay for one day of %. Enter at least %.',
      public.ugx(v_amount), u.name, public.ugx((u.amount + v_unit - 1) / v_unit);
  end if;
  if v_days > 100000 then raise exception 'That pays more than a year ahead. Pay a smaller amount.'; end if; -- the exact limit: utility_take_days
  if v_method not in ('mobile_money', 'bank', 'cash') then raise exception 'Choose mobile money, bank or cash.'; end if;
  if v_method = 'mobile_money' then
    if v_network is not null and v_network not in ('mtn', 'airtel') then raise exception 'Choose MTN or Airtel.'; end if;
  else
    v_network := null;
    v_phone := null;
  end if;

  select role into v_role from public.profiles where id = me;
  if v_role = 'tenant' then
    select * into t from public.tenants where id = public.my_tenant_id();
    if not found or t.property_id is null then raise exception 'You are not connected to a house.'; end if;
    if t.landlord_id <> u.landlord_id or not public.utility_applies(u.rental_ids, u.property_ids, t.property_id) then
      raise exception 'This utility is not for your house.';
    end if;
    if not u.active then raise exception 'Your landlord has paused %. There is nothing to pay.', u.name; end if;
    if not (v_method = any (u.methods)) then
      raise exception 'Your landlord does not take % for %.', public.method_word(v_method), u.name;
    end if;
    if v_method = 'mobile_money' then
      if v_network is null then raise exception 'Choose MTN or Airtel.'; end if;
      if not exists (select 1 from public.landlord_pay_accounts where landlord_id = u.landlord_id and network = v_network) then
        raise exception 'Your landlord has not added a number for this network.';
      end if;
      if length(regexp_replace(coalesce(v_phone, ''), '\D', '', 'g')) < 9 then
        raise exception 'Enter the number you paid from.';
      end if;
    end if;
    if v_method = 'bank' and not exists (
      select 1 from public.landlord_pay_accounts where landlord_id = u.landlord_id and network in ('bank', 'bank2')
    ) then
      raise exception 'Your landlord has not added a bank account.';
    end if;
    if (select count(*) from public.utility_payments where tenant_id = t.id and status = 'pending') >= 3 then
      raise exception 'You already have utility payments waiting for your landlord. Wait for them to be checked first.';
    end if;
    v_status := 'pending';
  elsif public.is_landlord() then
    if u.landlord_id <> me then raise exception 'That utility was not found.'; end if;
    if not public.landlord_subscribed(me) then
      raise exception 'Your Renta UG subscription has ended. Renew it on the Subscription page to keep managing your properties.';
    end if;
    select * into t from public.tenants where id = p_tenant_id and landlord_id = me;
    if not found then raise exception 'Choose the tenant who paid.'; end if;
    if t.property_id is null then raise exception 'This tenant no longer rents from you.'; end if;
    if not public.utility_applies(u.rental_ids, u.property_ids, t.property_id) then
      raise exception '% does not pay %.', t.full_name, u.name;
    end if;
    if not u.active then raise exception '% is paused. Turn it on to record payments.', u.name; end if;
    v_role := 'landlord';
    v_status := 'confirmed';
  else
    raise exception 'Only tenants and landlords can pay utilities.';
  end if;

  -- One payment at a time per tenant and utility, so two never take the same days
  perform pg_advisory_xact_lock(hashtext('utility:' || u.id::text || ':' || t.id::text));
  v_covers := public.utility_take_days(u.id, t.id, v_days::int);
  -- The months those days touch
  select coalesce(array_agg(m order by m), '{}') into v_periods
  from (
    select distinct to_char(g, 'YYYY-MM') as m
    from unnest(v_covers) c
    cross join lateral generate_series(
      date_trunc('month', split_part(c, '/', 1)::date::timestamp), split_part(c, '/', 2)::date::timestamp, interval '1 month'
    ) g
  ) s;

  insert into public.utility_payments (
    utility_id, landlord_id, tenant_id, utility_name, amount, periods, covers, days, method, network, payer_phone, note,
    paid_on, status, submitted_by, submitted_role, reviewed_by, reviewed_role, reviewed_at
  ) values (
    u.id, u.landlord_id, t.id, u.name, v_amount, v_periods, v_covers, v_days::int, v_method, v_network, v_phone, v_note,
    public.kampala_today(), v_status, me, v_role,
    case when v_status = 'confirmed' then me end,
    case when v_status = 'confirmed' then 'landlord' end,
    case when v_status = 'confirmed' then now() end
  ) returning id into v_id;

  v_how := public.utility_method_text(v_method, v_network);
  if v_role = 'tenant' then
    select name into v_house from public.properties where id = t.property_id;
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (u.landlord_id, 'utility', 'Utility payment to confirm',
      format('%s says they paid %s for %s (%s) by %s%s%s. Check it, then confirm it.',
        t.full_name, public.ugx(v_amount), u.name, public.utility_covers_text(v_covers), v_how,
        coalesce(' from ' || v_phone, ''), coalesce(' · ' || v_house, '')),
      '/landlord/utilities/payment/' || v_id::text);
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (u.landlord_id, t.id, 'utility', 'Utility payment sent',
      format('Your %s payment of %s for %s (%s) was sent to your landlord. It counts as soon as they confirm it.',
        v_how, public.ugx(v_amount), u.name, public.utility_covers_text(v_covers)));
  else
    -- The landlord does not say how it was paid: no way of paying is named
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (u.landlord_id, t.id, 'utility', 'Utility payment recorded',
      format('Your landlord recorded your payment of %s for %s (%s). Your receipt is on the Utilities page, under Payments.',
        public.ugx(v_amount), u.name, public.utility_covers_text(v_covers)));
  end if;

  return json_build_object('id', v_id, 'covers', to_json(v_covers), 'days', v_days, 'periods', to_json(v_periods),
    'amount', v_amount, 'status', v_status);
end $$;
revoke execute on function public.submit_utility_payment(uuid, bigint, text, text, text, text, uuid) from public, anon;
grant execute on function public.submit_utility_payment(uuid, bigint, text, text, text, text, uuid) to authenticated;

-- ── Landlord: confirm or turn down a tenant's payment ──
create or replace function public.confirm_utility_payment(p_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.utility_payments%rowtype;
begin
  select * into c from public.utility_payments where id = p_id for update;
  if not found or c.landlord_id <> me or not public.is_landlord() then raise exception 'Payment not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment has already been %.', c.status; end if;
  if not public.landlord_subscribed(me) then
    raise exception 'Your Renta UG subscription has ended. Renew it on the Subscription page to keep managing your properties.';
  end if;
  update public.utility_payments
  set status = 'confirmed', reviewed_by = me, reviewed_role = 'landlord', reviewed_at = now()
  where id = c.id;
  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'utility', 'Utility payment confirmed',
    format('Your %s payment of %s for %s (%s) made on %s has been received and confirmed by your landlord. Your receipt is on the Utilities page, under Payments.',
      public.utility_method_text(c.method, c.network), public.ugx(c.amount), c.utility_name,
      public.utility_covers_text(coalesce(c.covers, public.utility_month_covers(c.periods))), to_char(c.paid_on, 'FMDD FMMonth YYYY')));
end $$;
revoke execute on function public.confirm_utility_payment(uuid) from public, anon;
grant execute on function public.confirm_utility_payment(uuid) to authenticated;

create or replace function public.reject_utility_payment(p_id uuid, p_reason text default null) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.utility_payments%rowtype;
  v_reason text := nullif(left(trim(coalesce(p_reason, '')), 200), '');
begin
  select * into c from public.utility_payments where id = p_id for update;
  if not found or c.landlord_id <> me or not public.is_landlord() then raise exception 'Payment not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment has already been %.', c.status; end if;
  if not public.landlord_subscribed(me) then
    raise exception 'Your Renta UG subscription has ended. Renew it on the Subscription page to keep managing your properties.';
  end if;
  update public.utility_payments
  set status = 'rejected', reject_reason = v_reason, reviewed_by = me, reviewed_role = 'landlord', reviewed_at = now()
  where id = c.id;
  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'utility', 'Utility payment not confirmed',
    format('Your %s payment of %s for %s from %s could not be confirmed by your landlord%s. Please contact them.',
      public.utility_method_text(c.method, c.network), public.ugx(c.amount), c.utility_name,
      to_char(c.paid_on, 'FMDD FMMonth YYYY'), coalesce(': ' || v_reason, '')));
end $$;
revoke execute on function public.reject_utility_payment(uuid, text) from public, anon;
grant execute on function public.reject_utility_payment(uuid, text) to authenticated;

-- ── Tenant: take back a payment the landlord has not checked yet ──
create or replace function public.cancel_utility_payment(p_id uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  c public.utility_payments%rowtype;
  v_name text;
begin
  select * into c from public.utility_payments
  where id = p_id and tenant_id = public.my_tenant_id() and submitted_role = 'tenant'
  for update;
  if not found then raise exception 'That payment was not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment is already %, so it can no longer be cancelled.', c.status; end if;
  update public.utility_payments set status = 'cancelled', reviewed_at = now() where id = c.id;
  select full_name into v_name from public.tenants where id = c.tenant_id;
  insert into public.staff_notifications (user_id, type, title, body, url)
  values (c.landlord_id, 'utility', 'Utility payment cancelled',
    format('%s cancelled their %s payment of %s for %s. There is nothing to confirm.',
      coalesce(v_name, 'A tenant'), public.utility_method_text(c.method, c.network), public.ugx(c.amount), c.utility_name),
    '/landlord/utilities/payment/' || c.id::text);
  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'utility', 'Utility payment cancelled',
    format('You cancelled your payment of %s for %s. Nothing was paid.', public.ugx(c.amount), c.utility_name));
end $$;
revoke execute on function public.cancel_utility_payment(uuid) from public, anon;
grant execute on function public.cancel_utility_payment(uuid) to authenticated;

-- ── A receipt was downloaded: the one-time button goes (the caller's own side only; the main admin marks nothing) ──
create or replace function public.mark_utility_receipt_saved(p_id uuid) returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.utility_payments%rowtype;
  v_n int := 0;
begin
  if me is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  select * into c from public.utility_payments where id = p_id;
  if not found then return 0; end if;
  if c.landlord_id = me and public.is_landlord() then
    update public.utility_payments set landlord_saved_at = now() where id = c.id and landlord_saved_at is null;
    get diagnostics v_n = row_count;
  elsif c.tenant_id = public.my_tenant_id() then
    update public.utility_payments set tenant_saved_at = now() where id = c.id and tenant_saved_at is null;
    get diagnostics v_n = row_count;
  elsif public.is_superadmin() then
    return 0;
  else
    raise exception 'This receipt is not yours.' using errcode = '42501';
  end if;
  return v_n;
end $$;
revoke execute on function public.mark_utility_receipt_saved(uuid) from public, anon;
grant execute on function public.mark_utility_receipt_saved(uuid) to authenticated;

-- ────────────── 80_agreement_pages_pdf.sql ──────────────

-- 80 · Tenancy agreements: up to 10 photos, or one PDF, each kept exactly as it was taken
--      (safe to run again; no agreement, tenant or file is deleted or changed)
--
--  The landlord adds the pages of the signed agreement (photos from the phone or taken with the camera, up to 10),
--  checks them, then uploads them as photos (one file per page) or as one PDF made from them. Photos are no longer
--  made smaller before they are uploaded, so a file may now be up to 50 MB (a phone photo is usually 2–8 MB; a PDF of
--  10 of them can be 30–50 MB). Uploading again replaces the agreement there was (the app deletes the old files).
--  Who can open an agreement is unchanged (database/65): the landlord who uploaded it and the tenant it is for.
--  Note: Supabase's own upload limit for the project (Storage settings) must be 50 MB or more; 50 MB is its default.

update storage.buckets
set allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'application/pdf'],
    file_size_limit = 52428800 -- 50 MB
where id = 'agreements';

-- ────────────── 81_property_agreements.sql ──────────────

-- 81 · One tenancy agreement for a whole property (safe to run again; no agreement, tenant or file is deleted or changed)
--
--  Besides each tenant's own agreement (database/65, 77, 80), a landlord can upload ONE agreement for a property: a
--  house, or a rental business (every room in it). Every tenant who lives there sees it as their tenancy agreement,
--  tenants added later too. When the landlord uploads an agreement for one tenant, that one takes its place for that
--  tenant only (the app shows a tenant's own agreement first). Deleting the tenant's own brings the property's back.
--  The files are kept like a tenant's agreement: one PDF in the private "agreements" bucket, in the landlord's folder:
--    <landlord id>/property-<property id>/<batch>-p01-<name>.pdf    a house
--    <landlord id>/rental-<rental id>/<batch>-p01-<name>.pdf        a rental business (all its rooms)
--  Who can open it: the landlord, and the tenants who live in that house, or in a room of that rental, now.

create table if not exists public.property_agreements (
  id uuid primary key default gen_random_uuid(),
  landlord_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  property_id uuid references public.properties (id) on delete cascade, -- a house
  rental_id uuid references public.rentals (id) on delete cascade,       -- or a rental business: every room in it
  file_path text not null unique,
  file_name text not null,
  created_at timestamptz not null default now(),
  constraint property_agreements_one_place check ((property_id is null) <> (rental_id is null))
);
create index if not exists property_agreements_property_idx on public.property_agreements (property_id) where property_id is not null;
create index if not exists property_agreements_rental_idx on public.property_agreements (rental_id) where rental_id is not null;
alter table public.property_agreements enable row level security;

-- The person signed in lives now in this house, or in a room of this rental
create or replace function public.lives_in_place(p_property uuid, p_rental uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1
    from public.tenants t
    join public.properties p on p.id = t.property_id
    where t.user_id = auth.uid()
      and ((p_property is not null and p.id = p_property) or (p_rental is not null and p.rental_id = p_rental))
  );
$$;
revoke execute on function public.lives_in_place(uuid, uuid) from public, anon;
grant execute on function public.lives_in_place(uuid, uuid) to authenticated;

drop policy if exists "property agreements landlord" on public.property_agreements;
drop policy if exists "property agreements tenant read" on public.property_agreements;
create policy "property agreements landlord" on public.property_agreements for all to authenticated
  using (public.is_landlord() and landlord_id = auth.uid())
  with check (public.is_landlord() and landlord_id = auth.uid()
              and file_path like auth.uid()::text || '/%'
              and (property_id is null or exists (select 1 from public.properties p where p.id = property_id and p.landlord_id = auth.uid()))
              and (rental_id is null or exists (select 1 from public.rentals r where r.id = rental_id and r.landlord_id = auth.uid())));
create policy "property agreements tenant read" on public.property_agreements for select to authenticated
  using (public.lives_in_place(property_id, rental_id));
revoke all on public.property_agreements from anon;
grant select, insert, update, delete on public.property_agreements to authenticated;
grant all on public.property_agreements to service_role;

do $$ begin
  alter publication supabase_realtime add table public.property_agreements;
exception when duplicate_object then null; end $$;

-- Its file: the tenants who live there can open it too (the landlord already can: everything in their own folder,
-- database/65)
drop policy if exists "agreements files place tenant read" on storage.objects;
create policy "agreements files place tenant read" on storage.objects for select to authenticated
  using (bucket_id = 'agreements' and name in (
    select a.file_path from public.property_agreements a where public.lives_in_place(a.property_id, a.rental_id)));

-- ────────────── 82_calendar_rent_months.sql ──────────────

-- 82 · A rent month is a calendar month (safe to run again; no payment, receipt or tenant is deleted)
--
--  Until now a rent month was always 30 days. Now it runs to the same date of the next month:
--    paid on 30 June 2026 for 1 month  → paid up to 30 July 2026
--    paid on 30 June 2026 for 6 months → paid up to 30 December 2026
--  A month that starts on a date the next month does not have ends on that month's last day, and the month after it
--  is back on the day the rental time started: from 31 January → 28 February → 31 March → 30 April…
--  As before, the months run on from each other from the day the rental time started (tenants.lease_start), and debt
--  days are not given back. Part payments still buy days in proportion, now of that month's own length:
--    days = amount paid on that month ÷ its rent × the days in that month (28 to 31), rounded down
--  Nothing already paid changes: every paid-up-to date stays as it is. A month part paid before this update finishes
--  with 30 days. From each tenant's paid-up-to date, the months after it are calendar months.
--
--  payments.month_days   how many days that rent month is (28 to 31), fixed the first time it gives rental time.
--                        Empty: a month counted before this update (30 days).
--  tenants.rent_anchor   the date the months run on from, when it is not lease_start: a paid-up-to date counted with
--                        30-day months (or typed in) is not on lease_start's date, so the first calendar month that
--                        starts there sets it, and the months keep its date (30 January → 28 February → 30 March).
--                        Empty: the months run on from lease_start.
--  Replaced here: extend_rental_time (52), edit_receipt (55), reverse_payment (63), confirm_cash_payment (68).

alter table public.payments add column if not exists month_days int;
alter table public.tenants add column if not exists rent_anchor date;

-- Whole calendar months from p_from to p_to: p_from plus that many months is not after p_to (0 when p_to is before)
create or replace function public.rent_months_between(p_from date, p_to date) returns int
language sql immutable set search_path = '' as $$
  select case
    when p_from is null or p_to is null or p_to < p_from then 0
    else (select case when (p_from + make_interval(months => x.n))::date > p_to then x.n - 1 else x.n end
          from (select ((extract(year from p_to) - extract(year from p_from)) * 12
                        + extract(month from p_to) - extract(month from p_from))::int as n) x)
  end;
$$;

-- Is p_day one of the dates the months run on from p_anchor (p_anchor plus whole months, kept within the month)?
create or replace function public.rent_on_anchor(p_day date, p_anchor date) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(p_anchor <= p_day
    and (p_anchor + make_interval(months => public.rent_months_between(p_anchor, p_day)))::date = p_day, false);
$$;

-- The day a rent month that starts on p_start ends: the same date of the next month. Months run on from p_anchor (the
-- day the rental time started, or tenants.rent_anchor), so a month that had to end early (31st → 28 February) is
-- followed by one that is back on the anchor's date (→ 31 March). A start that is not one of those dates: simply one
-- month later (the functions below then make that start the anchor).
create or replace function public.rent_month_end(p_start date, p_anchor date) returns date
language sql immutable set search_path = '' as $$
  select case
    when public.rent_on_anchor(p_start, p_anchor)
      then (p_anchor + make_interval(months => public.rent_months_between(p_anchor, p_start) + 1))::date
    else (p_start + interval '1 month')::date
  end;
$$;
revoke execute on function public.rent_months_between(date, date) from public, anon;
revoke execute on function public.rent_on_anchor(date, date) from public, anon;
revoke execute on function public.rent_month_end(date, date) from public, anon;
grant execute on function public.rent_months_between(date, date) to authenticated, service_role;
grant execute on function public.rent_on_anchor(date, date) to authenticated, service_role;
grant execute on function public.rent_month_end(date, date) to authenticated, service_role;

-- ── Rental time grows as money comes in (as 52; runs BEFORE the row is saved, so it can record what it gave) ──
create or replace function public.extend_rental_time() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_day date := (coalesce(new.paid_at, now()) at time zone 'Africa/Kampala')::date;
  v_start date;
  v_end date;
  v_anchor date;
  v_from date;
  v_len int;
  v_days int;
  v_add int;
begin
  if new.amount is null or new.amount <= 0 or new.month_credited then
    return new;
  end if;
  if tg_op = 'UPDATE' and new.amount_paid <= coalesce(old.amount_paid, 0) and new.status is not distinct from old.status then
    return new;
  end if;

  select lease_start, lease_end, rent_anchor into v_start, v_end, v_anchor from public.tenants where id = new.tenant_id;
  -- Where this rent month starts: the paid-up-to day less the days it has given already (a new tenant: their first day)
  v_from := coalesce(v_end, v_start, v_day) - coalesce(new.credited_days, 0);
  -- The date the months run on from: rent_anchor, or the day the rental time started (no paid time: a fresh start). A new
  -- month that starts off those dates (a paid-up-to date counted with 30-day months, or typed in) makes its own start
  -- the anchor, so the months after it keep that date.
  v_anchor := coalesce(case when v_end is not null then v_anchor end, v_start, v_from);
  if new.month_days is null and coalesce(new.credited_days, 0) = 0 and not public.rent_on_anchor(v_from, v_anchor) then
    v_anchor := v_from;
  end if;
  -- How many days it is: fixed the first time it gives time. Part paid before calendar months: 30 days.
  v_len := coalesce(new.month_days,
    case when coalesce(new.credited_days, 0) > 0 then 30
         else public.rent_month_end(v_from, v_anchor) - v_from end);

  if new.status = 'paid' or new.amount_paid >= new.amount then
    -- Paid in full: the whole month, less the days already given for it
    v_add := v_len - coalesce(new.credited_days, 0);
    new.month_credited := true;
  else
    v_days := floor(new.amount_paid::numeric * v_len / new.amount)::int;
    if v_days <= coalesce(new.credited_days, 0) then
      return new;
    end if;
    v_add := v_days - coalesce(new.credited_days, 0);
    new.credited_days := v_days;
  end if;
  new.month_days := v_len;

  -- New tenant: from their start date (the confirmation sets it to the day paid). Otherwise straight on from the old
  -- end, so late (debt) days are not given back. The anchor is kept only when it is not the start date.
  update public.tenants
  set lease_start = coalesce(lease_start, v_day),
      lease_end = coalesce(lease_end, lease_start, v_day) + v_add,
      rent_anchor = nullif(v_anchor, coalesce(lease_start, v_day))
  where id = new.tenant_id and property_id is not null;
  return new;
end $$;

drop trigger if exists payments_extend_rental_time on public.payments;
create trigger payments_extend_rental_time
  before insert or update of status, amount_paid on public.payments
  for each row execute function public.extend_rental_time();

-- ── Edit a payment of a tenant without a smartphone (as 55): the days of that month's own length ──
create or replace function public.edit_receipt(
  p_receipt_id uuid,
  p_amount bigint,
  p_received_at timestamptz,
  p_method text,
  p_note text default null
) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_landlord uuid := auth.uid();
  r public.payment_receipts%rowtype;
  p public.payments%rowtype;
  t public.tenants%rowtype;
  v_method text := nullif(trim(p_method), '');
  v_note text := nullif(trim(p_note), '');
  v_paid bigint;
  v_full boolean;
  v_mc boolean;
  v_old_days int;
  v_new_days int;
  v_old_day date;
  v_new_day date;
  v_first boolean;
  v_from date;
  v_anchor date;
  v_moved date;
  v_new_start date;
  v_len int;
  v_end date;
  v_months int;
begin
  if not public.is_landlord() then
    raise exception 'Only landlords can edit payments.';
  end if;

  select * into r from public.payment_receipts where id = p_receipt_id for update;
  if not found or r.landlord_id <> v_landlord then
    raise exception 'Payment not found.';
  end if;
  select * into t from public.tenants where id = r.tenant_id for update;
  if not found or t.managed_by_landlord is not true then
    raise exception 'Only payments of tenants without a smartphone can be edited.';
  end if;
  -- Once the tenant has set up their own account, their payments are no longer the landlord's to rewrite
  if t.user_id is not null and exists (select 1 from public.profiles where id = t.user_id and not must_change_password) then
    raise exception 'This tenant uses the app now, so their payments can no longer be edited.';
  end if;
  select * into p from public.payments where id = r.payment_id for update;
  if not found then
    raise exception 'Rent month not found.';
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter an amount greater than zero.';
  end if;
  if p_received_at is null or (p_received_at at time zone 'Africa/Kampala')::date > public.kampala_today() then
    raise exception 'The payment date cannot be in the future.';
  end if;
  if v_method is null then v_method := r.method; end if;
  if char_length(v_method) > 40 then
    raise exception 'The method is too long.';
  end if;
  if v_note is not null and char_length(v_note) > 300 then
    raise exception 'The note is too long (300 characters at most).';
  end if;

  -- What the month has been paid after the change must stay within its rent
  v_paid := p.amount_paid - r.amount + p_amount;
  if v_paid > p.amount then
    raise exception 'That is more than the rent for this month. The most you can enter is UGX %.',
      to_char(p.amount - (p.amount_paid - r.amount), 'FM999,999,999,999');
  end if;

  -- How many days this month is: fixed when it first gave time. A month counted before calendar months: 30 days.
  -- One that has given nothing yet starts where the paid time ends (as 82's extend_rental_time works it out).
  v_from := coalesce(t.lease_end, t.lease_start, (r.received_at at time zone 'Africa/Kampala')::date) - coalesce(p.credited_days, 0);
  -- The months run on from rent_anchor or lease_start; a new month off those dates makes its start the anchor (as above)
  v_anchor := coalesce(case when t.lease_end is not null then t.rent_anchor end, t.lease_start, v_from);
  if p.month_days is null and not p.month_credited and coalesce(p.credited_days, 0) = 0
     and not public.rent_on_anchor(v_from, v_anchor) then
    v_anchor := v_from;
  end if;
  v_len := coalesce(p.month_days,
    case when p.month_credited or coalesce(p.credited_days, 0) > 0 then 30
         else public.rent_month_end(v_from, v_anchor) - v_from end);

  -- Rental time this month gave before, and what it should give now
  v_old_days := case when p.month_credited then v_len else coalesce(p.credited_days, 0) end;
  v_full := v_paid >= p.amount;
  if v_full then
    v_new_days := v_len; v_mc := true;
  elsif p.month_credited and p.amount > 0 and p.amount_paid < p.amount and v_paid * 10 >= p.amount * 6 then
    -- Counted under the old 60% rule and never paid in full: it keeps its whole month.
    -- (A month that WAS paid in full follows today's rule when its payment is reduced.)
    v_new_days := v_len; v_mc := true;
  elsif p.amount > 0 then
    v_new_days := floor(v_paid::numeric * v_len / p.amount)::int; v_mc := false;
  else
    v_new_days := v_old_days; v_mc := p.month_credited;
  end if;

  v_old_day := (r.received_at at time zone 'Africa/Kampala')::date;
  v_new_day := (p_received_at at time zone 'Africa/Kampala')::date;
  v_first := not exists (
    select 1 from public.payment_receipts
    where tenant_id = r.tenant_id and id <> r.id and received_at < r.received_at
  );

  -- A cash payment record that matches this receipt exactly is kept in step (amount and date)
  if (select count(*) from public.cash_payments
      where tenant_id = r.tenant_id and status = 'confirmed' and paid_on = v_old_day
        and coalesce(confirmed_amount, amount) = r.amount) = 1 then
    update public.cash_payments
    set amount = p_amount, confirmed_amount = p_amount, paid_on = v_new_day
    where tenant_id = r.tenant_id and status = 'confirmed' and paid_on = v_old_day
      and coalesce(confirmed_amount, amount) = r.amount;
  end if;

  update public.payment_receipts
  set amount = p_amount, received_at = p_received_at, method = v_method, note = v_note
  where id = r.id;

  -- Credited days (and the month's length) are set in the same update, so the rental-time trigger has nothing left
  -- to add
  update public.payments
  set amount_paid = v_paid,
      status = case when v_full then 'paid' else 'pending' end,
      credited_days = case when v_mc then p.credited_days else v_new_days end,
      month_credited = v_mc,
      month_days = case when v_mc or v_new_days > 0 then v_len else p.month_days end,
      paid_at = case when v_full then (select max(received_at) from public.payment_receipts where payment_id = p.id) else null end,
      method = (select method from public.payment_receipts where payment_id = p.id order by received_at desc, created_at desc limit 1)
  where id = p.id;

  -- Rental time follows: the difference in days. A corrected first payment date moves the start, and the paid time
  -- moves with it by the same months and days (paid 30 June to 30 July, moved to 1 July → 1 July to 1 August): the
  -- date the months run on from moves by the same days as the start.
  if t.property_id is not null and t.lease_end is not null then
    v_end := t.lease_end + (v_new_days - v_old_days);
    v_new_start := case when v_first and t.lease_start = v_old_day then v_new_day else t.lease_start end;
    if v_first and t.lease_start = v_old_day and v_new_day <> v_old_day then
      v_months := public.rent_months_between(v_anchor, v_end);
      v_moved := v_anchor + (v_new_day - v_old_day);
      v_end := (v_moved + make_interval(months => v_months))::date
               + (v_end - (v_anchor + make_interval(months => v_months))::date);
      v_anchor := v_moved;
    end if;
    update public.tenants
    set lease_end = v_end,
        lease_start = v_new_start,
        rent_anchor = nullif(v_anchor, v_new_start)
    where id = t.id;
    -- never end before it started
    update public.tenants set lease_end = lease_start where id = t.id and lease_start is not null and lease_end < lease_start;
  end if;

  return json_build_object(
    'ok', true,
    'days_before', v_old_days,
    'days_after', v_new_days,
    'amount_paid', v_paid,
    'paid_in_full', v_full
  );
end $$;

revoke execute on function public.edit_receipt(uuid, bigint, timestamptz, text, text) from public, anon;
grant execute on function public.edit_receipt(uuid, bigint, timestamptz, text, text) to authenticated;

-- ── Reverse one payment. p_receipt_id: any one of its receipts ──
create or replace function public.reverse_payment(p_receipt_id uuid) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
  r0 public.payment_receipts%rowtype;
  t public.tenants%rowtype;
  rc public.payment_receipts%rowtype;
  p public.payments%rowtype;
  c public.cash_payments%rowtype;
  v_paid bigint;
  v_full boolean;
  v_mc boolean;
  v_old_days int;
  v_new_days int;
  v_len int;
  v_back int := 0;
  v_total bigint := 0;
  v_periods text[] := '{}';
  v_removed int := 0;
  v_end date;
  v_method text;
  v_months text;
  v_day text;
begin
  select * into r0 from public.payment_receipts where id = p_receipt_id;
  if not found then
    raise exception 'This payment was not found. It may have been reversed already.';
  end if;
  if public.is_superadmin() then
    v_role := 'superadmin';
  elsif public.is_landlord() and r0.landlord_id = me then
    v_role := 'landlord';
  else
    raise exception 'This payment was not found. It may have been reversed already.';
  end if;

  select * into t from public.tenants where id = r0.tenant_id for update;
  v_end := t.lease_end;
  v_day := to_char((r0.received_at at time zone 'Africa/Kampala')::date, 'FMDD Mon YYYY');

  -- The cash / mobile money record it came from: confirmed in that same moment
  select * into c from public.cash_payments
  where tenant_id = r0.tenant_id and status = 'confirmed' and reviewed_at = r0.created_at
  order by created_at
  limit 1
  for update;

  -- Every receipt of this payment (one per rent month it paid): each month goes back to what it was without it
  for rc in
    select * from public.payment_receipts
    where tenant_id = r0.tenant_id and created_at = r0.created_at and received_at = r0.received_at
    order by id
    for update
  loop
    select * into p from public.payments where id = rc.payment_id for update;
    v_total := v_total + rc.amount;
    v_periods := v_periods || p.period;

    -- Days the month gave with this money, and without it (the same rules as extend_rental_time and edit_receipt
    -- above): a month is as many days as it was when it gave them (counted before calendar months: 30)
    v_len := coalesce(p.month_days, 30);
    v_old_days := case when p.month_credited then v_len else coalesce(p.credited_days, 0) end;
    v_paid := greatest(0, p.amount_paid - rc.amount);
    v_full := p.amount > 0 and v_paid >= p.amount;
    if v_full then
      v_new_days := v_len; v_mc := true;
    elsif p.month_credited and p.amount > 0 and p.amount_paid < p.amount and v_paid * 10 >= p.amount * 6 then
      v_new_days := v_len; v_mc := true; -- counted under the old 60% rule and never paid in full: it keeps its month
    elsif p.amount > 0 then
      -- less money never gives more days than it did
      v_new_days := least(v_old_days, floor(v_paid::numeric * v_len / p.amount)::int); v_mc := false;
    else
      v_new_days := v_old_days; v_mc := p.month_credited;
    end if;
    v_back := v_back + greatest(0, v_old_days - v_new_days);

    delete from public.payment_receipts where id = rc.id;

    if v_paid = 0
       and not exists (select 1 from public.payment_receipts where payment_id = p.id)
       and (p.created_at = rc.created_at
            or exists (select 1 from public.cash_payments x
                       where x.tenant_id = p.tenant_id and x.status = 'reversed' and x.reviewed_at = p.created_at)) then
      -- A month that this payment created (or one reversed before it), and nothing else pays: it goes with it.
      -- Months are only ever created by payments (28, 41, 61); older unpaid months are kept.
      delete from public.payments where id = p.id;
      v_removed := v_removed + 1;
    else
      v_method := null;
      select method into v_method from public.payment_receipts
      where payment_id = p.id order by received_at desc, created_at desc limit 1;
      -- The days (and the month's length) are set in the same update, so the rental-time trigger has nothing to add
      update public.payments
      set amount_paid = v_paid,
          status = case when v_full then 'paid' else 'pending' end,
          credited_days = case when v_mc then p.credited_days else v_new_days end,
          month_credited = v_mc,
          month_days = case when p.month_credited or coalesce(p.credited_days, 0) > 0 then v_len else p.month_days end,
          paid_at = case when v_full then (select max(received_at) from public.payment_receipts where payment_id = p.id) else null end,
          method = coalesce(v_method, p.method)
      where id = p.id;
    end if;
  end loop;

  -- Rental time goes back by the days this payment gave
  if t.property_id is not null and t.lease_end is not null and v_back > 0 then
    v_end := t.lease_end - v_back;
    if not exists (select 1 from public.payment_receipts where tenant_id = t.id)
       and (t.lease_start is null or v_end <= t.lease_start) then
      v_end := null; -- it was their only payment: no paid time, as before it
    elsif t.lease_start is not null and v_end < t.lease_start then
      v_end := t.lease_start;
    end if;
    -- No paid time left: the next payment starts the months afresh
    update public.tenants
    set lease_end = v_end, rent_anchor = case when v_end is null then null else rent_anchor end
    where id = t.id;
  end if;

  -- The cash / mobile money record stays, marked reversed
  if c.id is not null then
    update public.cash_payments
    set status = 'reversed', reversed_at = now(), reversed_by = me, reversed_role = v_role
    where id = c.id;
  end if;

  select string_agg(to_char(to_date(x || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY'), ', ' order by x)
  into v_months from unnest(v_periods) x;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (r0.landlord_id, r0.tenant_id, 'payment', 'Payment reversed',
    format('Your payment of %s made on %s has been reversed by %s. It no longer pays the rent of %s.%s',
      public.ugx(v_total),
      v_day,
      case when v_role = 'superadmin' then 'Renta UG' else 'your landlord' end,
      v_months,
      case
        when t.property_id is null or t.lease_end is null or v_back = 0 then ''
        when v_end is null then ' You have no paid rental time now.'
        else format(' Your rent now runs to %s.', to_char(v_end, 'FMDD Mon YYYY'))
      end));

  -- The main admin did it: the landlord is told, and it is in the activity log
  if v_role = 'superadmin' then
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (r0.landlord_id, 'payment', 'Payment reversed',
      format('Renta UG reversed a payment of %s from %s, made on %s.', public.ugx(v_total), t.full_name, v_day),
      '/landlord/payments');
    perform public.admin_log('reverse_payment', 'payment', r0.id, format('Reversed a payment of %s from %s', public.ugx(v_total), t.full_name));
  end if;

  return json_build_object(
    'reversed', v_total,
    'months', (select coalesce(json_agg(x order by x), '[]'::json) from unnest(v_periods) x),
    'removed_months', v_removed,
    'days_back', v_back,
    'paid_to', v_end,
    'cash_payment', c.id);
end $$;

revoke execute on function public.reverse_payment(uuid) from public, anon;
grant execute on function public.reverse_payment(uuid) to authenticated;

-- ── Confirm (as in 68): the months paid ahead are calendar months ──
create or replace function public.confirm_cash_payment(p_id uuid, p_amount bigint default null) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.cash_payments;
  v_reviewer text;
  v_amount bigint;
  v_left bigint;
  v_take bigint;
  v_completed text[] := '{}';
  v_ahead int := 0;
  v_balance_after bigint;
  v_tenant record;
  v_rent bigint;
  v_period text;
  v_charge uuid;
  v_label text;
  v_paid_at timestamptz;
  v_old_end date;
  v_new_end date;
  v_debt int := 0;
  v_given int := 0;
  v_added int := 0;
  v_days int;
  v_day date;
  v_ends timestamptz;
  r record;
begin
  select * into c from public.cash_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment has already been %.', c.status; end if;
  v_reviewer := public.can_review_cash(c);

  v_amount := coalesce(p_amount, c.amount);
  if v_amount <= 0 then raise exception 'Enter an amount greater than zero.'; end if;
  -- Saved on the receipt and the rent month: "MTN Mobile Money", "Airtel Money", "Bank transfer" or "Cash"
  v_label := case
    when c.method = 'mobile_money' then case c.network when 'mtn' then 'MTN Mobile Money' when 'airtel' then 'Airtel Money' else 'Mobile money' end
    when c.method = 'bank' then 'Bank transfer'
    else 'Cash' end;
  v_paid_at := c.paid_on::timestamptz + interval '12 hours';

  select * into v_tenant from public.tenants where id = c.tenant_id;
  select rent into v_rent from public.properties where id = v_tenant.property_id;
  if v_amount > public.tenant_outstanding(c.tenant_id) then
    if v_tenant.property_id is null or coalesce(v_rent, 0) <= 0 then
      raise exception 'That is more than the unpaid rent of %, and there is no monthly rent to pay ahead.', public.ugx(public.tenant_outstanding(c.tenant_id));
    end if;
    if v_amount - public.tenant_outstanding(c.tenant_id) > v_rent * 24 then
      raise exception 'That pays more than 2 years ahead.';
    end if;
  end if;

  v_old_end := v_tenant.lease_end;
  v_day := case when v_old_end is null and c.submitted_role = 'tenant' then public.kampala_today() else c.paid_on end;
  v_ends := public.rent_ends_at(v_tenant.lease_end, v_tenant.rent_clock);
  if v_old_end is null and v_tenant.property_id is not null then
    -- The rental time starts: the months run on from this day
    update public.tenants set lease_start = v_day, rent_anchor = null where id = c.tenant_id;
  end if;

  v_left := v_amount;

  -- 1. Unpaid rent, oldest first
  for r in
    select * from public.payments
    where tenant_id = c.tenant_id and status = 'pending'
    order by due_date, period
    for update
  loop
    exit when v_left <= 0;
    v_take := least(v_left, r.amount - r.amount_paid);
    v_left := v_left - v_take;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, reference, note, received_at, recorded_by)
    values (r.id, c.tenant_id, c.landlord_id, v_take, v_label, c.txn_ref, c.note, v_paid_at, me);

    update public.payments
    set amount_paid = amount_paid + v_take,
        status = case when amount_paid + v_take >= amount then 'paid' else 'pending' end,
        paid_at = case when amount_paid + v_take >= amount then v_paid_at else paid_at end,
        method = v_label
    where id = r.id;

    if r.amount_paid + v_take >= r.amount then
      v_completed := v_completed || to_char(to_date(r.period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
  end loop;

  -- 2. Whatever is left pays the next months ahead
  while v_left > 0 loop
    v_period := public.next_rent_period(c.tenant_id);
    v_take := least(v_left, v_rent);

    insert into public.payments (landlord_id, tenant_id, property_id, period, amount, amount_paid, due_date, status, paid_at, method)
    values (
      c.landlord_id, c.tenant_id, v_tenant.property_id, v_period, v_rent, v_take,
      to_date(v_period || '-05', 'YYYY-MM-DD'),
      case when v_take >= v_rent then 'paid' else 'pending' end,
      case when v_take >= v_rent then v_paid_at end,
      v_label)
    returning id into v_charge;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, reference, note, received_at, recorded_by)
    values (v_charge, c.tenant_id, c.landlord_id, v_take, v_label, c.txn_ref, c.note, v_paid_at, me);

    if v_take >= v_rent then
      v_completed := v_completed || to_char(to_date(v_period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
    v_left := v_left - v_take;
  end loop;

  v_balance_after := public.tenant_outstanding(c.tenant_id);
  select lease_end into v_new_end from public.tenants where id = c.tenant_id;
  -- Debt days: whole 24 hours since the exact end
  if v_ends is not null then
    v_debt := greatest(0, floor(extract(epoch from (
      case when c.paid_on >= public.kampala_today() then now()
           else (c.paid_on + coalesce(v_tenant.rent_clock, time '24:00')) at time zone 'Africa/Kampala' end - v_ends)) / 86400)::int);
  end if;
  -- Every day this payment gave runs on from the old end: the debt days first, then what is left is added
  if v_old_end is not null and v_new_end is not null then
    v_given := v_new_end - v_old_end;
    v_added := greatest(0, v_given - v_debt);
  elsif v_new_end is not null then
    v_given := v_new_end - v_day;
    v_added := v_given;
  end if;
  if v_new_end is not null then
    v_days := v_new_end - greatest(v_day, coalesce(v_old_end, v_day));
    -- Whole calendar months paid beyond today
    if v_new_end is distinct from v_old_end then
      v_ahead := public.rent_months_between(public.kampala_today(), v_new_end);
    end if;
  end if;

  update public.cash_payments
  set status = 'confirmed', confirmed_amount = v_amount, reviewed_by = me, reviewed_role = v_reviewer, reviewed_at = now(),
      debt_days = case when v_new_end is distinct from v_old_end then least(v_debt, v_given) else 0 end,
      days_added = v_added
  where id = c.id;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'payment', 'Payment confirmation',
    format('Your %s payment of %s made on %s has been successfully received and confirmed by %s%s.%s%s%s %s',
      public.method_word(c.method),
      public.ugx(v_amount),
      to_char(c.paid_on, 'FMDD Mon YYYY'),
      case when v_reviewer = 'superadmin' then 'Renta UG' else 'your landlord' end,
      case when v_amount <> c.amount then format(' (you reported %s)', public.ugx(c.amount)) else '' end,
      case when v_debt > 0 and v_new_end is distinct from v_old_end then
        case when v_given >= v_debt then
          format(' Your %s debt day%s %s been paid for first, so %s.',
            v_debt, case when v_debt = 1 then '' else 's' end, case when v_debt = 1 then 'has' else 'have' end,
            case when v_added = 0 then 'no more days were added to your rental time'
                 else format('the remaining %s day%s %s added to your rental time',
                   v_added, case when v_added = 1 then '' else 's' end, case when v_added = 1 then 'was' else 'were' end) end)
        else format(' It paid %s of your %s debt days, so you are still %s day%s behind.',
          v_given, v_debt, v_debt - v_given, case when v_debt - v_given = 1 then '' else 's' end)
        end
      else '' end,
      case when v_new_end is not null and v_new_end is distinct from v_old_end
        then format(' Your rent now runs to %s.', to_char(v_new_end, 'FMDD Mon YYYY')) else '' end,
      case when v_ahead > 0 then format(' That includes %s month%s paid ahead.', v_ahead, case when v_ahead = 1 then '' else 's' end) else '' end,
      case when v_balance_after = 0 then 'You have no outstanding balance. Thank you.'
           else format('Outstanding balance: %s.', public.ugx(v_balance_after)) end));

  return json_build_object(
    'applied', v_amount, 'balance_after', v_balance_after, 'completed', array_to_json(v_completed),
    'months_ahead', v_ahead, 'debt_days', v_debt, 'days_given', v_given, 'days_added', v_added,
    'paid_to', v_new_end, 'days', v_days);
end $$;
revoke execute on function public.confirm_cash_payment(uuid, bigint) from public, anon;
grant execute on function public.confirm_cash_payment(uuid, bigint) to authenticated;

-- ────────────── 83_four_banks.sql ──────────────

-- 83 · a landlord can add up to FOUR bank accounts (safe to run again; no data is deleted)
--
--  Bank accounts stay optional: none, one, two, three or four. They are landlord_pay_accounts.network = 'bank',
--  'bank2', 'bank3' and 'bank4', always filled in that order: removing one moves the ones after it up a place (the app
--  does it, and so does this file for any gap), so 'bank' is there whenever the landlord has a bank account. That is
--  what submit_payment (68) and submit_utility_payment (79) check before a tenant pays by bank.
--
--  41, 68 and 69 no longer delete or reject these accounts when update_existing.sql runs them again.

-- Gaps closed: each landlord's bank accounts take 'bank', 'bank2', … in their order. One at a time, lowest first, so
-- a place is always free before an account moves into it (no two accounts of a landlord share a place).
do $$
declare
  r record;
  v_slots text[] := array['bank', 'bank2', 'bank3', 'bank4'];
begin
  for r in
    select id, network,
           row_number() over (partition by landlord_id order by array_position(v_slots, network)) as n
    from public.landlord_pay_accounts
    where network = any (v_slots)
    order by landlord_id, array_position(v_slots, network)
  loop
    if r.network <> v_slots[r.n] then
      update public.landlord_pay_accounts set network = v_slots[r.n], updated_at = now() where id = r.id;
    end if;
  end loop;
end $$;

alter table public.landlord_pay_accounts drop constraint if exists landlord_pay_accounts_network_check;
alter table public.landlord_pay_accounts add constraint landlord_pay_accounts_network_check
  check (network in ('mtn', 'airtel', 'bank', 'bank2', 'bank3', 'bank4'));
alter table public.landlord_pay_accounts drop constraint if exists pay_accounts_bank_name;
alter table public.landlord_pay_accounts add constraint pay_accounts_bank_name
  check (network not in ('bank', 'bank2', 'bank3', 'bank4') or char_length(trim(coalesce(bank_name, ''))) between 2 and 80) not valid;

-- ────────────── 84_utility_reminders.sql ──────────────

-- 84 · utility reminders: every day a tenant has not paid a utility, until it is paid
--      (safe to run again; no data is deleted)
--
--  • Once a day, in the daytime (8:00–20:00 Kampala), a tenant who owes a utility gets one notification (type 'utility',
--    title 'Utility reminder') in their notification centre with what they owe. It comes again the next day, and every
--    day, until it is paid. It pops up in the app and on their phone (server/push.js), and is never texted
--    (server/sms.js leaves 'utility' out).
--  • What is owed is worked out as the app shows it (src/utils/utilityMonths.js, utilityState): the days from the first
--    day they owe it (public.utility_first_day) that are not paid or waiting for the landlord to confirm; when the days
--    paid have run out, one more period from the first day not paid (a month: 31 days). Paused utilities are not owed.
--  • Only current tenants who use the app (a house and an account), as for the rent reminders (database/67).

-- The days a tenant has paid for one utility, or that wait for the landlord to confirm (a, b: first and last day)
create or replace function public.utility_taken(p_utility uuid, p_tenant uuid)
returns table (a date, b date)
language sql stable security definer set search_path = '' as $$
  select split_part(c, '/', 1)::date, split_part(c, '/', 2)::date
  from public.utility_payments x
  cross join lateral unnest(
    case when cardinality(x.covers) > 0 then x.covers else public.utility_month_covers(x.periods) end
  ) c
  where x.utility_id = p_utility and x.tenant_id = p_tenant and x.status in ('pending', 'confirmed');
$$;
revoke execute on function public.utility_taken(uuid, uuid) from public, anon, authenticated;

-- What a tenant owes for one utility today: how many days, the first of them, and the amount (nothing owed: 0, null, 0)
create or replace function public.utility_owed(
  p_utility uuid, p_tenant uuid, out owed_days int, out owed_from date, out owed_amount bigint
)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_today date := public.kampala_today();
  v_first date := public.utility_first_day(p_utility, p_tenant);
  v_amount bigint;
  v_unit int;
  v_active boolean;
  v_last date;
  v_from date;
  v_to date;
begin
  owed_days := 0;
  owed_from := null;
  owed_amount := 0;
  select u.amount, public.utility_days(u.frequency), u.active into v_amount, v_unit, v_active
  from public.utilities u where u.id = p_utility;
  if not found or not coalesce(v_active, false) or v_first is null or v_first > v_today then return; end if;

  if exists (select 1 from public.utility_taken(p_utility, p_tenant) r where r.a <= v_today and v_today <= r.b) then
    -- Today is paid, or waiting for the landlord: only days missed before it are owed
    v_to := v_today;
  else
    -- One period from the day the days paid ran out (or from the first day), as many periods as reach today
    select max(r.b) into v_last from public.utility_taken(p_utility, p_tenant) r where r.b < v_today;
    v_from := case when v_last is not null and v_last >= v_first then v_last + 1 else v_first end;
    v_to := v_from + ((v_today - v_from) / v_unit + 1) * v_unit - 1;
  end if;

  with t as materialized (select r.a, r.b from public.utility_taken(p_utility, p_tenant) r)
  select count(*)::int, min(g.d) into owed_days, owed_from
  from (select v_first + i as d from generate_series(0, v_to - v_first) i) g
  where not exists (select 1 from t where g.d between t.a and t.b);

  -- Whole days to an amount, as the app does (amountForDays): a part of a shilling is rounded up
  owed_amount := case when owed_days > 0 then ceil(owed_days::numeric * v_amount / v_unit)::bigint else 0 end;
end $$;
revoke execute on function public.utility_owed(uuid, uuid) from public, anon, authenticated;

-- One reminder a day for each tenant who owes any utility (all they owe in it). Run every hour by pg_cron: the first
-- run in the daytime sends it; the day's key (utility_due:<tenant>:<day>) keeps it to once a day.
create or replace function public.send_utility_reminders() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_day text := to_char(public.kampala_today(), 'YYYY-MM-DD');
  v_hour int := extract(hour from now() at time zone 'Africa/Kampala');
  r record;
  o record;
  v_list text[];
  v_one text;
  v_n int := 0;
begin
  if v_hour < 8 or v_hour >= 20 then return 0; end if;
  for r in
    select tn.id, tn.landlord_id, tn.property_id
    from public.tenants tn
    where tn.property_id is not null
      and tn.user_id is not null
      and exists (select 1 from public.utilities u where u.landlord_id = tn.landlord_id and u.active)
      and not exists (select 1 from public.notifications x where x.dedupe_key = 'utility_due:' || tn.id::text || ':' || v_day)
  loop
    v_list := '{}';
    v_one := null;
    for o in
      select u.name, w.owed_amount, w.owed_from
      from public.utilities u
      cross join lateral public.utility_owed(u.id, r.id) w
      where u.landlord_id = r.landlord_id
        and u.active
        and public.utility_applies(u.rental_ids, u.property_ids, r.property_id)
        and w.owed_days > 0
      order by w.owed_from, u.name
    loop
      v_list := v_list || format('%s %s (since %s)', o.name, public.ugx(o.owed_amount), to_char(o.owed_from, 'FMDD Mon YYYY'));
      v_one := format('%s: %s is not paid yet (since %s). Please pay it on the Utilities page.',
        o.name, public.ugx(o.owed_amount), to_char(o.owed_from, 'FMDD Mon YYYY'));
    end loop;
    continue when cardinality(v_list) = 0;

    insert into public.notifications (landlord_id, tenant_id, type, title, body, dedupe_key)
    values (r.landlord_id, r.id, 'utility', 'Utility reminder',
      case when cardinality(v_list) = 1 then v_one
        else format('Not paid yet: %s and %s. Please pay them on the Utilities page.',
          array_to_string(v_list[1:cardinality(v_list) - 1], ', '), v_list[cardinality(v_list)]) end,
      'utility_due:' || r.id::text || ':' || v_day)
    on conflict (dedupe_key) do nothing;
    if found then v_n := v_n + 1; end if;
  end loop;
  return v_n;
end $$;
revoke execute on function public.send_utility_reminders() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'renta-utility-reminders';
    perform cron.schedule('renta-utility-reminders', '15 * * * *', 'select public.send_utility_reminders()');
  end if;
exception when others then null;
end $$;

-- ────────────── 85_month_31_days.sql ──────────────

-- 85 · A month is 31 days, all over Renta UG (safe to run again; no payment, receipt or tenant is deleted)
--
--  • Rent: a month runs 31 days on from the day the tenant pays, or from the day their last paid month ended:
--      paid on 1 December 2026 for 1 month → paid up to 1 January 2027; each month after it is 31 days more.
--    Part payments still buy days in proportion: amount paid on that month ÷ its rent × 31, rounded down.
--    "Months paid ahead" counts 31-day months.
--  • Utilities: a month is 31 days, 3 months 93, 6 months 186 and a year 12 months (372 days). A payment may pay up to
--    a year ahead: now 372 days, so a whole year's amount always fits. The days a payment pays for read like rent, from
--    the first day to the day after the last day paid: paid from 1 January 2027 for a month → "1 January 2027 –
--    1 February 2027" (notifications, pages and receipts alike).
--    Utility payments made while a month was 30 days become 31-day months, once (renta_once 'utility_31_days'): each
--    gets the days its amount pays for now, the days added go on its end, and the tenant's later payments of that
--    utility move on by as many days. No payment loses a day; daily and weekly utilities stay as they are.
--  • Subscriptions: a month is 31 days and a year 12 months (372 days).
--  Rent already paid does not change: every paid-up-to date stays as it is, and a rent month that has already given
--  rental time keeps its length (payments.month_days: a calendar month from database/82, or 30 days before that).
--  (database/89 makes rent months calendar months again, 30 November → 30 December, and counts every tenant's dates
--  again with them. Utilities and subscriptions keep the 31 days of this file.)
--  Tenants are only ever told "a month"; landlords' notices no longer give the days either.
--  Replaced here: rent_months_between, rent_on_anchor, rent_month_end and edit_receipt (82), utility_days,
--  utility_take_days and utility_covers_text (79), subscription_days (68), admin_confirm_subscription_payment and
--  admin_record_subscription_cash (61).

-- ── Rent ──
-- Whole 31-day months from p_from to p_to (0 when p_to is before p_from)
create or replace function public.rent_months_between(p_from date, p_to date) returns int
language sql immutable set search_path = '' as $$
  select case when p_from is null or p_to is null or p_to < p_from then 0 else (p_to - p_from) / 31 end;
$$;

-- Is p_day one of the dates the months run on from p_anchor (p_anchor plus whole 31-day months)?
create or replace function public.rent_on_anchor(p_day date, p_anchor date) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(p_anchor <= p_day and (p_day - p_anchor) % 31 = 0, false);
$$;

-- The day a rent month that starts on p_start ends: 31 days later (p_anchor changes nothing now; kept for the callers,
-- extend_rental_time and edit_receipt)
create or replace function public.rent_month_end(p_start date, p_anchor date) returns date
language sql immutable set search_path = '' as $$
  select p_start + 31;
$$;
revoke execute on function public.rent_months_between(date, date) from public, anon;
revoke execute on function public.rent_on_anchor(date, date) from public, anon;
revoke execute on function public.rent_month_end(date, date) from public, anon;
grant execute on function public.rent_months_between(date, date) to authenticated, service_role;
grant execute on function public.rent_on_anchor(date, date) to authenticated, service_role;
grant execute on function public.rent_month_end(date, date) to authenticated, service_role;

-- ── Edit a payment of a tenant without a smartphone (as 82): a corrected first payment date moves the paid time by
--    the same days ──
create or replace function public.edit_receipt(
  p_receipt_id uuid,
  p_amount bigint,
  p_received_at timestamptz,
  p_method text,
  p_note text default null
) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_landlord uuid := auth.uid();
  r public.payment_receipts%rowtype;
  p public.payments%rowtype;
  t public.tenants%rowtype;
  v_method text := nullif(trim(p_method), '');
  v_note text := nullif(trim(p_note), '');
  v_paid bigint;
  v_full boolean;
  v_mc boolean;
  v_old_days int;
  v_new_days int;
  v_old_day date;
  v_new_day date;
  v_first boolean;
  v_from date;
  v_anchor date;
  v_new_start date;
  v_len int;
  v_end date;
begin
  if not public.is_landlord() then
    raise exception 'Only landlords can edit payments.';
  end if;

  select * into r from public.payment_receipts where id = p_receipt_id for update;
  if not found or r.landlord_id <> v_landlord then
    raise exception 'Payment not found.';
  end if;
  select * into t from public.tenants where id = r.tenant_id for update;
  if not found or t.managed_by_landlord is not true then
    raise exception 'Only payments of tenants without a smartphone can be edited.';
  end if;
  -- Once the tenant has set up their own account, their payments are no longer the landlord's to rewrite
  if t.user_id is not null and exists (select 1 from public.profiles where id = t.user_id and not must_change_password) then
    raise exception 'This tenant uses the app now, so their payments can no longer be edited.';
  end if;
  select * into p from public.payments where id = r.payment_id for update;
  if not found then
    raise exception 'Rent month not found.';
  end if;

  if p_amount is null or p_amount <= 0 then
    raise exception 'Enter an amount greater than zero.';
  end if;
  if p_received_at is null or (p_received_at at time zone 'Africa/Kampala')::date > public.kampala_today() then
    raise exception 'The payment date cannot be in the future.';
  end if;
  if v_method is null then v_method := r.method; end if;
  if char_length(v_method) > 40 then
    raise exception 'The method is too long.';
  end if;
  if v_note is not null and char_length(v_note) > 300 then
    raise exception 'The note is too long (300 characters at most).';
  end if;

  -- What the month has been paid after the change must stay within its rent
  v_paid := p.amount_paid - r.amount + p_amount;
  if v_paid > p.amount then
    raise exception 'That is more than the rent for this month. The most you can enter is UGX %.',
      to_char(p.amount - (p.amount_paid - r.amount), 'FM999,999,999,999');
  end if;

  -- How many days this month is: fixed when it first gave time. A month counted before calendar months: 30 days.
  -- One that has given nothing yet: 31 days (rent_month_end).
  v_from := coalesce(t.lease_end, t.lease_start, (r.received_at at time zone 'Africa/Kampala')::date) - coalesce(p.credited_days, 0);
  -- The months run on from rent_anchor or lease_start; a new month off those dates makes its start the anchor (as 82)
  v_anchor := coalesce(case when t.lease_end is not null then t.rent_anchor end, t.lease_start, v_from);
  if p.month_days is null and not p.month_credited and coalesce(p.credited_days, 0) = 0
     and not public.rent_on_anchor(v_from, v_anchor) then
    v_anchor := v_from;
  end if;
  v_len := coalesce(p.month_days,
    case when p.month_credited or coalesce(p.credited_days, 0) > 0 then 30
         else public.rent_month_end(v_from, v_anchor) - v_from end);

  -- Rental time this month gave before, and what it should give now
  v_old_days := case when p.month_credited then v_len else coalesce(p.credited_days, 0) end;
  v_full := v_paid >= p.amount;
  if v_full then
    v_new_days := v_len; v_mc := true;
  elsif p.month_credited and p.amount > 0 and p.amount_paid < p.amount and v_paid * 10 >= p.amount * 6 then
    -- Counted under the old 60% rule and never paid in full: it keeps its whole month.
    -- (A month that WAS paid in full follows today's rule when its payment is reduced.)
    v_new_days := v_len; v_mc := true;
  elsif p.amount > 0 then
    v_new_days := floor(v_paid::numeric * v_len / p.amount)::int; v_mc := false;
  else
    v_new_days := v_old_days; v_mc := p.month_credited;
  end if;

  v_old_day := (r.received_at at time zone 'Africa/Kampala')::date;
  v_new_day := (p_received_at at time zone 'Africa/Kampala')::date;
  v_first := not exists (
    select 1 from public.payment_receipts
    where tenant_id = r.tenant_id and id <> r.id and received_at < r.received_at
  );

  -- A cash payment record that matches this receipt exactly is kept in step (amount and date)
  if (select count(*) from public.cash_payments
      where tenant_id = r.tenant_id and status = 'confirmed' and paid_on = v_old_day
        and coalesce(confirmed_amount, amount) = r.amount) = 1 then
    update public.cash_payments
    set amount = p_amount, confirmed_amount = p_amount, paid_on = v_new_day
    where tenant_id = r.tenant_id and status = 'confirmed' and paid_on = v_old_day
      and coalesce(confirmed_amount, amount) = r.amount;
  end if;

  update public.payment_receipts
  set amount = p_amount, received_at = p_received_at, method = v_method, note = v_note
  where id = r.id;

  -- Credited days (and the month's length) are set in the same update, so the rental-time trigger has nothing left
  -- to add
  update public.payments
  set amount_paid = v_paid,
      status = case when v_full then 'paid' else 'pending' end,
      credited_days = case when v_mc then p.credited_days else v_new_days end,
      month_credited = v_mc,
      month_days = case when v_mc or v_new_days > 0 then v_len else p.month_days end,
      paid_at = case when v_full then (select max(received_at) from public.payment_receipts where payment_id = p.id) else null end,
      method = (select method from public.payment_receipts where payment_id = p.id order by received_at desc, created_at desc limit 1)
  where id = p.id;

  -- Rental time follows: the difference in days. A corrected first payment date moves the start, and the paid time
  -- moves with it by the same days (paid 1 December to 1 January, moved to 2 December → 2 December to 2 January), and
  -- so does the date the months run on from.
  if t.property_id is not null and t.lease_end is not null then
    v_end := t.lease_end + (v_new_days - v_old_days);
    v_new_start := case when v_first and t.lease_start = v_old_day then v_new_day else t.lease_start end;
    if v_first and t.lease_start = v_old_day and v_new_day <> v_old_day then
      v_end := v_end + (v_new_day - v_old_day);
      v_anchor := v_anchor + (v_new_day - v_old_day);
    end if;
    update public.tenants
    set lease_end = v_end,
        lease_start = v_new_start,
        rent_anchor = nullif(v_anchor, v_new_start)
    where id = t.id;
    -- never end before it started
    update public.tenants set lease_end = lease_start where id = t.id and lease_start is not null and lease_end < lease_start;
  end if;

  return json_build_object(
    'ok', true,
    'days_before', v_old_days,
    'days_after', v_new_days,
    'amount_paid', v_paid,
    'paid_in_full', v_full
  );
end $$;

revoke execute on function public.edit_receipt(uuid, bigint, timestamptz, text, text) from public, anon;
grant execute on function public.edit_receipt(uuid, bigint, timestamptz, text, text) to authenticated;

-- ── Utilities: how often → the days one amount pays for (a month 31 days, a year 12 months) ──
create or replace function public.utility_days(p_frequency text) returns int
language sql immutable set search_path = '' as $$
  select case p_frequency when 'daily' then 1 when 'weekly' then 7 when 'quarterly' then 93
    when 'half_yearly' then 186 when 'yearly' then 372 else 31 end;
$$;

-- The days the next payment of p_days days pays for (as 79): the oldest days not paid (or waiting) yet, from the first
-- day; never past one year from today, now 12 months (372 days), so a whole year's amount can always be paid
create or replace function public.utility_take_days(p_utility uuid, p_tenant uuid, p_days int) returns text[]
language plpgsql stable security definer set search_path = '' as $$
declare
  v_first date := public.utility_first_day(p_utility, p_tenant);
  v_at date;
  v_end date;
  v_left int := coalesce(p_days, 0);
  v_out text[] := '{}';
  r record;
begin
  if v_first is null then raise exception 'That utility was not found.'; end if;
  if v_left < 1 then raise exception 'That amount does not pay for one day. Enter more.'; end if;
  v_at := v_first;
  for r in
    select a, b from (
      select split_part(c, '/', 1)::date as a, split_part(c, '/', 2)::date as b
      from public.utility_payments x
      cross join lateral unnest(coalesce(x.covers, public.utility_month_covers(x.periods))) c
      where x.utility_id = p_utility and x.tenant_id = p_tenant and x.status in ('pending', 'confirmed')
    ) s
    where b >= v_first
    order by a, b
  loop
    exit when v_left = 0;
    if r.b < v_at then continue; end if;
    if r.a > v_at then
      v_end := least(r.a - 1, v_at + (v_left - 1));
      v_out := v_out || (to_char(v_at, 'YYYY-MM-DD') || '/' || to_char(v_end, 'YYYY-MM-DD'));
      v_left := v_left - (v_end - v_at + 1);
    end if;
    v_at := r.b + 1;
  end loop;
  if v_left > 0 then
    v_end := v_at + (v_left - 1);
    v_out := v_out || (to_char(v_at, 'YYYY-MM-DD') || '/' || to_char(v_end, 'YYYY-MM-DD'));
  end if;
  -- (said like rent: up to the day after the last day paid)
  if v_end > public.kampala_today() + 372 then
    raise exception 'That pays up to %, more than a year ahead. Pay a smaller amount.', to_char(v_end + 1, 'FMDD FMMonth YYYY');
  end if;
  return v_out;
end $$;
revoke execute on function public.utility_take_days(uuid, uuid, int) from public, anon, authenticated;

-- The days paid for, in full, like rent: from the first day to the day after the last day paid.
-- 1–31 January paid: "1 January 2027 – 1 February 2027" · one day, 13 December: "13 December 2026 – 14 December 2026" ·
-- apart: "1 October 2026 – 1 November 2026, 1 December 2026 – 1 January 2027"
create or replace function public.utility_covers_text(p_covers text[]) returns text
language sql stable set search_path = '' as $$
  select coalesce(string_agg(
    to_char(split_part(c, '/', 1)::date, 'FMDD FMMonth YYYY') || ' – ' || to_char(split_part(c, '/', 2)::date + 1, 'FMDD FMMonth YYYY'),
    ', ' order by c), '')
  from unnest(coalesce(p_covers, '{}'::text[])) c;
$$;

-- Utility payments made while a month was 30 days become 31-day months (once). For a utility paid every month,
-- 3 months, 6 months or year, each payment gets the days its amount pays for now: a month's amount 31 days instead of
-- 30 (UGX 45,000 of UGX 30,000 a month: 46 days instead of 45); a payment of whole calendar months (made before days
-- were counted) 31 days a month; if the utility's amount has changed since, 31 days for every 30. A payment that
-- already has its 31-day count keeps it. The days added go on the end of the payment, and the tenant's later payments
-- of that utility (waiting or confirmed) move on by as many days, so none overlap and none loses a day. A payment
-- turned down or cancelled gets its days on its end too (they are not paid days, so nothing moves for them).
do $$
declare
  v_count int;
begin
  if exists (select 1 from public.renta_once where name = 'utility_31_days') then
    return;
  end if;
  -- no payment is made while the days move
  lock table public.utility_payments in exclusive mode;

  with pay as (
    select x.id, x.utility_id, x.tenant_id, x.status, x.amount, x.periods, u.amount as unit,
      case u.frequency when 'quarterly' then 90 when 'half_yearly' then 180 when 'yearly' then 360 else 30 end as d30,
      case when cardinality(x.covers) > 0 then x.covers else public.utility_month_covers(x.periods) end as cv
    from public.utility_payments x
    join public.utilities u on u.id = x.utility_id
    where u.frequency in ('monthly', 'quarterly', 'half_yearly', 'yearly')
  ), counted as (
    select p.*, public.utility_covers_days(p.cv) as n,
      floor(p.amount::numeric * p.d30 / p.unit)::int as a30,
      floor(p.amount::numeric * (p.d30 / 30 * 31) / p.unit)::int as a31,
      p.cv = public.utility_month_covers(p.periods) as whole_months,
      (select count(distinct m) from unnest(p.periods) m)::int as months
    from pay p
  ), sized as (
    select c.id, c.utility_id, c.tenant_id, c.status, c.cv,
      greatest(0, case
        when c.n = c.a31 then c.n
        when c.n = c.a30 then c.a31
        when c.whole_months then 31 * c.months
        else floor(c.n * 31 / 30.0)::int
      end - c.n) as extra
    from counted c
    where c.n > 0
  ), parts as (
    select s.id, s.utility_id, s.tenant_id, s.status in ('pending', 'confirmed') as counts, s.extra,
      split_part(r.v, '/', 1)::date as a, split_part(r.v, '/', 2)::date as b,
      row_number() over (partition by s.id order by split_part(r.v, '/', 1)::date desc) = 1 as is_last
    from sized s
    cross join lateral unnest(s.cv) as r(v)
  ), moved as (
    -- the days added to the tenant's earlier payments of this utility (only paid or waiting days move others)
    select pt.id, pt.a, pt.b, pt.is_last, pt.extra,
      case when pt.counts then coalesce(sum(case when pt.is_last then pt.extra else 0 end) over (
        partition by pt.utility_id, pt.tenant_id, pt.counts
        order by pt.a, pt.id rows between unbounded preceding and 1 preceding), 0)::int else 0 end as shift
    from parts pt
  ), fresh as (
    select m.id, array_agg(
      to_char(m.a + m.shift, 'YYYY-MM-DD') || '/' || to_char(m.b + m.shift + case when m.is_last then m.extra else 0 end, 'YYYY-MM-DD')
      order by m.a) as covers
    from moved m
    group by m.id
  )
  update public.utility_payments x
  set covers = f.covers,
      days = public.utility_covers_days(f.covers),
      periods = (
        select array_agg(s.m order by s.m)
        from (
          select distinct to_char(g, 'YYYY-MM') as m
          from unnest(f.covers) c
          cross join lateral generate_series(
            date_trunc('month', split_part(c, '/', 1)::date::timestamp), split_part(c, '/', 2)::date::timestamp, interval '1 month'
          ) g
        ) s
      )
  from fresh f
  where x.id = f.id and x.covers is distinct from f.covers;
  get diagnostics v_count = row_count;

  insert into public.renta_once (name) values ('utility_31_days') on conflict (name) do nothing;
  if v_count > 0 then
    insert into public.admin_audit (actor, action, target_type, target_id, summary)
    values (null, 'utilities.month_31_days', 'utility_payment', null,
      format('Utility months are 31 days now: %s utility payment%s moved to 31-day months', v_count,
        case when v_count = 1 then '' else 's' end));
  end if;
end $$;

-- ── Subscriptions: a month is 31 days, a year 12 months ──
create or replace function public.subscription_days(p_months int) returns int
language sql immutable set search_path = '' as $$
  select 31 * greatest(coalesce(p_months, 1), 1);
$$;
revoke execute on function public.subscription_days(int) from public, anon;
grant execute on function public.subscription_days(int) to authenticated, service_role;

-- Confirming a subscription (as 61): the landlord is told the day it ends, not how many days it is
create or replace function public.admin_confirm_subscription_payment(p_id uuid) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  r public.subscription_payments;
  p record;
  v_start date;
  v_end date;
begin
  perform public.admin_require();
  select * into r from public.subscription_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if r.status <> 'pending' then raise exception 'This payment has already been %.', r.status; end if;
  select * into p from public.profiles where id = r.landlord_id for update;

  v_start := case when p.subscription_until >= public.kampala_today() then p.subscription_until + 1 else public.kampala_today() end;
  v_end := v_start + public.subscription_days(r.months) - 1;

  update public.profiles set subscription_until = v_end, subscription_plan = r.plan, subscription_tier = r.tier where id = r.landlord_id;
  update public.subscription_payments
  set status = 'confirmed', period_start = v_start, period_end = v_end, reviewed_by = auth.uid(), reviewed_at = now()
  where id = r.id;

  insert into public.staff_notifications (user_id, type, title, body, url)
  values (r.landlord_id, 'subscription', 'Subscription renewed',
    format('Thank you! Your %s scale %s payment of %s was received. Your Renta UG subscription now runs until %s.',
      initcap(r.tier), r.plan, public.ugx(r.amount), to_char(v_end + 1, 'FMDD Mon YYYY')),
    '/landlord/subscription');
  perform public.admin_log('subscription.confirm', 'landlord', r.landlord_id,
    format('Confirmed %s %s scale %s subscription from %s, now runs to %s', public.ugx(r.amount), r.tier, r.plan,
      coalesce(nullif(p.full_name, ''), p.email), to_char(v_end + 1, 'FMDD Mon YYYY')));
  return json_build_object('until', v_end + 1, 'start', v_start);
end $$;

create or replace function public.admin_record_subscription_cash(
  p_landlord uuid, p_tier text, p_plan text, p_paid_on date default null, p_note text default null
) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  s public.billing_settings;
  p record;
  v_paid_on date := coalesce(p_paid_on, public.kampala_today());
  v_note text := nullif(left(trim(coalesce(p_note, '')), 200), '');
  v_units int;
  v_amount bigint;
  v_months int;
  v_start date;
  v_end date;
  v_id uuid;
begin
  perform public.admin_require();
  select * into p from public.profiles where id = p_landlord and role = 'landlord' for update;
  if not found then raise exception 'Landlord not found.'; end if;
  if p.subscription_exempt then raise exception 'This is the permanent free account: there is nothing to pay.'; end if;
  if p_tier not in ('small', 'big') then raise exception 'Choose Small scale or Big scale.'; end if;
  if p_plan not in ('monthly', 'yearly') then raise exception 'Choose monthly or yearly.'; end if;
  if v_paid_on > public.kampala_today() then raise exception 'The payment date cannot be in the future.'; end if;
  if v_paid_on < public.kampala_today() - 366 then raise exception 'The payment date is more than a year ago.'; end if;

  select * into s from public.billing_settings where id = 1;
  v_units := public.landlord_unit_count(p_landlord);
  if p_tier = 'small' and v_units > s.small_max_units then
    raise exception 'This landlord has % houses and rooms. Small scale covers up to %, so choose Big scale.', v_units, s.small_max_units;
  end if;

  v_amount := case
    when p_tier = 'big' and p_plan = 'yearly' then s.big_yearly
    when p_tier = 'big' then s.big_monthly
    when p_plan = 'yearly' then s.small_yearly
    else s.small_monthly end;
  v_months := case p_plan when 'yearly' then 12 else 1 end;

  v_start := case when p.subscription_until >= public.kampala_today() then p.subscription_until + 1 else public.kampala_today() end;
  v_end := v_start + public.subscription_days(v_months) - 1;

  insert into public.subscription_payments (
    landlord_id, tier, plan, months, amount, network, sender_phone, sender_name, reference, paid_on,
    status, period_start, period_end, reviewed_by, reviewed_at, note
  ) values (
    p_landlord, p_tier, p_plan, v_months, v_amount, 'cash', null, 'CASH', null, v_paid_on,
    'confirmed', v_start, v_end, auth.uid(), now(), v_note
  ) returning id into v_id;

  update public.profiles set subscription_until = v_end, subscription_plan = p_plan, subscription_tier = p_tier where id = p_landlord;

  insert into public.staff_notifications (user_id, type, title, body, url)
  values (p_landlord, 'subscription', 'Subscription paid in cash',
    format('Thank you! Renta UG received your cash payment of %s for %s scale, %s. Your subscription now runs until %s.',
      public.ugx(v_amount), initcap(p_tier), p_plan, to_char(v_end + 1, 'FMDD Mon YYYY')),
    '/landlord/subscription');
  perform public.admin_log('subscription.cash', 'landlord', p_landlord,
    format('Recorded %s cash for %s scale %s subscription from %s, now runs to %s%s', public.ugx(v_amount), p_tier, p_plan,
      coalesce(nullif(p.full_name, ''), p.email), to_char(v_end + 1, 'FMDD Mon YYYY'), coalesce(' (' || v_note || ')', '')));

  return json_build_object('id', v_id, 'amount', v_amount, 'start', v_start, 'until', v_end + 1);
end $$;
revoke execute on function public.admin_record_subscription_cash(uuid, text, text, date, text) from public, anon;
grant execute on function public.admin_record_subscription_cash(uuid, text, text, date, text) to authenticated;

-- ────────────── 86_change_room.sql ──────────────

-- 86 · Change a tenant's room (safe to run again; nothing is deleted)
--
--  • move_tenant(tenant, room): the landlord (or the main admin) moves a current tenant to another empty house or room
--    of the same landlord. It is the same tenancy: the tenant keeps their paid time (paid up to), their rent months,
--    receipts and payments, their own agreement and the utility days they paid for. Rent months already made keep
--    their room and their rent; the next ones are the new room's rent. Utilities follow the new room.
--  • The tenant is told. The landlord gets it in their inbox and on their phone ("Tenant moved to another room"; when
--    the main admin does it: "Tenant moved by Renta UG", and it is in the admin's activity).

create or replace function public.move_tenant(p_tenant_id uuid, p_property_id uuid) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_admin boolean := public.is_superadmin();
  t public.tenants%rowtype;
  v_new record;
  v_from text;
  v_to text;
begin
  if not v_admin and not public.is_landlord() then
    raise exception 'Only landlords can change a tenant''s room.';
  end if;
  select * into t from public.tenants where id = p_tenant_id for update;
  if not found or (not v_admin and t.landlord_id <> me) then
    raise exception 'Tenant not found.';
  end if;
  if t.property_id is null then
    raise exception 'This tenancy has ended. Add them back to a house or room instead.';
  end if;
  if not v_admin and not public.landlord_subscribed(me) then
    raise exception 'Your Renta UG subscription has ended. Renew it on the Subscription page to keep managing your properties.';
  end if;
  if p_property_id is null then
    raise exception 'Choose the room to move them to.';
  end if;
  if p_property_id = t.property_id then
    raise exception '% already lives there. Choose another room.', t.full_name;
  end if;

  -- The new room: the same landlord's, and empty. Locked, so two moves never take the same room.
  select p.id, p.landlord_id, p.rent, p.name || coalesce(' · ' || r.name, '') as place
  into v_new
  from public.properties p
  left join public.rentals r on r.id = p.rental_id
  where p.id = p_property_id
  for update of p;
  if not found or v_new.landlord_id <> t.landlord_id then
    raise exception 'That room was not found.';
  end if;
  if exists (select 1 from public.tenants where property_id = p_property_id) then
    raise exception 'Someone already lives in %. Choose an empty room.', v_new.place;
  end if;

  select p.name || coalesce(' · ' || r.name, '') into v_from
  from public.properties p
  left join public.rentals r on r.id = p.rental_id
  where p.id = t.property_id;
  v_from := coalesce(v_from, 'their old room');
  v_to := v_new.place;

  update public.tenants set property_id = p_property_id where id = t.id;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (t.landlord_id, t.id, 'general', 'Your room has changed',
    format('%s moved you from %s to %s.%s Your paid time and your payments stay as they are.',
      case when v_admin then 'Renta UG' else 'Your landlord' end, v_from, v_to,
      case when coalesce(v_new.rent, 0) > 0 then format(' The rent there is %s a month.', public.ugx(v_new.rent)) else '' end));

  if v_admin then
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (t.landlord_id, 'admin', 'Tenant moved by Renta UG',
      format('Renta UG moved %s from %s to %s. %s is now empty.', t.full_name, v_from, v_to, v_from),
      '/landlord/tenants/' || t.id::text);
    perform public.admin_log('tenant.move', 'tenant', t.id, format('Moved %s from %s to %s', t.full_name, v_from, v_to));
  else
    -- The landlord's own inbox and phone: what they just did
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (t.landlord_id, 'tenant', 'Tenant moved to another room',
      format('You moved %s from %s to %s. %s is now empty. Their paid time stays the same%s.', t.full_name, v_from, v_to, v_from,
        case when t.lease_end is not null then format(': their rent ends on %s', to_char(t.lease_end, 'FMDD Mon YYYY')) else '' end),
      '/landlord/tenants/' || t.id::text);
  end if;

  return json_build_object('tenant_id', t.id, 'property_id', p_property_id, 'from', v_from, 'to', v_to, 'rent', v_new.rent);
end $$;
revoke execute on function public.move_tenant(uuid, uuid) from public, anon;
grant execute on function public.move_tenant(uuid, uuid) to authenticated;

-- ────────────── 87_landlord_alerts.sql ──────────────

-- 87 · Landlord alerts: important things reach the landlord's inbox and their phone (safe to run again)
--
-- Each one is a row in the landlord's inbox (staff_notifications). Every inbox row is also sent to the notification
-- bar of their phones (server/push.js) and drops down in the app while it is open (NotificationToast).
--   • a rent payment confirmed or recorded, by the landlord or by Renta UG ("Payment confirmed", "Payment recorded"),
--     with the day the tenant's rent now ends; and one the landlord reversed
--   • a utility payment confirmed or recorded
--   • a new tenant added by the landlord (or by Renta UG). A tenant who joins with a room code already sends
--     "Tenant connected" (database/31).
--   • a tenancy the landlord ended (or a request to leave they approved). Renta UG tells them itself when it ends one.
--   • a tenant moved to another room: database/86 move_tenant
-- Only what a signed-in person does is told: changes made in the SQL editor (like this update) send nothing.

-- "Room 3 · Kira Rentals", or the house's name
create or replace function public.landlord_alert_place(p_property uuid) returns text
language sql stable security definer set search_path = '' as $$
  select p.name || coalesce(' · ' || r.name, '')
  from public.properties p
  left join public.rentals r on r.id = p.rental_id
  where p.id = p_property;
$$;
revoke execute on function public.landlord_alert_place(uuid) from public, anon, authenticated;

-- The tenant's page (every tenant, with a smartphone or without, has the same page)
create or replace function public.landlord_alert_url(p_tenant uuid) returns text
language sql immutable set search_path = '' as $$
  select '/landlord/tenants/' || p_tenant::text;
$$;
revoke execute on function public.landlord_alert_url(uuid) from public, anon, authenticated;

-- ── Rent: a payment confirmed or recorded, or reversed by the landlord ──
-- (confirm_cash_payment and reverse_payment change the tenant's paid time first, so lease_end is the new end here)
create or replace function public.landlord_alert_cash() returns trigger
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_was text;
  t public.tenants%rowtype;
  v_place text;
  v_charge uuid;
  v_receipt uuid;
  v_by text;
begin
  if auth.uid() is null then return null; end if;
  if tg_op = 'UPDATE' then v_was := old.status; end if;
  if v_was is not distinct from new.status then return null; end if;
  select * into t from public.tenants where id = new.tenant_id;
  if not found then return null; end if;
  v_place := coalesce(public.landlord_alert_place(coalesce(t.property_id, t.last_property_id)), 'their room');

  if new.status = 'confirmed' then
    -- The rent month it paid: its receipts are saved in the moment it is confirmed
    select r.id, r.payment_id into v_receipt, v_charge
    from public.payment_receipts r
    where r.tenant_id = new.tenant_id and r.created_at = new.reviewed_at
    order by r.received_at, r.id
    limit 1;
    v_by := case when new.reviewed_role = 'superadmin' then 'superadmin' when new.submitted_role = 'landlord' then 'recorded' else 'confirmed' end;
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (new.landlord_id, 'payment',
      case v_by when 'superadmin' then 'Payment confirmed by Renta UG' when 'recorded' then 'Payment recorded' else 'Payment confirmed' end,
      format('%s %s from %s (%s), paid by %s on %s.%s',
        case v_by when 'superadmin' then 'Renta UG confirmed' when 'recorded' then 'You recorded' else 'You confirmed' end,
        public.ugx(coalesce(new.confirmed_amount, new.amount)), t.full_name, v_place,
        public.method_word(new.method), to_char(new.paid_on, 'FMDD Mon YYYY'),
        case when t.property_id is not null and t.lease_end is not null
          then format(' Their rent now ends on %s.', to_char(t.lease_end, 'FMDD Mon YYYY')) else '' end),
      case when v_charge is not null then '/landlord/payments/' || v_charge::text || '?receipt=' || v_receipt::text
           else public.landlord_alert_url(t.id) end);
  elsif new.status = 'reversed' and v_was = 'confirmed' and new.reversed_role = 'landlord' then
    -- (Renta UG's reversals are told by reverse_payment itself)
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (new.landlord_id, 'payment', 'Payment reversed',
      format('You reversed %s from %s (%s), paid on %s. It no longer counts towards their rent.%s',
        public.ugx(coalesce(new.confirmed_amount, new.amount)), t.full_name, v_place, to_char(new.paid_on, 'FMDD Mon YYYY'),
        case when t.property_id is null then ''
             when t.lease_end is null then ' They have no paid rental time now.'
             else format(' Their rent now ends on %s.', to_char(t.lease_end, 'FMDD Mon YYYY')) end),
      public.landlord_alert_url(t.id));
  end if;
  return null;
exception when others then
  -- An alert never stops the payment itself
  raise warning 'landlord alert (rent): %', sqlerrm;
  return null;
end $$;
revoke execute on function public.landlord_alert_cash() from public, anon, authenticated;

drop trigger if exists landlord_alert_cash on public.cash_payments;
create trigger landlord_alert_cash
  after insert or update of status on public.cash_payments
  for each row execute function public.landlord_alert_cash();

-- ── Utilities: a payment confirmed or recorded ──
create or replace function public.landlord_alert_utility() returns trigger
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_was text;
  t public.tenants%rowtype;
  v_covers text;
  v_mine boolean := coalesce(new.submitted_role = 'landlord', false);
begin
  if auth.uid() is null then return null; end if;
  if tg_op = 'UPDATE' then v_was := old.status; end if;
  if new.status <> 'confirmed' or v_was is not distinct from new.status then return null; end if;
  select * into t from public.tenants where id = new.tenant_id;
  v_covers := coalesce(public.utility_covers_text(new.covers), '');
  insert into public.staff_notifications (user_id, type, title, body, url)
  values (new.landlord_id, 'utility',
    case when v_mine then 'Utility payment recorded' else 'Utility payment confirmed' end,
    format('%s %s for %s from %s (%s)%s.',
      case when v_mine then 'You recorded' else 'You confirmed' end,
      public.ugx(new.amount), new.utility_name, coalesce(t.full_name, 'a tenant'),
      coalesce(public.landlord_alert_place(coalesce(t.property_id, t.last_property_id)), 'their room'),
      case when v_covers <> '' then ': ' || v_covers else '' end),
    '/landlord/utilities/payment/' || new.id::text);
  return null;
exception when others then
  raise warning 'landlord alert (utility): %', sqlerrm;
  return null;
end $$;
revoke execute on function public.landlord_alert_utility() from public, anon, authenticated;

drop trigger if exists landlord_alert_utility on public.utility_payments;
create trigger landlord_alert_utility
  after insert or update of status on public.utility_payments
  for each row execute function public.landlord_alert_utility();

-- ── Tenants: a new tenant added, a tenancy ended ──
create or replace function public.landlord_alert_tenant() returns trigger
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_mine boolean;
  v_place text;
begin
  if me is null then return null; end if;
  v_mine := coalesce(me = new.landlord_id, false);
  if tg_op = 'INSERT' then
    -- A tenant who joined with a room code sends "Tenant connected" instead
    if new.property_id is null or not (v_mine or public.is_superadmin()) then return null; end if;
    v_place := coalesce(public.landlord_alert_place(new.property_id), 'a room');
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (new.landlord_id, 'tenant',
      case when v_mine then 'New tenant added' else 'Tenant added by Renta UG' end,
      format('%s %s to %s.%s',
        case when v_mine then 'You added' else 'Renta UG added' end, new.full_name, v_place,
        case when new.lease_end is not null then format(' Their rent ends on %s.', to_char(new.lease_end, 'FMDD Mon YYYY'))
             else ' Their rental time starts on the day they pay their first rent.' end),
      public.landlord_alert_url(new.id));
  elsif old.property_id is not null and new.property_id is null and v_mine then
    v_place := coalesce(public.landlord_alert_place(old.property_id), 'their room');
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (new.landlord_id, 'move_out', 'Tenancy ended',
      format('The tenancy of %s in %s has ended. %s is now empty. Their payments stay in Records.', new.full_name, v_place, v_place),
      '/landlord/records');
  end if;
  return null;
exception when others then
  raise warning 'landlord alert (tenant): %', sqlerrm;
  return null;
end $$;
revoke execute on function public.landlord_alert_tenant() from public, anon, authenticated;

drop trigger if exists landlord_alert_tenant on public.tenants;
create trigger landlord_alert_tenant
  after insert or update of property_id on public.tenants
  for each row execute function public.landlord_alert_tenant();

-- ────────────── 88_tenant_email_first_login.sql ──────────────

-- 88 · A tenant added with their email signs in the first time with it (safe to run again)
--
-- A landlord adds a tenant with a smartphone by their email or phone number and connects them at once ("Connect them to
-- the app? Now"): their login is made for them (server/admin.js giveTenantAppAccess). Their first sign-in with that
-- email needs no password and no code: they go straight to adding their details and choosing a password, then their
-- dashboard, the same as a tenant who signs in the first time with their phone number (database/25).
--
-- login_email_status (database/19) now also answers:
--   'tenant_first_login' → a tenant whose login was made by their landlord and who has not chosen a password yet

create or replace function public.login_email_status(p_email text) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select case
       when p.role = 'landlord' and not p.active then 'suspended'
       when p.role = 'landlord' and p.must_change_password then 'first_login'
       when p.role = 'landlord' then 'landlord'
       when p.role = 'tenant' and p.must_change_password then 'tenant_first_login'
       when p.role = 'tenant' then 'tenant'
       else 'not_found'
     end
     from public.profiles p
     where lower(p.email) = lower(trim(p_email))
     limit 1),
    'not_found');
$$;

revoke execute on function public.login_email_status(text) from public;
grant execute on function public.login_email_status(text) to anon, authenticated;

-- ────────────── 89_rent_calendar_months.sql ──────────────

-- 89 · A rent month runs to the same date of the next month again, for every tenant (safe to run again)
--
--  A month paid from 30 November ends on 30 December; from 1 January, on 1 February; from 31 January, on 28 February
--  (then back on the 31st: 31 March, 30 April…). This is the rule of database/82. database/85 had made every month
--  31 days (30 November → 31 December), which is not what the app should do, so:
--   • the month functions are the calendar ones of 82 again (rent_months_between, rent_on_anchor, rent_month_end), so
--     every payment from now on (extend_rental_time of 82, edit_receipt of 85, which call them) counts calendar months
--   • once (renta_once 'rent_calendar_months'), every current tenant's paid time is counted again with calendar months,
--     from the day their rental time started: each month that has given time, in order, is a calendar month from where
--     the one before it ended (a month paid in full, or counted whole under the old 60% rule: the whole month; one
--     part paid: what it paid of its rent × the days of that month, rounded down). Their paid-up-to date
--     (tenants.lease_end) is where the last one ends. Months that were 31 days (or 30, before calendar months) become
--     28 to 31 days, so a paid-up-to date can move a few days, back or on, to the right date.
--  No payment, receipt or amount changes. Former tenants (Records) keep their dates. A tenant whose dates cannot be
--  counted again (their paid time does not start from their first day) keeps theirs too. Running this file again
--  changes nothing. The rent trigger (extend_rental_time) watches only status and amount_paid, which stay as they are,
--  so it adds nothing here. Tenants are still only ever told "a month".

-- ── The calendar month functions (as 82) ──
-- Whole calendar months from p_from to p_to: p_from plus that many months is not after p_to (0 when p_to is before)
create or replace function public.rent_months_between(p_from date, p_to date) returns int
language sql immutable set search_path = '' as $$
  select case
    when p_from is null or p_to is null or p_to < p_from then 0
    else (select case when (p_from + make_interval(months => x.n))::date > p_to then x.n - 1 else x.n end
          from (select ((extract(year from p_to) - extract(year from p_from)) * 12
                        + extract(month from p_to) - extract(month from p_from))::int as n) x)
  end;
$$;

-- Is p_day one of the dates the months run on from p_anchor (p_anchor plus whole months, kept within the month)?
create or replace function public.rent_on_anchor(p_day date, p_anchor date) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(p_anchor <= p_day
    and (p_anchor + make_interval(months => public.rent_months_between(p_anchor, p_day)))::date = p_day, false);
$$;

-- The day a rent month that starts on p_start ends: the same date of the next month. Months run on from p_anchor (the
-- day the rental time started, or tenants.rent_anchor), so a month that had to end early (31st → 28 February) is
-- followed by one that is back on the anchor's date (→ 31 March). A start that is not one of those dates: simply one
-- month later (extend_rental_time and edit_receipt then make that start the anchor).
create or replace function public.rent_month_end(p_start date, p_anchor date) returns date
language sql immutable set search_path = '' as $$
  select case
    when public.rent_on_anchor(p_start, p_anchor)
      then (p_anchor + make_interval(months => public.rent_months_between(p_anchor, p_start) + 1))::date
    else (p_start + interval '1 month')::date
  end;
$$;
revoke execute on function public.rent_months_between(date, date) from public, anon;
revoke execute on function public.rent_on_anchor(date, date) from public, anon;
revoke execute on function public.rent_month_end(date, date) from public, anon;
grant execute on function public.rent_months_between(date, date) to authenticated, service_role;
grant execute on function public.rent_on_anchor(date, date) to authenticated, service_role;
grant execute on function public.rent_month_end(date, date) to authenticated, service_role;

-- ── Every current tenant's paid time, counted again with calendar months (once) ──
do $$
declare
  t record;
  m record;
  v_cur date;
  v_anchor date;
  v_len int;
  v_days int;
  v_new_anchor date;
  v_months int := 0;
  v_tenants int := 0;
  v_kept int := 0;
begin
  if exists (select 1 from public.renta_once where name = 'rent_calendar_months') then
    return;
  end if;
  -- no payment is confirmed while the dates change
  lock table public.payments in exclusive mode;
  lock table public.tenants in exclusive mode;

  for t in
    select x.id, x.lease_start, x.lease_end, x.rent_anchor,
      coalesce((
        select sum(case when p.month_credited then coalesce(p.month_days, 30) else p.credited_days end)
        from public.payments p
        where p.tenant_id = x.id and p.amount > 0 and (p.month_credited or coalesce(p.credited_days, 0) > 0)
      ), 0)::int as given
    from public.tenants x
    where x.property_id is not null and x.lease_end is not null
  loop
    continue when t.given = 0; -- no month has given time (a paid-up-to date typed in): nothing to count
    -- Where their paid time starts: the paid-up-to date less the days every month gave (normally their first day)
    v_cur := t.lease_end - t.given;
    if t.lease_start is not null and v_cur < t.lease_start then
      v_kept := v_kept + 1; -- the months do not add up from their first day: their dates stay as they are
      continue;
    end if;
    v_anchor := v_cur;

    for m in
      select p.id, p.amount, p.amount_paid, p.month_credited, coalesce(p.credited_days, 0) as credited_days, p.month_days
      from public.payments p
      where p.tenant_id = t.id and p.amount > 0 and (p.month_credited or coalesce(p.credited_days, 0) > 0)
      order by p.period, p.created_at, p.id
    loop
      -- A month that starts off the anchor's dates makes its own start the anchor (as extend_rental_time does)
      if not public.rent_on_anchor(v_cur, v_anchor) then
        v_anchor := v_cur;
      end if;
      v_len := public.rent_month_end(v_cur, v_anchor) - v_cur;
      v_days := case
        when m.month_credited then v_len
        else least(v_len, greatest(0, floor(m.amount_paid::numeric * v_len / m.amount)::int))
      end;
      if m.month_days is distinct from v_len or (not m.month_credited and m.credited_days <> v_days) then
        update public.payments
        set month_days = v_len,
            credited_days = case when m.month_credited then credited_days else v_days end
        where id = m.id;
        v_months := v_months + 1;
      end if;
      v_cur := v_cur + v_days;
    end loop;

    -- The paid-up-to date, and the date the next months run on from (empty: their first day, as extend_rental_time)
    v_new_anchor := nullif(v_anchor, t.lease_start);
    if t.lease_end <> v_cur or t.rent_anchor is distinct from v_new_anchor then
      update public.tenants set lease_end = v_cur, rent_anchor = v_new_anchor where id = t.id;
      v_tenants := v_tenants + 1;
    end if;
  end loop;

  insert into public.renta_once (name) values ('rent_calendar_months') on conflict (name) do nothing;
  if v_months > 0 or v_tenants > 0 then
    insert into public.admin_audit (actor, action, target_type, target_id, summary)
    values (null, 'rent.calendar_months', 'payment', null,
      format('Rent months are calendar months again: %s rent month%s and the dates of %s tenant%s counted again%s',
        v_months, case when v_months = 1 then '' else 's' end, v_tenants, case when v_tenants = 1 then '' else 's' end,
        case when v_kept > 0 then format(' (%s kept as they were)', v_kept) else '' end));
  end if;
end $$;

-- ────────────── 90_february_month_30_days.sql ──────────────

-- 90 · A rent month is never shorter than 30 days: a month through February is 30 days, into March (safe to run again)
--
--  A rent month is still a calendar month (database/82 and 89: 30 November → 30 December, 1 January → 1 February), but
--  one that would be shorter than 30 days (only a month through February is) is 30 days: from 10 February 2027 it runs
--  to 12 March, from 31 January 2027 to 2 March (in a leap year one day less: 10 February 2028 → 11 March). The months
--  after it run on from there (12 March → 12 April → 12 May): a month that starts off the dates the months ran on makes
--  its start the new date, as extend_rental_time (82) and edit_receipt (85) already do.
--   • rent_month_end (89) is replaced, so every payment from now on (extend_rental_time of 82 and edit_receipt of 85,
--     which call it) counts a month through February as 30 days
--   • once (renta_once 'rent_month_30_days'), every current tenant's paid time is counted again, the same way as 89,
--     with this rule: from the day their rental time started, each month that has given time, in order, runs on from
--     where the one before it ended (a month paid in full, or counted whole under the old 60% rule: the whole month;
--     one part paid: what it paid of its rent × the days of that month, rounded down). Their paid-up-to date
--     (tenants.lease_end) is where the last one ends: 1 or 2 days later for each month through February they paid.
--  In the app each month is shown starting the day after the one before it ended (ended on 12 March → the next starts
--  on 13 March); the dates saved here stay the day one month ends and the next runs on from.
--  No payment, receipt or amount changes. Former tenants (Records) keep their dates. A tenant whose dates cannot be
--  counted again (their paid time does not start from their first day) keeps theirs too. Running this file again
--  changes nothing. The rent trigger (extend_rental_time) watches only status and amount_paid, which stay as they are,
--  so it adds nothing here. Tenants are still only ever told "a month".

-- ── The day a rent month ends: the same date of the next month (as 89), and never less than 30 days ──
-- Months run on from p_anchor (the day the rental time started, or tenants.rent_anchor), so a month that had to end
-- early (31 March → 30 April) is followed by one back on the anchor's date (→ 31 May). A start that is not one of those
-- dates: simply one month later (extend_rental_time and edit_receipt then make that start the anchor). A month shorter
-- than 30 days (through February) is 30 days.
create or replace function public.rent_month_end(p_start date, p_anchor date) returns date
language sql immutable set search_path = '' as $$
  select greatest(
    case
      when public.rent_on_anchor(p_start, p_anchor)
        then (p_anchor + make_interval(months => public.rent_months_between(p_anchor, p_start) + 1))::date
      else (p_start + interval '1 month')::date
    end,
    p_start + 30);
$$;
revoke execute on function public.rent_month_end(date, date) from public, anon;
grant execute on function public.rent_month_end(date, date) to authenticated, service_role;

-- ── Every current tenant's paid time, counted again with this rule (once) ──
do $$
declare
  t record;
  m record;
  v_cur date;
  v_anchor date;
  v_len int;
  v_days int;
  v_new_anchor date;
  v_months int := 0;
  v_tenants int := 0;
  v_kept int := 0;
begin
  if exists (select 1 from public.renta_once where name = 'rent_month_30_days') then
    return;
  end if;
  -- no payment is confirmed while the dates change
  lock table public.payments in exclusive mode;
  lock table public.tenants in exclusive mode;

  for t in
    select x.id, x.lease_start, x.lease_end, x.rent_anchor,
      coalesce((
        select sum(case when p.month_credited then coalesce(p.month_days, 30) else p.credited_days end)
        from public.payments p
        where p.tenant_id = x.id and p.amount > 0 and (p.month_credited or coalesce(p.credited_days, 0) > 0)
      ), 0)::int as given
    from public.tenants x
    where x.property_id is not null and x.lease_end is not null
  loop
    continue when t.given = 0; -- no month has given time (a paid-up-to date typed in): nothing to count
    -- Where their paid time starts: the paid-up-to date less the days every month gave (normally their first day)
    v_cur := t.lease_end - t.given;
    if t.lease_start is not null and v_cur < t.lease_start then
      v_kept := v_kept + 1; -- the months do not add up from their first day: their dates stay as they are
      continue;
    end if;
    v_anchor := v_cur;

    for m in
      select p.id, p.amount, p.amount_paid, p.month_credited, coalesce(p.credited_days, 0) as credited_days, p.month_days
      from public.payments p
      where p.tenant_id = t.id and p.amount > 0 and (p.month_credited or coalesce(p.credited_days, 0) > 0)
      order by p.period, p.created_at, p.id
    loop
      -- A month that starts off the anchor's dates makes its own start the anchor (as extend_rental_time does)
      if not public.rent_on_anchor(v_cur, v_anchor) then
        v_anchor := v_cur;
      end if;
      v_len := public.rent_month_end(v_cur, v_anchor) - v_cur;
      v_days := case
        when m.month_credited then v_len
        else least(v_len, greatest(0, floor(m.amount_paid::numeric * v_len / m.amount)::int))
      end;
      if m.month_days is distinct from v_len or (not m.month_credited and m.credited_days <> v_days) then
        update public.payments
        set month_days = v_len,
            credited_days = case when m.month_credited then credited_days else v_days end
        where id = m.id;
        v_months := v_months + 1;
      end if;
      v_cur := v_cur + v_days;
    end loop;

    -- The paid-up-to date, and the date the next months run on from (empty: their first day, as extend_rental_time)
    v_new_anchor := nullif(v_anchor, t.lease_start);
    if t.lease_end <> v_cur or t.rent_anchor is distinct from v_new_anchor then
      update public.tenants set lease_end = v_cur, rent_anchor = v_new_anchor where id = t.id;
      v_tenants := v_tenants + 1;
    end if;
  end loop;

  insert into public.renta_once (name) values ('rent_month_30_days') on conflict (name) do nothing;
  if v_months > 0 or v_tenants > 0 then
    insert into public.admin_audit (actor, action, target_type, target_id, summary)
    values (null, 'rent.month_30_days', 'payment', null,
      format('A rent month through February is 30 days: %s rent month%s and the dates of %s tenant%s counted again%s',
        v_months, case when v_months = 1 then '' else 's' end, v_tenants, case when v_tenants = 1 then '' else 's' end,
        case when v_kept > 0 then format(' (%s kept as they were)', v_kept) else '' end));
  end if;
end $$;

-- ────────────── 91_paid_ahead_start_notice.sql ──────────────

-- 91 · A payment made ahead: the tenant is told when it starts (safe to run again; nothing is deleted or changed)
--
--  A tenant's page now shows their CURRENT payment (money that paid two months is one payment: from the day its first
--  month starts to the day its last month ends) and, below it, each payment made while days were still left (paid
--  ahead). That one starts the day after the one before it ends, and then it is the current payment.
--   • rent_payment_times(tenant): the rental time of each of their payments, counted the same way as the app
--     (src/utils/rentWindows.js rentWindows and paymentSpans). Working back from their paid-up-to day, each receipt gets
--     the days it bought, one after the other: a month paid in full gives the whole month; part of it gives what it
--     paid of that month's rent × the days of that month, rounded down.
--   • send_payment_start_notices(): on the day a payment made ahead starts, its tenant gets a notification (type
--     'payment', once a day: payment_started:<tenant>:<day>), in the daytime (8:00–20:00 Kampala). pg_cron runs it
--     every hour. A payment confirmed on the day it starts is not announced again: its confirmation already said so.
--   • confirm_cash_payment (82) is replaced. It works the same, but the message for a payment made while days are still
--     left says when it starts and ends ("This payment starts on 11 Jan 2027, when your current one ends, and runs to
--     12 Mar 2027.") instead of "Your rent now runs to …".
--  Tenants are still only ever told "a month", never how many days a month is.

-- ── The rental time of each payment of a tenant (all its receipts together: one per rent month it paid) ──
--  created_at / received_at: the payment (its receipts share them); from_day: the day the time before it ended, where it
--  runs on from (shown, it starts the day after; the first payment of the rental time starts on its own day); to_day:
--  the day it ends; days: how many days it bought. Only payments that bought time.
create or replace function public.rent_payment_times(p_tenant uuid)
returns table (created_at timestamptz, received_at timestamptz, from_day date, to_day date, days int)
language sql stable set search_path = '' as $$
  with tn as (
    select x.lease_end, coalesce(x.rent_anchor, x.lease_start, x.lease_end) as anchor
    from public.tenants x
    where x.id = p_tenant and x.lease_end is not null
  ),
  rc as (
    -- every receipt, and how much of its rent month was paid once it came in (the receipts of one month, oldest first)
    select pr.id, pr.payment_id, pr.created_at, pr.received_at, p.period,
      sum(pr.amount) over w as total,
      p.amount as rent,
      p.month_credited,
      coalesce(p.credited_days, 0) as credited,
      -- how many days that rent month is: fixed once it gave time; counted before calendar months: 30; not given any
      -- time yet: from where the paid time ends
      coalesce(nullif(p.month_days, 0),
        case when p.month_credited or coalesce(p.credited_days, 0) > 0 then 30
             else public.rent_month_end(tn.lease_end, tn.anchor) - tn.lease_end end) as len
    from public.payment_receipts pr
    join public.payments p on p.id = pr.payment_id
    cross join tn
    where pr.tenant_id = p_tenant
    window w as (partition by pr.payment_id order by pr.received_at, pr.created_at, pr.id
                 rows between unbounded preceding and current row)
  ),
  upto as (
    -- the days of that month paid for by then: paid in full (or counted whole under the old 60% rule) → the whole month
    select rc.*,
      case
        when rc.total >= rc.rent or (rc.month_credited and rc.credited = 0 and rc.total * 10 >= rc.rent * 6) then rc.len
        when rc.rent > 0 then floor(greatest(rc.total, 0)::numeric * rc.len / rc.rent)::int
        else 0
      end as up_to
    from rc
  ),
  bought as (
    -- what each receipt added to it
    select u.*,
      greatest(0, u.up_to - coalesce(max(u.up_to) over (partition by u.payment_id order by u.received_at, u.created_at, u.id
                                                        rows between unbounded preceding and 1 preceding), 0)) as got
    from upto u
  ),
  placed as (
    -- one after the other, working back from the paid-up-to day: each ends where the one after it starts
    select b.created_at, b.received_at, b.got,
      tn.lease_end - ((sum(b.got) over ())
        - (sum(b.got) over (order by b.received_at, b.created_at, b.period, b.id rows between unbounded preceding and current row)))::int as ends
    from bought b
    cross join tn
  )
  select x.created_at, x.received_at, min(x.ends - x.got), max(x.ends), sum(x.got)::int
  from placed x
  where x.got > 0
  group by x.created_at, x.received_at;
$$;
revoke execute on function public.rent_payment_times(uuid) from public, anon, authenticated;

-- ── The day a payment made ahead starts: tell the tenant ──
create or replace function public.send_payment_start_notices() returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_today date := public.kampala_today();
  v_day text := to_char(public.kampala_today(), 'YYYY-MM-DD');
  v_hour int := extract(hour from now() at time zone 'Africa/Kampala');
  t record;
  s record;
  v_n int := 0;
begin
  if v_hour < 8 or v_hour >= 20 then return 0; end if;
  for t in
    select tn.id, tn.landlord_id, tn.lease_start, tn.lease_end, pr.name as house
    from public.tenants tn
    left join public.properties pr on pr.id = tn.property_id
    where tn.property_id is not null
      and tn.user_id is not null
      and tn.lease_end >= v_today
      and not exists (select 1 from public.notifications x where x.dedupe_key = 'payment_started:' || tn.id::text || ':' || v_day)
  loop
    for s in
      select p.from_day, p.to_day, (p.received_at at time zone 'Africa/Kampala')::date as paid_on
      from public.rent_payment_times(t.id) p
      -- starts today (the time before it ended yesterday), and is not the first payment of their rental time
      where p.from_day + 1 = v_today
        and p.from_day is distinct from t.lease_start
        -- paid ahead: on or before the day the time before it ended
        and (p.received_at at time zone 'Africa/Kampala')::date <= p.from_day
        -- confirmed before today (confirmed today: the confirmation already told them)
        and (p.created_at at time zone 'Africa/Kampala')::date < v_today
      order by p.from_day
      limit 1
    loop
      insert into public.notifications (landlord_id, tenant_id, type, title, body, dedupe_key)
      values (t.landlord_id, t.id, 'payment', 'New payment started',
        format('Your new rent payment has started today, %s, and runs to %s%s. You paid it on %s.%s',
          to_char(v_today, 'FMDD Mon YYYY'),
          to_char(s.to_day, 'FMDD Mon YYYY'),
          coalesce(' for ' || t.house, ''),
          to_char(s.paid_on, 'FMDD Mon YYYY'),
          case when s.to_day < t.lease_end
            then format(' Your rent is paid up to %s.', to_char(t.lease_end, 'FMDD Mon YYYY')) else '' end),
        'payment_started:' || t.id::text || ':' || v_day)
      on conflict (dedupe_key) do nothing;
      if found then v_n := v_n + 1; end if;
    end loop;
  end loop;
  return v_n;
end $$;
revoke execute on function public.send_payment_start_notices() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'renta-payment-start-notices';
    perform cron.schedule('renta-payment-start-notices', '40 * * * *', 'select public.send_payment_start_notices()');
  end if;
exception when others then null;
end $$;

-- ── Confirm (as in 82): a payment made while days are still left says when it starts and ends ──
create or replace function public.confirm_cash_payment(p_id uuid, p_amount bigint default null) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c public.cash_payments;
  v_reviewer text;
  v_amount bigint;
  v_left bigint;
  v_take bigint;
  v_completed text[] := '{}';
  v_ahead int := 0;
  v_balance_after bigint;
  v_tenant record;
  v_rent bigint;
  v_period text;
  v_charge uuid;
  v_label text;
  v_paid_at timestamptz;
  v_old_end date;
  v_new_end date;
  v_debt int := 0;
  v_given int := 0;
  v_added int := 0;
  v_days int;
  v_day date;
  v_ends timestamptz;
  v_later boolean := false;
  r record;
begin
  select * into c from public.cash_payments where id = p_id for update;
  if not found then raise exception 'Payment not found.'; end if;
  if c.status <> 'pending' then raise exception 'This payment has already been %.', c.status; end if;
  v_reviewer := public.can_review_cash(c);

  v_amount := coalesce(p_amount, c.amount);
  if v_amount <= 0 then raise exception 'Enter an amount greater than zero.'; end if;
  -- Saved on the receipt and the rent month: "MTN Mobile Money", "Airtel Money", "Bank transfer" or "Cash"
  v_label := case
    when c.method = 'mobile_money' then case c.network when 'mtn' then 'MTN Mobile Money' when 'airtel' then 'Airtel Money' else 'Mobile money' end
    when c.method = 'bank' then 'Bank transfer'
    else 'Cash' end;
  v_paid_at := c.paid_on::timestamptz + interval '12 hours';

  select * into v_tenant from public.tenants where id = c.tenant_id;
  select rent into v_rent from public.properties where id = v_tenant.property_id;
  if v_amount > public.tenant_outstanding(c.tenant_id) then
    if v_tenant.property_id is null or coalesce(v_rent, 0) <= 0 then
      raise exception 'That is more than the unpaid rent of %, and there is no monthly rent to pay ahead.', public.ugx(public.tenant_outstanding(c.tenant_id));
    end if;
    if v_amount - public.tenant_outstanding(c.tenant_id) > v_rent * 24 then
      raise exception 'That pays more than 2 years ahead.';
    end if;
  end if;

  v_old_end := v_tenant.lease_end;
  v_day := case when v_old_end is null and c.submitted_role = 'tenant' then public.kampala_today() else c.paid_on end;
  v_ends := public.rent_ends_at(v_tenant.lease_end, v_tenant.rent_clock);
  if v_old_end is null and v_tenant.property_id is not null then
    -- The rental time starts: the months run on from this day
    update public.tenants set lease_start = v_day, rent_anchor = null where id = c.tenant_id;
  end if;

  v_left := v_amount;

  -- 1. Unpaid rent, oldest first
  for r in
    select * from public.payments
    where tenant_id = c.tenant_id and status = 'pending'
    order by due_date, period
    for update
  loop
    exit when v_left <= 0;
    v_take := least(v_left, r.amount - r.amount_paid);
    v_left := v_left - v_take;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, reference, note, received_at, recorded_by)
    values (r.id, c.tenant_id, c.landlord_id, v_take, v_label, c.txn_ref, c.note, v_paid_at, me);

    update public.payments
    set amount_paid = amount_paid + v_take,
        status = case when amount_paid + v_take >= amount then 'paid' else 'pending' end,
        paid_at = case when amount_paid + v_take >= amount then v_paid_at else paid_at end,
        method = v_label
    where id = r.id;

    if r.amount_paid + v_take >= r.amount then
      v_completed := v_completed || to_char(to_date(r.period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
  end loop;

  -- 2. Whatever is left pays the next months ahead
  while v_left > 0 loop
    v_period := public.next_rent_period(c.tenant_id);
    v_take := least(v_left, v_rent);

    insert into public.payments (landlord_id, tenant_id, property_id, period, amount, amount_paid, due_date, status, paid_at, method)
    values (
      c.landlord_id, c.tenant_id, v_tenant.property_id, v_period, v_rent, v_take,
      to_date(v_period || '-05', 'YYYY-MM-DD'),
      case when v_take >= v_rent then 'paid' else 'pending' end,
      case when v_take >= v_rent then v_paid_at end,
      v_label)
    returning id into v_charge;

    insert into public.payment_receipts (payment_id, tenant_id, landlord_id, amount, method, reference, note, received_at, recorded_by)
    values (v_charge, c.tenant_id, c.landlord_id, v_take, v_label, c.txn_ref, c.note, v_paid_at, me);

    if v_take >= v_rent then
      v_completed := v_completed || to_char(to_date(v_period || '-01', 'YYYY-MM-DD'), 'FMMonth YYYY');
    end if;
    v_left := v_left - v_take;
  end loop;

  v_balance_after := public.tenant_outstanding(c.tenant_id);
  select lease_end into v_new_end from public.tenants where id = c.tenant_id;
  -- Debt days: whole 24 hours since the exact end
  if v_ends is not null then
    v_debt := greatest(0, floor(extract(epoch from (
      case when c.paid_on >= public.kampala_today() then now()
           else (c.paid_on + coalesce(v_tenant.rent_clock, time '24:00')) at time zone 'Africa/Kampala' end - v_ends)) / 86400)::int);
  end if;
  -- Every day this payment gave runs on from the old end: the debt days first, then what is left is added
  if v_old_end is not null and v_new_end is not null then
    v_given := v_new_end - v_old_end;
    v_added := greatest(0, v_given - v_debt);
  elsif v_new_end is not null then
    v_given := v_new_end - v_day;
    v_added := v_given;
  end if;
  if v_new_end is not null then
    v_days := v_new_end - greatest(v_day, coalesce(v_old_end, v_day));
    -- Whole calendar months paid beyond today
    if v_new_end is distinct from v_old_end then
      v_ahead := public.rent_months_between(public.kampala_today(), v_new_end);
    end if;
  end if;
  -- Paid while days were still left (on or before the day the current one ends): it starts the day after that one ends
  v_later := v_old_end is not null and v_new_end > v_old_end and v_debt = 0 and c.paid_on <= v_old_end;

  update public.cash_payments
  set status = 'confirmed', confirmed_amount = v_amount, reviewed_by = me, reviewed_role = v_reviewer, reviewed_at = now(),
      debt_days = case when v_new_end is distinct from v_old_end then least(v_debt, v_given) else 0 end,
      days_added = v_added
  where id = c.id;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (c.landlord_id, c.tenant_id, 'payment', 'Payment confirmation',
    format('Your %s payment of %s made on %s has been successfully received and confirmed by %s%s.%s%s%s %s',
      public.method_word(c.method),
      public.ugx(v_amount),
      to_char(c.paid_on, 'FMDD Mon YYYY'),
      case when v_reviewer = 'superadmin' then 'Renta UG' else 'your landlord' end,
      case when v_amount <> c.amount then format(' (you reported %s)', public.ugx(c.amount)) else '' end,
      case when v_debt > 0 and v_new_end is distinct from v_old_end then
        case when v_given >= v_debt then
          format(' Your %s debt day%s %s been paid for first, so %s.',
            v_debt, case when v_debt = 1 then '' else 's' end, case when v_debt = 1 then 'has' else 'have' end,
            case when v_added = 0 then 'no more days were added to your rental time'
                 else format('the remaining %s day%s %s added to your rental time',
                   v_added, case when v_added = 1 then '' else 's' end, case when v_added = 1 then 'was' else 'were' end) end)
        else format(' It paid %s of your %s debt days, so you are still %s day%s behind.',
          v_given, v_debt, v_debt - v_given, case when v_debt - v_given = 1 then '' else 's' end)
        end
      else '' end,
      case when v_new_end is null or v_new_end is not distinct from v_old_end then ''
        -- Paid ahead: when it starts (the day after the current one ends) and ends
        when v_later and v_old_end + 1 > public.kampala_today() then
          format(' This payment starts on %s, when your current one ends, and runs to %s.%s',
            to_char(v_old_end + 1, 'FMDD Mon YYYY'), to_char(v_new_end, 'FMDD Mon YYYY'),
            case when v_tenant.user_id is not null then ' You will get a notification when it starts.' else '' end)
        when v_later then
          format(' This payment started on %s and runs to %s.', to_char(v_old_end + 1, 'FMDD Mon YYYY'), to_char(v_new_end, 'FMDD Mon YYYY'))
        else format(' Your rent now runs to %s.', to_char(v_new_end, 'FMDD Mon YYYY')) end,
      case when v_ahead > 0 then format(' That includes %s month%s paid ahead.', v_ahead, case when v_ahead = 1 then '' else 's' end) else '' end,
      case when v_balance_after = 0 then 'You have no outstanding balance. Thank you.'
           else format('Outstanding balance: %s.', public.ugx(v_balance_after)) end));

  return json_build_object(
    'applied', v_amount, 'balance_after', v_balance_after, 'completed', array_to_json(v_completed),
    'months_ahead', v_ahead, 'debt_days', v_debt, 'days_given', v_given, 'days_added', v_added,
    'paid_to', v_new_end, 'days', v_days);
end $$;
revoke execute on function public.confirm_cash_payment(uuid, bigint) from public, anon;
grant execute on function public.confirm_cash_payment(uuid, bigint) to authenticated;
