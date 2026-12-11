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
