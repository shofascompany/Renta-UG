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
