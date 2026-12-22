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
