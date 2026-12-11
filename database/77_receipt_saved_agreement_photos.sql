-- 77 · "Download receipt" once per new payment + tenancy agreements as photos, for the whole stay
--      (safe to run again; no payment, receipt, tenant or agreement is deleted or changed)
--
--  1. Receipts: when the landlord or the tenant downloads the receipt of a payment, the database remembers it
--     (landlord_saved_at / tenant_saved_at on every receipt of that payment).
--       • Landlord, Payments list: a new confirmed payment shows a one-time "download receipt" button. It goes away
--         once the receipt is downloaded (the payment's own page always keeps its "Download receipt" button).
--       • Tenant, dashboard: a card asks them to download the receipt of their latest confirmed payment, until they do.
--     Payments made BEFORE this update count as downloaded already, so old payments show no button or card.
--     The browser still cannot write receipts (database/54): mark_receipt_saved() does it, for the caller's own side
--     only (landlord → landlord_saved_at, tenant → tenant_saved_at).
--  2. Tenancy agreements: a photo (from the phone or taken with the camera), no start / end dates typed. The
--     agreement runs for the tenant's stay: from moving into the room until they are removed. So:
--       • new uploads: photos only (JPG, PNG, WebP). Agreements already uploaded (PDFs too) still open.
--       • no more reminders from typed end dates (agreement_reminders() now sends nothing). Dates already saved are
--         kept in the table but are no longer used or shown.
--     Who can open an agreement is unchanged (database/65): the landlord who uploaded it and the tenant it is for.

-- ── 1. Receipts downloaded ──
-- Added with "now" so every receipt that exists today counts as downloaded; new receipts start empty (null).
-- (When the column already exists, nothing here runs again: receipts are never re-marked.)
alter table public.payment_receipts add column if not exists landlord_saved_at timestamptz default now();
alter table public.payment_receipts alter column landlord_saved_at drop default;
alter table public.payment_receipts add column if not exists tenant_saved_at timestamptz default now();
alter table public.payment_receipts alter column tenant_saved_at drop default;

-- Mark one payment's receipt as downloaded. p_receipt_id: any one of its receipts. The whole payment is marked:
-- every receipt saved in the same moment for the same tenant (the same rule as reverse_payment, database/63).
-- Returns how many receipts were marked (0 when it was already marked, or for the main admin).
create or replace function public.mark_receipt_saved(p_receipt_id uuid) returns int
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  r0 public.payment_receipts%rowtype;
  v_n int := 0;
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = '42501';
  end if;
  select * into r0 from public.payment_receipts where id = p_receipt_id;
  if not found then
    return 0;
  end if;

  if public.is_landlord() and r0.landlord_id = me then
    update public.payment_receipts set landlord_saved_at = now()
    where tenant_id = r0.tenant_id and created_at = r0.created_at and received_at = r0.received_at
      and landlord_saved_at is null;
    get diagnostics v_n = row_count;
  elsif r0.tenant_id = public.my_tenant_id() then
    update public.payment_receipts set tenant_saved_at = now()
    where tenant_id = r0.tenant_id and created_at = r0.created_at and received_at = r0.received_at
      and tenant_saved_at is null;
    get diagnostics v_n = row_count;
  elsif public.is_superadmin() then
    return 0; -- the main admin's downloads mark nothing
  else
    raise exception 'This receipt is not yours.' using errcode = '42501';
  end if;
  return v_n;
end $$;
revoke execute on function public.mark_receipt_saved(uuid) from public, anon;
grant execute on function public.mark_receipt_saved(uuid) to authenticated;

-- ── 2. Tenancy agreements: photos, for the whole stay ──
update storage.buckets
set allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp']
where id = 'agreements';

-- No reminders from typed end dates any more (the server still calls this every minute: it now sends nothing)
create or replace function public.agreement_reminders() returns int
language sql volatile security definer set search_path = '' as $$
  select 0;
$$;
revoke execute on function public.agreement_reminders() from public, anon, authenticated;
grant execute on function public.agreement_reminders() to service_role;
