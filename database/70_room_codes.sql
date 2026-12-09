-- 70 · room codes: each house and room can have its own 8-digit code and QR code (a sticker), given by the main admin
--      (safe to run again; no data is deleted)
--
--  • properties.room_code   8 digits, never starting with 0. The QR sticker on the wall opens https://<site>/r/<room_code>.
--  • Only the MAIN ADMIN gives them: blank QR stickers are printed in batches, then each one is scanned and given a room
--    (database/71). After that nobody can change it from the app, not a landlord and not the main admin directly.
--  • Replacing a sticker needs a 20-digit code that the server emails to the owner (server/roomCodes.js). Only with it
--    does the server call admin_release_room_code (database/71); the old sticker then stops working.
--  • Someone moving in scans it (or types the code): a welcome page for that room, then sign up, and the new account
--    is put in the room straight away (claim_room). No connection code from the landlord is needed.
--  • It works only while the room has no registered tenant. Once a tenant has an account there, nobody else can use it
--    until that tenancy ends (the room is free again).
--  • A room the landlord already gave a tenant (added without an account yet): only an account with the SAME email the
--    landlord saved can take it.
--  • Wrong codes are counted (login_failures, database/44): 8 wrong ones in a row lock that account out for 15 minutes.
--    Opening the welcome page without an account goes through the server, which limits wrong codes per connection.
--  • A website visit that came from a room's QR code is marked (site_visits.via = 'qr') on Downloads & visits.

alter table public.properties add column if not exists room_code text;
alter table public.properties add column if not exists room_code_at timestamptz; -- when its current code was made
create unique index if not exists properties_room_code_key on public.properties (room_code) where room_code is not null;
do $$ begin
  alter table public.properties add constraint properties_room_code_check check (room_code is null or room_code ~ '^[1-9][0-9]{7}$');
exception when duplicate_object then null; end $$;

-- A code can only be written by admin_set_sticker / admin_change_room_code (database/71: they switch renta.room_code on
-- for their own update). Anything else (a browser, a landlord, the server writing the table) keeps the code as it was.
create or replace function public.keep_room_code() returns trigger
language plpgsql set search_path = '' as $$
declare
  v_allowed boolean := coalesce(current_setting('renta.room_code', true), '') = 'on';
begin
  if tg_op = 'INSERT' then
    if v_allowed and new.room_code is not null then
      new.room_code_at := now();
    else
      new.room_code := null;
      new.room_code_at := null;
    end if;
  elsif new.room_code is distinct from old.room_code or new.room_code_at is distinct from old.room_code_at then
    if v_allowed then
      new.room_code_at := case when new.room_code is null then null when new.room_code is distinct from old.room_code then now() else new.room_code_at end;
    else
      new.room_code := old.room_code;
      new.room_code_at := old.room_code_at;
    end if;
  end if;
  return new;
end $$;

drop trigger if exists properties_room_code on public.properties;
create trigger properties_room_code before insert or update on public.properties
  for each row execute function public.keep_room_code();

-- An earlier draft gave codes to landlords: they can no longer make them
drop function if exists public.new_room_code_for(uuid);

-- Codes made by that draft: note when (today)
do $$
begin
  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code_at = now() where room_code is not null and room_code_at is null;
  perform set_config('renta.room_code', 'off', true);
end $$;

-- ── Changing a code: 20-digit codes emailed to the owner, kept here (server only; only a hash of each) ──
create table if not exists public.room_code_changes (
  property_id uuid primary key references public.properties (id) on delete cascade,
  code_hash text not null,
  expires_at timestamptz not null,
  attempts int not null default 0,
  requested_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.room_code_changes enable row level security; -- no policies: closed to the app
revoke all on public.room_code_changes from public, anon, authenticated;
grant all on public.room_code_changes to service_role;

-- ── Tenant (signed in, not renting anywhere): move into the room with this code ──
-- Answers { status } and never raises for a wrong code, so the wrong-code count is kept:
--   ok (+ tenant_id, room) | invalid | taken | reserved | already_renting | other_house | locked (+ minutes) | not_tenant
create or replace function public.claim_room(p_code text) returns json
language plpgsql volatile security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  v_key text := 'room-user:' || coalesce(auth.uid()::text, '');
  v_code text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
  v_email text;
  v_lock timestamptz;
  v_fails int;
  v_person uuid;
  v_id uuid;
  prof record;
  p record;
  t record;
begin
  if me is null then
    raise exception 'Please sign in first.';
  end if;
  select id, role, email, phone, full_name, active into prof from public.profiles where id = me;
  if not found or prof.role <> 'tenant' then
    return json_build_object('status', 'not_tenant');
  end if;
  if exists (select 1 from public.tenants where user_id = me and property_id is not null) then
    return json_build_object('status', 'already_renting');
  end if;

  select fails, locked_until into v_fails, v_lock from public.login_failures where key = v_key;
  if v_lock > now() then
    return json_build_object('status', 'locked', 'minutes', ceil(extract(epoch from v_lock - now()) / 60)::int);
  end if;

  select pr.id, pr.landlord_id, pr.name, pr.rental_id into p
  from public.properties pr
  join public.profiles l on l.id = pr.landlord_id and l.role = 'landlord' and l.active
  where length(v_code) = 8 and pr.room_code = v_code
  for update of pr;

  if not found then
    v_fails := case when v_lock is not null then 0 else coalesce(v_fails, 0) end + 1;
    insert into public.login_failures (key, fails, locked_until, updated_at)
    values (v_key, case when v_fails >= 8 then 0 else v_fails end, case when v_fails >= 8 then now() + interval '15 minutes' end, now())
    on conflict (key) do update set fails = excluded.fails, locked_until = excluded.locked_until, updated_at = now();
    return json_build_object('status', case when v_fails >= 8 then 'locked' else 'invalid' end, 'minutes', 15);
  end if;

  v_email := case when prof.email like '%@phone-signin.example.com' then null else lower(btrim(prof.email)) end;

  -- Someone is already in this room
  select id, user_id, email into t from public.tenants where property_id = p.id order by created_at limit 1 for update;
  if t.id is not null and t.user_id is not null then
    return json_build_object('status', 'taken');
  end if;
  -- Added by the landlord without an account: only the person the landlord saved (same, verified email)
  if t.id is not null and (v_email is null or t.email is null or lower(t.email) <> v_email) then
    return json_build_object('status', 'reserved');
  end if;

  -- One house or room per person (database/27): checked here without naming anyone
  if exists (
    select 1 from public.tenants x
    where x.property_id is not null
      and x.id is distinct from t.id
      and ((v_email is not null and lower(x.email) = v_email)
        or (public.phone_key(prof.phone) <> '' and public.phone_key(x.phone) = public.phone_key(prof.phone)))
  ) then
    return json_build_object('status', 'other_house');
  end if;

  if t.id is not null then
    update public.tenants set user_id = null where user_id = me; -- an older stay keeps its history
    update public.tenants set user_id = me, phone = coalesce(phone, nullif(btrim(prof.phone), '')) where id = t.id;
    delete from public.login_failures where key = v_key;
    return json_build_object('status', 'ok', 'tenant_id', t.id, 'room', p.name);
  end if;

  -- Their earlier stay with the same landlord, if any, so it is the same person in Records
  select person_id into v_person from public.tenants where user_id = me and landlord_id = p.landlord_id limit 1;
  update public.tenants set user_id = null where user_id = me;

  insert into public.tenants (landlord_id, person_id, property_id, full_name, email, phone)
  values (p.landlord_id, v_person, p.id, coalesce(nullif(btrim(prof.full_name), ''), 'Tenant'), v_email, nullif(btrim(prof.phone), ''))
  returning id into v_id;
  -- Linking the account here sends the welcome to the tenant and "Tenant connected" to the landlord (database/31)
  update public.tenants set user_id = me where id = v_id;

  delete from public.login_failures where key = v_key;
  return json_build_object('status', 'ok', 'tenant_id', v_id, 'room', p.name);
end $$;
revoke execute on function public.claim_room(text) from public, anon;
grant execute on function public.claim_room(text) to authenticated;

-- ── Visits from a room's QR code (builds on 59) ──
alter table public.site_visits add column if not exists via text;
do $$ begin
  alter table public.site_visits add constraint site_visits_via_check check (via is null or via in ('qr'));
exception when duplicate_object then null; end $$;

-- p_via = 'qr': this visit came from a room's QR code (the welcome page). Already in a visit: that visit is marked.
drop function if exists public.record_visit(text, text, text, boolean);
create or replace function public.record_visit(p_visitor text, p_system text, p_device text, p_new boolean, p_via text default null)
returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_today date := public.kampala_today();
  v_device text := left(coalesce(p_device, ''), 80);
  v_via text := case when p_via = 'qr' then 'qr' end;
  v_user uuid := auth.uid();
  v_role text;
  v_last timestamptz;
  v_new_today boolean;
begin
  if p_visitor is null or p_visitor !~ '^[A-Za-z0-9]{16,64}$'
    or p_system is null or p_system not in ('android', 'ios', 'windows', 'mac', 'other') then
    return;
  end if;
  if v_user is not null then
    select role into v_role from public.profiles where id = v_user;
    if v_role = 'superadmin' then return; end if; -- the main admin's own pages are not visits
  end if;

  select last_visit into v_last from public.site_visitors where visitor = p_visitor for update;
  if found then
    -- Still the same visit: only note who signed in, and that it came through a room's QR code
    if p_new is not true and v_last > now() - interval '12 hours' or v_last > now() - interval '25 minutes' then
      if v_user is not null or v_via is not null then
        update public.site_visits v
        set signed_in_at = case when v_user is not null and v.user_id is distinct from v_user then now() else v.signed_in_at end,
            user_id = coalesce(v_user, v.user_id),
            role = case when v_user is not null then v_role else v.role end,
            via = coalesce(v_via, v.via)
        where v.id = (select id from public.site_visits where visitor = p_visitor order by at desc, id desc limit 1)
          and (v.user_id is distinct from coalesce(v_user, v.user_id) or v.via is distinct from coalesce(v_via, v.via));
      end if;
      return;
    end if;
    update public.site_visitors set last_visit = now(), visits = visits + 1 where visitor = p_visitor;
    v_new_today := (v_last at time zone 'Africa/Kampala')::date < v_today;
  else
    if coalesce((select visitors from public.site_visit_days where day = v_today), 0) >= 50000 then return; end if;
    insert into public.site_visitors (visitor) values (p_visitor) on conflict do nothing;
    if not found then return; end if; -- counted by another tab at the same moment
    v_new_today := true;
  end if;

  insert into public.site_visit_days as d (day, visits, visitors) values (v_today, 1, v_new_today::int)
  on conflict (day) do update set visits = d.visits + 1, visitors = d.visitors + excluded.visitors;
  insert into public.site_visits (visitor, system, device, user_id, role, signed_in_at, via)
  values (p_visitor, p_system, v_device, v_user, v_role, case when v_user is not null then now() end, v_via);
  delete from public.site_visits where at < now() - interval '90 days';
end $$;
revoke execute on function public.record_visit(text, text, text, boolean, text) from public;
grant execute on function public.record_visit(text, text, text, boolean, text) to anon, authenticated;

-- Main admin: the numbers (as in 59, plus visits from room QR codes)
create or replace function public.site_stats() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_today date := public.kampala_today();
  v_start timestamptz := (v_today::timestamp at time zone 'Africa/Kampala');
begin
  if not public.is_superadmin() then raise exception 'Only the main admin can see this.'; end if;
  return jsonb_build_object(
    'visits', (select coalesce(sum(visits), 0) from public.site_visit_days),
    'visitors', (select count(*) from public.site_visitors),
    'today', (select coalesce(sum(visits), 0) from public.site_visit_days where day = v_today),
    'todayVisitors', (select coalesce(sum(visitors), 0) from public.site_visit_days where day = v_today),
    'week', (select coalesce(sum(visits), 0) from public.site_visit_days where day > v_today - 7),
    'weekVisitors', (select count(*) from public.site_visitors where (last_visit at time zone 'Africa/Kampala')::date > v_today - 7),
    'month', (select coalesce(sum(visits), 0) from public.site_visit_days where day > v_today - 30),
    'monthVisitors', (select count(*) from public.site_visitors where (last_visit at time zone 'Africa/Kampala')::date > v_today - 30),
    'now', (select count(distinct visitor) from public.site_visits where greatest(at, signed_in_at) > now() - interval '5 minutes'),
    'day', v_today,
    'days', coalesce((select jsonb_agg(jsonb_build_object('day', day, 'visits', visits, 'visitors', visitors) order by day)
                      from public.site_visit_days where day > v_today - 14), '[]'),
    'systems', coalesce((select jsonb_object_agg(system, n) from (
                  select system, count(*) n from public.site_visits where at > now() - interval '30 days' group by system) x), '{}'),
    'signedIn', (select count(*) from public.site_visits where at > now() - interval '30 days' and signed_in_at is not null),
    'signedInToday', (select count(*) from public.site_visits where signed_in_at >= v_start),
    -- visits that came from a room's QR code (and how many of them signed in), last 30 days and today
    'qrVisits', (select count(*) from public.site_visits where via = 'qr' and at > now() - interval '30 days'),
    'qrSignedIn', (select count(*) from public.site_visits where via = 'qr' and at > now() - interval '30 days' and signed_in_at is not null),
    'qrToday', (select count(*) from public.site_visits where via = 'qr' and at >= v_start),
    'downloads', (select count(distinct device_id) from public.app_devices),
    'downloadsToday', (select count(*) from (select device_id from public.app_devices group by device_id having min(first_at) >= v_start) x),
    'downloadsActive', (select count(distinct device_id) from public.app_devices where last_at > now() - interval '30 days'),
    'downloadsWebsite', (select count(distinct device_id) from public.app_devices where source = 'website'),
    'downloadsPlay', (select count(distinct device_id) from public.app_devices where source = 'play'),
    'downloadsLandlords', (select count(distinct device_id) from public.app_devices where role = 'landlord'),
    'downloadsTenants', (select count(distinct device_id) from public.app_devices where role = 'tenant'),
    'installedOnly', (select count(*) from public.web_installs w where w.platform = 'android'
                      and not exists (select 1 from public.app_devices d where d.device_id = w.device_id)),
    'ratings', (select count(*) from public.app_ratings),
    'average', (select round(avg(stars), 1) from public.app_ratings)
  );
end $$;

-- Main admin: the proof behind the numbers (as in 59, each visit also says if it came from a room's QR code)
create or replace function public.site_details() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_superadmin() then raise exception 'Only the main admin can see this.'; end if;
  return jsonb_build_object(
    'downloads', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', d.id, 'userId', d.user_id, 'role', d.role, 'source', d.source, 'device', d.device, 'phoneCode', left(d.device_id, 8),
        'firstAt', d.first_at, 'lastAt', d.last_at, 'name', p.full_name, 'phone', p.phone,
        'email', case when p.email like '%@phone-signin.example.com' then null else p.email end,
        'tenantId', (select t.id from public.tenants t where t.user_id = d.user_id order by t.property_id is null limit 1)
      ) order by d.first_at desc)
      from (select * from public.app_devices order by first_at desc limit 200) d
      left join public.profiles p on p.id = d.user_id
    ), '[]'),
    'visits', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', v.id, 'at', v.at, 'signedInAt', v.signed_in_at, 'system', v.system, 'device', v.device,
        'userId', v.user_id, 'role', v.role, 'name', p.full_name, 'via', v.via,
        'tenantId', (select t.id from public.tenants t where t.user_id = v.user_id order by t.property_id is null limit 1)
      ) order by v.at desc, v.id desc)
      from (select * from public.site_visits order by at desc, id desc limit 200) v
      left join public.profiles p on p.id = v.user_id
    ), '[]'),
    'installed', coalesce((
      select jsonb_agg(jsonb_build_object('code', left(w.device_id, 8), 'at', w.first_seen, 'lastAt', w.last_seen) order by w.first_seen desc)
      from (select * from public.web_installs w where w.platform = 'android'
            and not exists (select 1 from public.app_devices d where d.device_id = w.device_id)
            order by first_seen desc limit 100) w
    ), '[]')
  );
end $$;

revoke execute on function public.site_stats(), public.site_details() from public, anon;
grant execute on function public.site_stats(), public.site_details() to authenticated;
