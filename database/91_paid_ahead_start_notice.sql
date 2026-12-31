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
