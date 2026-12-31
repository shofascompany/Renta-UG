-- 88 · A tenant added with their email signs in the first time with it (safe to run again)
--
-- A landlord adds a tenant with a smartphone by their email or phone number and connects them at once ("Connect them to
-- the app? Now"): their login is made for them (server/admin.js giveTenantAppAccess). Their first sign-in with that
-- email needs no password and no code: they go straight to adding their details and choosing a password, then their
-- dashboard, the same as a tenant who signs in the first time with their phone number (database/25).
--
-- login_email_status (database/19) now also answers:
--   'tenant_first_login' → a tenant whose login was made by their landlord and who has not chosen a password yet

create or replace function public.login_email_status(p_email text) returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select case
       when p.role = 'landlord' and not p.active then 'suspended'
       when p.role = 'landlord' and p.must_change_password then 'first_login'
       when p.role = 'landlord' then 'landlord'
       when p.role = 'tenant' and p.must_change_password then 'tenant_first_login'
       when p.role = 'tenant' then 'tenant'
       else 'not_found'
     end
     from public.profiles p
     where lower(p.email) = lower(trim(p_email))
     limit 1),
    'not_found');
$$;

revoke execute on function public.login_email_status(text) from public;
grant execute on function public.login_email_status(text) to anon, authenticated;
