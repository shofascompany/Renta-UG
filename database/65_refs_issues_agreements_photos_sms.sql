-- 65 · "report a problem" on a payment + tenancy agreements (with expiry reminders) + house photos + SMS delivery
--      marks. Safe to run again; no data is deleted.
--
--  1. Tenants submit mobile money without a transaction ID (the 4-value submit_mobile_payment stays).
--  2. payment_issues: a tenant reports that a payment record is wrong; the landlord answers and closes it.
--  3. tenant_agreements + private storage bucket "agreements": the landlord uploads the signed agreement
--     (PDF or photo). The tenant can open their own. Reminders go out 30, 7 and 1 day(s) before it ends, and on
--     the day (agreement_reminders(), run by the server every minute: each reminder is sent once).
--  4. properties.photo_path + private storage bucket "property-photos" (the landlord's own folder only).
--  5. notifications.sms_sent_at / sms_status: each tenant notice is texted at most once (server/sms.js).

-- ── 1. No transaction ID: the tenant submits without typing one (the landlord checks their own messages) ──
-- (An earlier draft of this file asked for it; anything it made is taken away again.)
drop function if exists public.submit_mobile_payment(bigint, text, text, text, text);
drop function if exists public.txn_ref_taken(text, text);
drop function if exists public.clean_txn_ref(text);
drop index if exists public.cash_payments_txn_ref_key;

-- The registered name is no longer asked: only the number the tenant paid from (the name is kept when given)
create or replace function public.submit_mobile_payment(
  p_amount bigint,
  p_network text,
  p_payer_phone text,
  p_payer_name text
) returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_digits text := regexp_replace(coalesce(p_payer_phone, ''), '\D', '', 'g');
  v_phone text;
  v_name text := nullif(left(upper(regexp_replace(trim(coalesce(p_payer_name, '')), '\s+', ' ', 'g')), 80), '');
  v_id uuid;
begin
  if not exists (select 1 from public.profiles where id = auth.uid() and role = 'tenant') then
    raise exception 'Only tenants can submit a mobile money payment here.';
  end if;
  if v_digits ~ '^0?7\d{8}$' then v_phone := '+256' || right(v_digits, 9);
  elsif v_digits ~ '^2567\d{8}$' then v_phone := '+' || v_digits;
  else raise exception 'Enter the Ugandan mobile money number you paid from, for example 0772 123 456.';
  end if;

  v_id := public.submit_payment(
    null, p_amount, null,
    format('Sent from %s%s (given by the tenant, not checked)', v_phone, coalesce(', registered to ' || v_name, '')),
    'mobile_money', p_network);
  update public.cash_payments set payer_phone = v_phone, payer_name = v_name where id = v_id;
  return v_id;
end $$;
revoke execute on function public.submit_mobile_payment(bigint, text, text, text) from public, anon;
grant execute on function public.submit_mobile_payment(bigint, text, text, text) to authenticated;

-- ── 2. Report a problem with a payment ──
create table if not exists public.payment_issues (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  landlord_id uuid not null references auth.users (id) on delete cascade,
  receipt_id uuid references public.payment_receipts (id) on delete set null,
  cash_payment_id uuid references public.cash_payments (id) on delete set null,
  about text not null,                       -- what the payment was, at the time ("USh 300,000 · 4 Dec 2026 · MTN")
  message text not null check (length(message) between 5 and 1000),
  status text not null default 'open' check (status in ('open', 'resolved')),
  reply text,
  resolved_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists payment_issues_landlord_idx on public.payment_issues (landlord_id, status);
create index if not exists payment_issues_tenant_idx on public.payment_issues (tenant_id);
alter table public.payment_issues enable row level security;

drop policy if exists "issues tenant read" on public.payment_issues;
drop policy if exists "issues landlord read" on public.payment_issues;
drop policy if exists "issues admin read" on public.payment_issues;
create policy "issues tenant read" on public.payment_issues for select to authenticated using (tenant_id = public.my_tenant_id());
create policy "issues landlord read" on public.payment_issues for select to authenticated using (landlord_id = auth.uid());
create policy "issues admin read" on public.payment_issues for select to authenticated using (public.is_superadmin());
revoke all on public.payment_issues from anon;
grant select on public.payment_issues to authenticated; -- changes only through the two functions below
grant all on public.payment_issues to service_role;

do $$ begin
  alter publication supabase_realtime add table public.payment_issues;
exception when duplicate_object then null; end $$;

-- Tenant: report a problem with one of their payments (a receipt, or a submission)
create or replace function public.report_payment_issue(p_receipt_id uuid, p_cash_payment_id uuid, p_message text)
returns uuid
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_tenant public.tenants%rowtype;
  v_about text;
  v_msg text := trim(coalesce(p_message, ''));
  v_id uuid;
begin
  select * into v_tenant from public.tenants where id = public.my_tenant_id();
  if v_tenant.id is null then raise exception 'Only tenants can report a payment problem.'; end if;
  if length(v_msg) < 5 then raise exception 'Say what is wrong (at least a few words).'; end if;
  if length(v_msg) > 1000 then raise exception 'Keep it under 1,000 characters.'; end if;

  if p_receipt_id is not null then
    select format('USh %s · %s · %s', to_char(r.amount, 'FM999,999,999,999'), to_char(r.received_at at time zone 'Africa/Kampala', 'DD Mon YYYY'), r.method)
      into v_about from public.payment_receipts r where r.id = p_receipt_id and r.tenant_id = v_tenant.id;
  elsif p_cash_payment_id is not null then
    select format('USh %s · %s · %s (%s)', to_char(c.amount, 'FM999,999,999,999'), to_char(c.paid_on, 'DD Mon YYYY'),
                  case c.method when 'mobile_money' then upper(coalesce(c.network, 'mobile money')) else 'Cash' end, c.status)
      into v_about from public.cash_payments c where c.id = p_cash_payment_id and c.tenant_id = v_tenant.id;
  end if;
  if v_about is null then raise exception 'That payment was not found on your account.'; end if;

  if exists (select 1 from public.payment_issues where tenant_id = v_tenant.id and status = 'open'
             and (receipt_id = p_receipt_id or cash_payment_id = p_cash_payment_id)) then
    raise exception 'You already reported this payment. Your landlord will answer it.';
  end if;

  insert into public.payment_issues (tenant_id, landlord_id, receipt_id, cash_payment_id, about, message)
  values (v_tenant.id, v_tenant.landlord_id, p_receipt_id, p_cash_payment_id, v_about, v_msg)
  returning id into v_id;

  insert into public.staff_notifications (user_id, type, title, body, url)
  values (v_tenant.landlord_id, 'payment', format('%s reported a payment problem', v_tenant.full_name),
          format('%s: "%s"', v_about, left(v_msg, 160)), '/landlord/payments?issues=1');
  return v_id;
end $$;
revoke execute on function public.report_payment_issue(uuid, uuid, text) from public, anon;
grant execute on function public.report_payment_issue(uuid, uuid, text) to authenticated;

-- Landlord: answer and close a reported problem. The tenant is told.
create or replace function public.resolve_payment_issue(p_id uuid, p_reply text)
returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  i public.payment_issues%rowtype;
  v_reply text := trim(coalesce(p_reply, ''));
begin
  select * into i from public.payment_issues where id = p_id and landlord_id = auth.uid() for update;
  if i.id is null then raise exception 'That report was not found.'; end if;
  if i.status = 'resolved' then raise exception 'This report is already closed.'; end if;
  if length(v_reply) < 2 then raise exception 'Write a short answer for your tenant.'; end if;
  if length(v_reply) > 1000 then raise exception 'Keep the answer under 1,000 characters.'; end if;

  update public.payment_issues set status = 'resolved', reply = v_reply, resolved_at = now() where id = p_id;
  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (i.landlord_id, i.tenant_id, 'payment', 'Payment problem answered',
          format('About %s: %s', i.about, v_reply));
end $$;
revoke execute on function public.resolve_payment_issue(uuid, text) from public, anon;
grant execute on function public.resolve_payment_issue(uuid, text) to authenticated;

-- ── 3. Tenancy agreements ──
create table if not exists public.tenant_agreements (
  id uuid primary key default gen_random_uuid(),
  landlord_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  file_path text not null unique,            -- in the "agreements" bucket: <landlord id>/<tenant id>/<file>
  file_name text not null,
  starts_on date,
  ends_on date,
  reminders_sent text[] not null default '{}', -- '30', '7', '1', '0' once sent
  created_at timestamptz not null default now(),
  check (ends_on is null or starts_on is null or ends_on >= starts_on)
);
create index if not exists tenant_agreements_tenant_idx on public.tenant_agreements (tenant_id);
create index if not exists tenant_agreements_ends_idx on public.tenant_agreements (ends_on) where ends_on is not null;
alter table public.tenant_agreements enable row level security;

drop policy if exists "agreements landlord" on public.tenant_agreements;
drop policy if exists "agreements tenant read" on public.tenant_agreements;
create policy "agreements landlord" on public.tenant_agreements for all to authenticated
  using (public.is_landlord() and landlord_id = auth.uid())
  with check (public.is_landlord() and landlord_id = auth.uid()
              and exists (select 1 from public.tenants t where t.id = tenant_id and t.landlord_id = auth.uid())
              and file_path like auth.uid()::text || '/%');
create policy "agreements tenant read" on public.tenant_agreements for select to authenticated
  using (tenant_id = public.my_tenant_id());
revoke all on public.tenant_agreements from anon;
grant select, insert, update, delete on public.tenant_agreements to authenticated;
grant all on public.tenant_agreements to service_role;

do $$ begin
  alter publication supabase_realtime add table public.tenant_agreements;
exception when duplicate_object then null; end $$;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('agreements', 'agreements', false, 10485760, array['application/pdf', 'image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "agreements files landlord" on storage.objects;
drop policy if exists "agreements files tenant read" on storage.objects;
create policy "agreements files landlord" on storage.objects for all to authenticated
  using (bucket_id = 'agreements' and public.is_landlord() and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'agreements' and public.is_landlord() and (storage.foldername(name))[1] = auth.uid()::text);
create policy "agreements files tenant read" on storage.objects for select to authenticated
  using (bucket_id = 'agreements' and name in (select a.file_path from public.tenant_agreements a where a.tenant_id = public.my_tenant_id()));

-- Expiry reminders: 30, 7 and 1 day(s) before the end, and on the day. Each one once. Run by the server
-- (service role) every minute; returns how many were sent.
create or replace function public.agreement_reminders() returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  a record;
  v_left int;
  v_key text;
  v_n int := 0;
  v_today date := (now() at time zone 'Africa/Kampala')::date;
begin
  for a in
    select g.*, t.full_name as tenant_name
    from public.tenant_agreements g join public.tenants t on t.id = g.tenant_id
    where g.ends_on is not null and g.ends_on between v_today and v_today + 30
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

-- ── 4. House photos ──
alter table public.properties add column if not exists photo_path text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('property-photos', 'property-photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "property photos landlord" on storage.objects;
create policy "property photos landlord" on storage.objects for all to authenticated
  using (bucket_id = 'property-photos' and public.is_landlord() and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'property-photos' and public.is_landlord() and (storage.foldername(name))[1] = auth.uid()::text);
-- A tenant can see the photo of the house they live in
drop policy if exists "property photos tenant read" on storage.objects;
create policy "property photos tenant read" on storage.objects for select to authenticated
  using (bucket_id = 'property-photos' and name in (
    select p.photo_path from public.properties p join public.tenants t on t.property_id = p.id
    where t.id = public.my_tenant_id() and p.photo_path is not null));

-- ── 5. SMS delivery marks ──
alter table public.notifications add column if not exists sms_sent_at timestamptz;
alter table public.notifications add column if not exists sms_status text;
