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
