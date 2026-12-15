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
