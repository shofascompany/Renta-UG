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
