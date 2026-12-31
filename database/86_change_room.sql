-- 86 · Change a tenant's room (safe to run again; nothing is deleted)
--
--  • move_tenant(tenant, room): the landlord (or the main admin) moves a current tenant to another empty house or room
--    of the same landlord. It is the same tenancy: the tenant keeps their paid time (paid up to), their rent months,
--    receipts and payments, their own agreement and the utility days they paid for. Rent months already made keep
--    their room and their rent; the next ones are the new room's rent. Utilities follow the new room.
--  • The tenant is told. The landlord gets it in their inbox and on their phone ("Tenant moved to another room"; when
--    the main admin does it: "Tenant moved by Renta UG", and it is in the admin's activity).

create or replace function public.move_tenant(p_tenant_id uuid, p_property_id uuid) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_admin boolean := public.is_superadmin();
  t public.tenants%rowtype;
  v_new record;
  v_from text;
  v_to text;
begin
  if not v_admin and not public.is_landlord() then
    raise exception 'Only landlords can change a tenant''s room.';
  end if;
  select * into t from public.tenants where id = p_tenant_id for update;
  if not found or (not v_admin and t.landlord_id <> me) then
    raise exception 'Tenant not found.';
  end if;
  if t.property_id is null then
    raise exception 'This tenancy has ended. Add them back to a house or room instead.';
  end if;
  if not v_admin and not public.landlord_subscribed(me) then
    raise exception 'Your Renta UG subscription has ended. Renew it on the Subscription page to keep managing your properties.';
  end if;
  if p_property_id is null then
    raise exception 'Choose the room to move them to.';
  end if;
  if p_property_id = t.property_id then
    raise exception '% already lives there. Choose another room.', t.full_name;
  end if;

  -- The new room: the same landlord's, and empty. Locked, so two moves never take the same room.
  select p.id, p.landlord_id, p.rent, p.name || coalesce(' · ' || r.name, '') as place
  into v_new
  from public.properties p
  left join public.rentals r on r.id = p.rental_id
  where p.id = p_property_id
  for update of p;
  if not found or v_new.landlord_id <> t.landlord_id then
    raise exception 'That room was not found.';
  end if;
  if exists (select 1 from public.tenants where property_id = p_property_id) then
    raise exception 'Someone already lives in %. Choose an empty room.', v_new.place;
  end if;

  select p.name || coalesce(' · ' || r.name, '') into v_from
  from public.properties p
  left join public.rentals r on r.id = p.rental_id
  where p.id = t.property_id;
  v_from := coalesce(v_from, 'their old room');
  v_to := v_new.place;

  update public.tenants set property_id = p_property_id where id = t.id;

  insert into public.notifications (landlord_id, tenant_id, type, title, body)
  values (t.landlord_id, t.id, 'general', 'Your room has changed',
    format('%s moved you from %s to %s.%s Your paid time and your payments stay as they are.',
      case when v_admin then 'Renta UG' else 'Your landlord' end, v_from, v_to,
      case when coalesce(v_new.rent, 0) > 0 then format(' The rent there is %s a month.', public.ugx(v_new.rent)) else '' end));

  if v_admin then
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (t.landlord_id, 'admin', 'Tenant moved by Renta UG',
      format('Renta UG moved %s from %s to %s. %s is now empty.', t.full_name, v_from, v_to, v_from),
      '/landlord/tenants/' || t.id::text);
    perform public.admin_log('tenant.move', 'tenant', t.id, format('Moved %s from %s to %s', t.full_name, v_from, v_to));
  else
    -- The landlord's own inbox and phone: what they just did
    insert into public.staff_notifications (user_id, type, title, body, url)
    values (t.landlord_id, 'tenant', 'Tenant moved to another room',
      format('You moved %s from %s to %s. %s is now empty. Their paid time stays the same%s.', t.full_name, v_from, v_to, v_from,
        case when t.lease_end is not null then format(': their rent ends on %s', to_char(t.lease_end, 'FMDD Mon YYYY')) else '' end),
      '/landlord/tenants/' || t.id::text);
  end if;

  return json_build_object('tenant_id', t.id, 'property_id', p_property_id, 'from', v_from, 'to', v_to, 'rent', v_new.rent);
end $$;
revoke execute on function public.move_tenant(uuid, uuid) from public, anon;
grant execute on function public.move_tenant(uuid, uuid) to authenticated;
