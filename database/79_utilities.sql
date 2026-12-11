-- 79 · utilities: water, electricity, garbage collection… that a landlord charges every month on top of rent
--      (safe to run again; no data is deleted)
--
--  • utilities: what a landlord charges each month (name, amount, the ways tenants may pay: mobile money, bank, cash)
--    and who pays it: every tenant, or only the tenants of some rentals / houses. Paused: nobody is asked to pay it;
--    turned on again, tenants pay from that month (the paused months are not owed).
--  • utility_payments: one payment for one or more whole months of one utility (periods: 'YYYY-MM', the oldest months
--    not paid yet, from the month the utility started or the tenant moved in, whichever is later; up to 12 months
--    ahead). Like rent (database/41, 68): a tenant's payment waits for the landlord to confirm it; a payment the
--    landlord records counts at once.
--  • Notifications (type 'utility'): the tenant when a utility is added, its amount changes or it is turned on again,
--    and when their payment is sent, confirmed, recorded or not confirmed; the landlord's inbox when a tenant sends or
--    cancels one.
--  • Receipts are downloaded like rent receipts: the landlord's Records list and the tenant's Payments list show a
--    one-time button on a new payment (landlord_saved_at / tenant_saved_at, as in database/77).
--  • The browser only reads these tables; every change goes through the functions below. The main admin reads all.

-- ── Tables ──
create table if not exists public.utilities (
  id uuid primary key default gen_random_uuid(),
  landlord_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null,
  amount bigint not null,
  methods text[] not null default array['mobile_money', 'cash'],
  rental_ids uuid[] not null default '{}', -- only these rentals' rooms (with property_ids; both empty = every tenant)
  property_ids uuid[] not null default '{}', -- only these houses / rooms
  note text,
  active boolean not null default true,
  starts_on date not null default public.kampala_today(), -- months are owed from this month
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists utilities_landlord_idx on public.utilities (landlord_id);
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
  periods text[] not null, -- the months it pays for, 'YYYY-MM'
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
create index if not exists utility_payments_utility_idx on public.utility_payments (utility_id, tenant_id);
create index if not exists utility_payments_tenant_idx on public.utility_payments (tenant_id);
create index if not exists utility_payments_landlord_idx on public.utility_payments (landlord_id, created_at desc);
alter table public.utility_payments drop constraint if exists utility_payments_amount_range;
alter table public.utility_payments add constraint utility_payments_amount_range check (amount between 1 and 100000000);
alter table public.utility_payments drop constraint if exists utility_payments_periods_check;
alter table public.utility_payments add constraint utility_payments_periods_check check (cardinality(periods) between 1 and 12);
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

-- The first month a tenant owes a utility: the month it started, or the month they moved in, whichever is later
create or replace function public.utility_first_month(p_utility uuid, p_tenant uuid) returns text
language sql stable security definer set search_path = '' as $$
  select to_char(greatest(u.starts_on, coalesce(t.lease_start, (t.created_at at time zone 'Africa/Kampala')::date)), 'YYYY-MM')
  from public.utilities u, public.tenants t
  where u.id = p_utility and t.id = p_tenant;
$$;
revoke execute on function public.utility_first_month(uuid, uuid) from public, anon, authenticated;

-- The next p_count months a payment pays for: the oldest months not paid (or waiting) yet, at most 12 months ahead
create or replace function public.utility_free_months(p_utility uuid, p_tenant uuid, p_count int) returns text[]
language plpgsql stable security definer set search_path = '' as $$
declare
  v_first text := public.utility_first_month(p_utility, p_tenant);
  v_taken text[];
  v_month date;
  v_last date := (date_trunc('month', public.kampala_today()) + interval '12 months')::date;
  v_out text[] := '{}';
begin
  if v_first is null then raise exception 'That utility was not found.'; end if;
  select coalesce(array_agg(distinct m), '{}') into v_taken
  from public.utility_payments x cross join lateral unnest(x.periods) m
  where x.utility_id = p_utility and x.tenant_id = p_tenant and x.status in ('pending', 'confirmed');
  v_month := to_date(v_first || '-01', 'YYYY-MM-DD');
  while coalesce(cardinality(v_out), 0) < p_count loop
    if v_month > v_last then
      raise exception 'That pays more than 12 months ahead.';
    end if;
    if not (to_char(v_month, 'YYYY-MM') = any (v_taken)) then
      v_out := v_out || to_char(v_month, 'YYYY-MM');
    end if;
    v_month := (v_month + interval '1 month')::date;
  end loop;
  return v_out;
end $$;
revoke execute on function public.utility_free_months(uuid, uuid, int) from public, anon, authenticated;

-- The days paid for, in full: "1 January 2027 – 31 January 2027", "1 December 2026 – 28 February 2027" (months in a
-- row); months apart: "1 October 2026 – 31 October 2026, 1 December 2026 – 31 December 2026"
create or replace function public.utility_months_text(p_periods text[]) returns text
language sql stable set search_path = '' as $$
  with m as (
    select distinct to_date(x || '-01', 'YYYY-MM-DD') as d from unnest(coalesce(p_periods, '{}'::text[])) x
  ), g as (
    select d, d - make_interval(months => (row_number() over (order by d))::int) as grp from m
  ), r as (
    select min(d) as a, (max(d) + interval '1 month')::date - 1 as b from g group by grp
  )
  select coalesce(string_agg(format('%s – %s', to_char(a, 'FMDD FMMonth YYYY'), to_char(b, 'FMDD FMMonth YYYY')), ', ' order by a), '')
  from r;
$$;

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
create or replace function public.save_utility(
  p_id uuid,
  p_name text,
  p_amount bigint,
  p_methods text[],
  p_rental_ids uuid[] default '{}',
  p_property_ids uuid[] default '{}',
  p_note text default null,
  p_active boolean default true
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_name text := regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g');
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
  if p_amount is null or p_amount < 100 then raise exception 'Enter the amount tenants pay each month (at least UGX 100).'; end if;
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
    insert into public.utilities (landlord_id, name, amount, methods, rental_ids, property_ids, note, active)
    values (me, v_name, p_amount, v_methods, v_rentals, v_props, v_note, v_active)
    returning id into v_id;
    if v_active then
      insert into public.notifications (landlord_id, tenant_id, type, title, body)
      select me, t.id, 'utility', 'New utility',
        format('Your landlord added %s: %s a month, from %s. You can pay it on the Utilities page.',
          v_name, public.ugx(p_amount), to_char(date_trunc('month', public.kampala_today()), 'FMDD FMMonth YYYY'))
      from public.tenants t
      where t.landlord_id = me and t.property_id is not null and public.utility_applies(v_rentals, v_props, t.property_id);
    end if;
    return v_id;
  end if;

  select * into v_old from public.utilities where id = p_id and landlord_id = me for update;
  if not found then raise exception 'That utility was not found.'; end if;
  update public.utilities
  set name = v_name, amount = p_amount, methods = v_methods, rental_ids = v_rentals, property_ids = v_props,
      note = v_note, active = v_active, updated_at = now(),
      -- Turned on again: tenants pay from this month (the paused months are not owed)
      starts_on = case when v_active and not v_old.active then greatest(v_old.starts_on, public.kampala_today()) else v_old.starts_on end
  where id = p_id;

  if v_active and (p_amount <> v_old.amount or not v_old.active) then
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    select me, t.id, 'utility',
      case when not v_old.active then 'Utility on again' else 'Utility amount changed' end,
      case when not v_old.active
        then format('%s is on again: %s a month, from %s. You can pay it on the Utilities page.',
          v_name, public.ugx(p_amount), to_char(date_trunc('month', public.kampala_today()), 'FMDD FMMonth YYYY'))
        else format('%s is now %s a month (it was %s). Months you already paid for are not affected.',
          v_name, public.ugx(p_amount), public.ugx(v_old.amount)) end
    from public.tenants t
    where t.landlord_id = me and t.property_id is not null and public.utility_applies(v_rentals, v_props, t.property_id);
  end if;
  return p_id;
end $$;
revoke execute on function public.save_utility(uuid, text, bigint, text[], uuid[], uuid[], text, boolean) from public, anon;
grant execute on function public.save_utility(uuid, text, bigint, text[], uuid[], uuid[], text, boolean) to authenticated;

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
-- Tenant: the whole amount for p_months months, by a way the landlord takes → waits for the landlord.
-- Landlord: records money a tenant paid them (p_tenant_id, p_amount; any way) → counts at once.
-- → { id, periods, amount, status }
create or replace function public.submit_utility_payment(
  p_utility_id uuid,
  p_months int default 1,
  p_method text default 'cash',
  p_network text default null,
  p_payer_phone text default null,
  p_note text default null,
  p_tenant_id uuid default null,
  p_amount bigint default null
) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_role text;
  u public.utilities%rowtype;
  t public.tenants%rowtype;
  v_months int := coalesce(p_months, 1);
  v_method text := coalesce(nullif(trim(p_method), ''), 'cash');
  v_network text := nullif(lower(trim(coalesce(p_network, ''))), '');
  v_phone text := nullif(regexp_replace(coalesce(p_payer_phone, ''), '[^0-9+]', '', 'g'), '');
  v_note text := nullif(left(trim(coalesce(p_note, '')), 300), '');
  v_amount bigint;
  v_status text;
  v_periods text[];
  v_id uuid;
  v_house text;
  v_how text;
begin
  if me is null then raise exception 'Sign in first.'; end if;
  select * into u from public.utilities where id = p_utility_id;
  if not found then raise exception 'That utility was not found.'; end if;
  if v_months < 1 or v_months > 12 then raise exception 'Choose 1 to 12 months.'; end if;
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
    v_amount := u.amount * v_months; -- always the whole amount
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
    v_amount := coalesce(p_amount, u.amount * v_months);
    if v_amount <= 0 then raise exception 'Enter the amount paid.'; end if;
    if v_amount > 100000000 then raise exception 'That amount is too large.'; end if;
    v_role := 'landlord';
    v_status := 'confirmed';
  else
    raise exception 'Only tenants and landlords can pay utilities.';
  end if;

  -- One payment at a time per tenant and utility, so two never take the same months
  perform pg_advisory_xact_lock(hashtext('utility:' || u.id::text || ':' || t.id::text));
  v_periods := public.utility_free_months(u.id, t.id, v_months);

  insert into public.utility_payments (
    utility_id, landlord_id, tenant_id, utility_name, amount, periods, method, network, payer_phone, note,
    paid_on, status, submitted_by, submitted_role, reviewed_by, reviewed_role, reviewed_at
  ) values (
    u.id, u.landlord_id, t.id, u.name, v_amount, v_periods, v_method, v_network, v_phone, v_note,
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
        t.full_name, public.ugx(v_amount), u.name, public.utility_months_text(v_periods), v_how,
        coalesce(' from ' || v_phone, ''), coalesce(' · ' || v_house, '')),
      '/landlord/utilities/payment/' || v_id::text);
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (u.landlord_id, t.id, 'utility', 'Utility payment sent',
      format('Your %s payment of %s for %s (%s) was sent to your landlord. It counts as soon as they confirm it.',
        v_how, public.ugx(v_amount), u.name, public.utility_months_text(v_periods)));
  else
    -- The landlord does not say how it was paid: no way of paying is named
    insert into public.notifications (landlord_id, tenant_id, type, title, body)
    values (u.landlord_id, t.id, 'utility', 'Utility payment recorded',
      format('Your landlord recorded your payment of %s for %s (%s). Your receipt is on the Utilities page, under Payments.',
        public.ugx(v_amount), u.name, public.utility_months_text(v_periods)));
  end if;

  return json_build_object('id', v_id, 'periods', to_json(v_periods), 'amount', v_amount, 'status', v_status);
end $$;
revoke execute on function public.submit_utility_payment(uuid, int, text, text, text, text, uuid, bigint) from public, anon;
grant execute on function public.submit_utility_payment(uuid, int, text, text, text, text, uuid, bigint) to authenticated;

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
      public.utility_months_text(c.periods), to_char(c.paid_on, 'FMDD FMMonth YYYY')));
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
