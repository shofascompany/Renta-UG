-- 81 · One tenancy agreement for a whole property (safe to run again; no agreement, tenant or file is deleted or changed)
--
--  Besides each tenant's own agreement (database/65, 77, 80), a landlord can upload ONE agreement for a property: a
--  house, or a rental business (every room in it). Every tenant who lives there sees it as their tenancy agreement,
--  tenants added later too. When the landlord uploads an agreement for one tenant, that one takes its place for that
--  tenant only (the app shows a tenant's own agreement first). Deleting the tenant's own brings the property's back.
--  The files are kept like a tenant's agreement: one PDF in the private "agreements" bucket, in the landlord's folder:
--    <landlord id>/property-<property id>/<batch>-p01-<name>.pdf    a house
--    <landlord id>/rental-<rental id>/<batch>-p01-<name>.pdf        a rental business (all its rooms)
--  Who can open it: the landlord, and the tenants who live in that house, or in a room of that rental, now.

create table if not exists public.property_agreements (
  id uuid primary key default gen_random_uuid(),
  landlord_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  property_id uuid references public.properties (id) on delete cascade, -- a house
  rental_id uuid references public.rentals (id) on delete cascade,       -- or a rental business: every room in it
  file_path text not null unique,
  file_name text not null,
  created_at timestamptz not null default now(),
  constraint property_agreements_one_place check ((property_id is null) <> (rental_id is null))
);
create index if not exists property_agreements_property_idx on public.property_agreements (property_id) where property_id is not null;
create index if not exists property_agreements_rental_idx on public.property_agreements (rental_id) where rental_id is not null;
alter table public.property_agreements enable row level security;

-- The person signed in lives now in this house, or in a room of this rental
create or replace function public.lives_in_place(p_property uuid, p_rental uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1
    from public.tenants t
    join public.properties p on p.id = t.property_id
    where t.user_id = auth.uid()
      and ((p_property is not null and p.id = p_property) or (p_rental is not null and p.rental_id = p_rental))
  );
$$;
revoke execute on function public.lives_in_place(uuid, uuid) from public, anon;
grant execute on function public.lives_in_place(uuid, uuid) to authenticated;

drop policy if exists "property agreements landlord" on public.property_agreements;
drop policy if exists "property agreements tenant read" on public.property_agreements;
create policy "property agreements landlord" on public.property_agreements for all to authenticated
  using (public.is_landlord() and landlord_id = auth.uid())
  with check (public.is_landlord() and landlord_id = auth.uid()
              and file_path like auth.uid()::text || '/%'
              and (property_id is null or exists (select 1 from public.properties p where p.id = property_id and p.landlord_id = auth.uid()))
              and (rental_id is null or exists (select 1 from public.rentals r where r.id = rental_id and r.landlord_id = auth.uid())));
create policy "property agreements tenant read" on public.property_agreements for select to authenticated
  using (public.lives_in_place(property_id, rental_id));
revoke all on public.property_agreements from anon;
grant select, insert, update, delete on public.property_agreements to authenticated;
grant all on public.property_agreements to service_role;

do $$ begin
  alter publication supabase_realtime add table public.property_agreements;
exception when duplicate_object then null; end $$;

-- Its file: the tenants who live there can open it too (the landlord already can: everything in their own folder,
-- database/65)
drop policy if exists "agreements files place tenant read" on storage.objects;
create policy "agreements files place tenant read" on storage.objects for select to authenticated
  using (bucket_id = 'agreements' and name in (
    select a.file_path from public.property_agreements a where public.lives_in_place(a.property_id, a.rental_id)));
