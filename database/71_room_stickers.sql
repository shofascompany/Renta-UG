-- 71 · QR stickers: the main admin prints BLANK QR stickers in batches of 200, then gives each one a room by scanning it
--      (safe to run again; no data is deleted)
--
--  • A batch is made only by the server, after the main admin typed the 10-digit code that was emailed to the owner
--    (server/roomStickers.js → admin_make_stickers). Its PDF downloads straight away. Each sticker is the QR code,
--    "Scan to connect to this room" and its own 8-digit code: nothing else is printed on it.
--  • A blank sticker does nothing yet: scanning it says so. The main admin scans it on the QR stickers page and types
--    the room's name to pick the room (admin_set_sticker). The room's code becomes the sticker's code and the sticker is
--    LOCKED to that room: moving it to another room needs the 8-digit code emailed to the owner (database/73). Only a
--    room without a QR code can get one.
--  • The landlord sees the room's details (what a tenant sees after scanning) on the room's page and can change them.
--  • Replacing a room's sticker needs the 20-digit code emailed to the owner (server/roomCodes.js →
--    admin_release_room_code): the old sticker stops working for good and the room can be given a new blank sticker.
--  • A sticker whose room is deleted becomes blank again, so it can be given another room.

create table if not exists public.room_sticker_batches (
  id int generated always as identity primary key,
  size int not null check (size between 1 and 500),
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.room_stickers (
  code text primary key check (code ~ '^[1-9][0-9]{7}$'),
  batch_id int not null references public.room_sticker_batches (id) on delete cascade,
  seq int not null, -- 1 … 200 in its batch
  property_id uuid references public.properties (id) on delete set null, -- set = locked to that room
  assigned_at timestamptz,
  assigned_by uuid references auth.users (id) on delete set null,
  retired_at timestamptz, -- replaced: never works again
  unique (batch_id, seq)
);
create unique index if not exists room_stickers_property_key on public.room_stickers (property_id) where property_id is not null;
create index if not exists room_stickers_batch_idx on public.room_stickers (batch_id, seq);

-- Only the main admin can read them; nobody writes them except the functions below
alter table public.room_sticker_batches enable row level security;
alter table public.room_stickers enable row level security;
drop policy if exists "sticker batches main admin read" on public.room_sticker_batches;
create policy "sticker batches main admin read" on public.room_sticker_batches for select to authenticated using (public.is_superadmin());
drop policy if exists "stickers main admin read" on public.room_stickers;
create policy "stickers main admin read" on public.room_stickers for select to authenticated using (public.is_superadmin());
revoke all on public.room_sticker_batches, public.room_stickers from public, anon, authenticated;
grant select on public.room_sticker_batches, public.room_stickers to authenticated;
grant all on public.room_sticker_batches, public.room_stickers to service_role;

-- Codes of stickers that were deleted (database/72): never given out again, so a deleted sticker that is still
-- printed somewhere can never start working by chance
create table if not exists public.room_codes_retired (
  code text primary key,
  retired_at timestamptz not null default now()
);
alter table public.room_codes_retired enable row level security; -- no policies: closed to the app
revoke all on public.room_codes_retired from public, anon, authenticated;
grant all on public.room_codes_retired to service_role;

-- A free 8-digit code: not used by any house, room or sticker, now or before. Only for the functions below.
create or replace function public.new_room_code() returns text
language plpgsql volatile security definer set search_path = '' as $$
declare
  b bytea;
  c text;
begin
  loop
    b := extensions.gen_random_bytes(4);
    c := (10000000 + ((get_byte(b, 0)::bigint << 24) | (get_byte(b, 1) << 16) | (get_byte(b, 2) << 8) | get_byte(b, 3)) % 90000000)::text;
    exit when not exists (select 1 from public.properties where room_code = c)
          and not exists (select 1 from public.room_stickers where code = c)
          and not exists (select 1 from public.room_codes_retired where code = c);
  end loop;
  return c;
end $$;
revoke execute on function public.new_room_code() from public, anon, authenticated;

-- Earlier ways of making codes: replaced by stickers
drop function if exists public.admin_create_room_codes(uuid);
drop function if exists public.admin_change_room_code(uuid, uuid);

-- ── Server only, after the right 10-digit code: a batch of blank stickers → { batch, createdAt, codes } ──
create or replace function public.admin_make_stickers(p_count int, p_actor uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_batch int;
  v_at timestamptz;
  v_codes text[] := '{}';
  c text;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'superadmin') then
    raise exception 'Only the main admin can do this.';
  end if;
  if p_count is null or p_count < 1 or p_count > 500 then raise exception 'A batch has 1 to 500 stickers.'; end if;
  insert into public.room_sticker_batches (size, created_by) values (p_count, p_actor) returning id, created_at into v_batch, v_at;
  for i in 1 .. p_count loop
    c := public.new_room_code();
    insert into public.room_stickers (code, batch_id, seq) values (c, v_batch, i);
    v_codes := v_codes || c;
  end loop;
  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (p_actor, 'room_stickers.make', 'sticker_batch', null, format('Made batch %s: %s blank QR stickers', v_batch, p_count));
  return jsonb_build_object('batch', v_batch, 'createdAt', v_at, 'codes', to_jsonb(v_codes));
end $$;
revoke execute on function public.admin_make_stickers(int, uuid) from public, anon, authenticated;
grant execute on function public.admin_make_stickers(int, uuid) to service_role;

-- ── Main admin: give a blank sticker its room. After this it is locked to that room. → { roomCode, roomCodeAt } ──
create or replace function public.admin_set_sticker(p_code text, p_property_id uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_code text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
  s record;
  p record;
  v_at timestamptz;
begin
  perform public.admin_require();
  select * into s from public.room_stickers where code = v_code for update;
  if not found then raise exception 'This QR code is not a Renta sticker.'; end if;
  if s.retired_at is not null then raise exception 'This sticker was replaced and no longer works. Use another one.'; end if;
  if s.property_id is not null then raise exception 'This sticker is already locked to a room.'; end if;

  select id, name, room_code into p from public.properties where id = p_property_id for update;
  if not found then raise exception 'House or room not found.'; end if;
  if p.room_code is not null then raise exception '% already has a QR code.', p.name; end if;

  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code = s.code where id = p.id returning room_code_at into v_at;
  perform set_config('renta.room_code', 'off', true);
  update public.room_stickers set property_id = p.id, assigned_at = now(), assigned_by = auth.uid() where code = s.code;
  perform public.admin_log('room_stickers.set', 'property', p.id, format('Put QR sticker %s of batch %s on %s', s.seq, s.batch_id, p.name));
  return jsonb_build_object('roomCode', s.code, 'roomCodeAt', v_at);
end $$;
revoke execute on function public.admin_set_sticker(text, uuid) from public, anon;
grant execute on function public.admin_set_sticker(text, uuid) to authenticated;

-- ── Server only, after the right 20-digit code: the room's sticker stops working; the room can get a new one ──
create or replace function public.admin_release_room_code(p_property_id uuid, p_actor uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  p record;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'superadmin') then
    raise exception 'Only the main admin can do this.';
  end if;
  select id, name, room_code into p from public.properties where id = p_property_id for update;
  if not found then raise exception 'House or room not found.'; end if;
  if p.room_code is null then raise exception 'This place has no QR code yet.'; end if;
  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code = null where id = p.id;
  perform set_config('renta.room_code', 'off', true);
  update public.room_stickers set property_id = null, retired_at = now() where code = p.room_code or property_id = p.id;
  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (p_actor, 'room_stickers.replace', 'property', p.id, format('Took the QR sticker off %s (the old one no longer works)', p.name));
end $$;
revoke execute on function public.admin_release_room_code(uuid, uuid) from public, anon, authenticated;
grant execute on function public.admin_release_room_code(uuid, uuid) to service_role;

-- ── 10-digit codes for making a batch, emailed to the owner (server only; only a hash of each) ──
create table if not exists public.room_sticker_requests (
  requested_by uuid primary key references auth.users (id) on delete cascade,
  code_hash text not null,
  expires_at timestamptz not null,
  attempts int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.room_sticker_requests enable row level security; -- no policies: closed to the app
revoke all on public.room_sticker_requests from public, anon, authenticated;
grant all on public.room_sticker_requests to service_role;
