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
