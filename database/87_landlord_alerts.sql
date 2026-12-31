-- 87 · Landlord alerts: important things reach the landlord's inbox and their phone (safe to run again)
--
-- Each one is a row in the landlord's inbox (staff_notifications). Every inbox row is also sent to the notification
-- bar of their phones (server/push.js) and drops down in the app while it is open (NotificationToast).
--   • a rent payment confirmed or recorded, by the landlord or by Renta UG ("Payment confirmed", "Payment recorded"),
--     with the day the tenant's rent now ends; and one the landlord reversed
--   • a utility payment confirmed or recorded
--   • a new tenant added by the landlord (or by Renta UG). A tenant who joins with a room code already sends
--     "Tenant connected" (database/31).
--   • a tenancy the landlord ended (or a request to leave they approved). Renta UG tells them itself when it ends one.
--   • a tenant moved to another room: database/86 move_tenant
-- Only what a signed-in person does is told: changes made in the SQL editor (like this update) send nothing.

-- "Room 3 · Kira Rentals", or the house's name
create or replace function public.landlord_alert_place(p_property uuid) returns text
language sql stable security definer set search_path = '' as $$
  select p.name || coalesce(' · ' || r.name, '')
  from public.properties p
  left join public.rentals r on r.id = p.rental_id
  where p.id = p_property;
$$;
revoke execute on function public.landlord_alert_place(uuid) from public, anon, authenticated;

-- The tenant's page (every tenant, with a smartphone or without, has the same page)
create or replace function public.landlord_alert_url(p_tenant uuid) returns text
language sql immutable set search_path = '' as $$
  select '/landlord/tenants/' || p_tenant::text;
$$;
revoke execute on function public.landlord_alert_url(uuid) from public, anon, authenticated;

-- ── Rent: a payment confirmed or recorded, or reversed by the landlord ──
-- (confirm_cash_payment and reverse_payment change the tenant's paid time first, so lease_end is the new end here)
create or replace function public.landlord_alert_cash() returns trigger
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_was text;
  t public.tenants%rowtype;
  v_place text;
  v_charge uuid;
  v_receipt uuid;
  v_by text;
begin
  if auth.uid() is null then return null; end if;
  if tg_op = 'UPDATE' then v_was := old.status; end if;
  if v_was is not distinct from new.status then return null; end if;
  select * into t from public.tenants where id = new.tenant_id;
  if not found then return null; end if;
  v_place := coalesce(public.landlord_alert_place(coalesce(t.property_id, t.last_property_id)), 'their room');

  if new.status = 'confirmed' then
    -- The rent month it paid: its receipts are saved in the moment it is confirmed
    select r.id, r.payment_id into v_receipt, v_charge
    from public.payment_receipts r
    where r.tenant_id = new.tenant_id and r.created_at = new.reviewed_at
    order by r.received_at, r.id
    limit 1;
    v_by := case when new.reviewed_role = 'superadmin' then 'superadmin' when new.submitted_role = 'landlord' then 'recorded' else 'confirmed' end;
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (new.landlord_id, 'payment',
      case v_by when 'superadmin' then 'Payment confirmed by Renta UG' when 'recorded' then 'Payment recorded' else 'Payment confirmed' end,
      format('%s %s from %s (%s), paid by %s on %s.%s',
        case v_by when 'superadmin' then 'Renta UG confirmed' when 'recorded' then 'You recorded' else 'You confirmed' end,
        public.ugx(coalesce(new.confirmed_amount, new.amount)), t.full_name, v_place,
        public.method_word(new.method), to_char(new.paid_on, 'FMDD Mon YYYY'),
        case when t.property_id is not null and t.lease_end is not null
          then format(' Their rent now ends on %s.', to_char(t.lease_end, 'FMDD Mon YYYY')) else '' end),
      case when v_charge is not null then '/landlord/payments/' || v_charge::text || '?receipt=' || v_receipt::text
           else public.landlord_alert_url(t.id) end);
  elsif new.status = 'reversed' and v_was = 'confirmed' and new.reversed_role = 'landlord' then
    -- (Renta UG's reversals are told by reverse_payment itself)
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (new.landlord_id, 'payment', 'Payment reversed',
      format('You reversed %s from %s (%s), paid on %s. It no longer counts towards their rent.%s',
        public.ugx(coalesce(new.confirmed_amount, new.amount)), t.full_name, v_place, to_char(new.paid_on, 'FMDD Mon YYYY'),
        case when t.property_id is null then ''
             when t.lease_end is null then ' They have no paid rental time now.'
             else format(' Their rent now ends on %s.', to_char(t.lease_end, 'FMDD Mon YYYY')) end),
      public.landlord_alert_url(t.id));
  end if;
  return null;
exception when others then
  -- An alert never stops the payment itself
  raise warning 'landlord alert (rent): %', sqlerrm;
  return null;
end $$;
revoke execute on function public.landlord_alert_cash() from public, anon, authenticated;

drop trigger if exists landlord_alert_cash on public.cash_payments;
create trigger landlord_alert_cash
  after insert or update of status on public.cash_payments
  for each row execute function public.landlord_alert_cash();

-- ── Utilities: a payment confirmed or recorded ──
create or replace function public.landlord_alert_utility() returns trigger
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_was text;
  t public.tenants%rowtype;
  v_covers text;
  v_mine boolean := coalesce(new.submitted_role = 'landlord', false);
begin
  if auth.uid() is null then return null; end if;
  if tg_op = 'UPDATE' then v_was := old.status; end if;
  if new.status <> 'confirmed' or v_was is not distinct from new.status then return null; end if;
  select * into t from public.tenants where id = new.tenant_id;
  v_covers := coalesce(public.utility_covers_text(new.covers), '');
  insert into public.staff_notifications (user_id, type, title, body, url)
  values (new.landlord_id, 'utility',
    case when v_mine then 'Utility payment recorded' else 'Utility payment confirmed' end,
    format('%s %s for %s from %s (%s)%s.',
      case when v_mine then 'You recorded' else 'You confirmed' end,
      public.ugx(new.amount), new.utility_name, coalesce(t.full_name, 'a tenant'),
      coalesce(public.landlord_alert_place(coalesce(t.property_id, t.last_property_id)), 'their room'),
      case when v_covers <> '' then ': ' || v_covers else '' end),
    '/landlord/utilities/payment/' || new.id::text);
  return null;
exception when others then
  raise warning 'landlord alert (utility): %', sqlerrm;
  return null;
end $$;
revoke execute on function public.landlord_alert_utility() from public, anon, authenticated;

drop trigger if exists landlord_alert_utility on public.utility_payments;
create trigger landlord_alert_utility
  after insert or update of status on public.utility_payments
  for each row execute function public.landlord_alert_utility();

-- ── Tenants: a new tenant added, a tenancy ended ──
create or replace function public.landlord_alert_tenant() returns trigger
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_mine boolean;
  v_place text;
begin
  if me is null then return null; end if;
  v_mine := coalesce(me = new.landlord_id, false);
  if tg_op = 'INSERT' then
    -- A tenant who joined with a room code sends "Tenant connected" instead
    if new.property_id is null or not (v_mine or public.is_superadmin()) then return null; end if;
    v_place := coalesce(public.landlord_alert_place(new.property_id), 'a room');
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (new.landlord_id, 'tenant',
      case when v_mine then 'New tenant added' else 'Tenant added by Renta UG' end,
      format('%s %s to %s.%s',
        case when v_mine then 'You added' else 'Renta UG added' end, new.full_name, v_place,
        case when new.lease_end is not null then format(' Their rent ends on %s.', to_char(new.lease_end, 'FMDD Mon YYYY'))
             else ' Their rental time starts on the day they pay their first rent.' end),
      public.landlord_alert_url(new.id));
  elsif old.property_id is not null and new.property_id is null and v_mine then
    v_place := coalesce(public.landlord_alert_place(old.property_id), 'their room');
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (new.landlord_id, 'move_out', 'Tenancy ended',
      format('The tenancy of %s in %s has ended. %s is now empty. Their payments stay in Records.', new.full_name, v_place, v_place),
      '/landlord/records');
  end if;
  return null;
exception when others then
  raise warning 'landlord alert (tenant): %', sqlerrm;
  return null;
end $$;
revoke execute on function public.landlord_alert_tenant() from public, anon, authenticated;

drop trigger if exists landlord_alert_tenant on public.tenants;
create trigger landlord_alert_tenant
  after insert or update of property_id on public.tenants
  for each row execute function public.landlord_alert_tenant();
