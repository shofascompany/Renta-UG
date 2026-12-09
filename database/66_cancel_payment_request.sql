-- 66 · a tenant cancels a payment request they submitted (safe to run again; no data is deleted)
--
--  While the landlord has not confirmed or rejected it yet, the tenant can cancel their own request. It stays in the
--  records as 'cancelled' (nothing was credited, so nothing is undone), the landlord is told, and their "to confirm"
--  list no longer shows it. Once confirmed or rejected it can no longer be cancelled.

alter table public.cash_payments drop constraint if exists cash_payments_status_check;
alter table public.cash_payments add constraint cash_payments_status_check
  check (status in ('pending', 'confirmed', 'rejected', 'reversed', 'cancelled'));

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
      coalesce(v_name, 'A tenant'), case when c.method = 'mobile_money' then 'mobile money' else 'cash' end, public.ugx(c.amount)),
    '/landlord/payments');
end $$;

revoke execute on function public.cancel_payment_request(uuid) from public, anon;
grant execute on function public.cancel_payment_request(uuid) to authenticated;
