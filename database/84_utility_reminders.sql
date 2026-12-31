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
