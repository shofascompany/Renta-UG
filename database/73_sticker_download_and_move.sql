-- 73 · a sticker's download and moving it to another room each need a code emailed to the owner · sticker 1 works again
--      (safe to run again; no data is deleted)
--
--  • Download one registered sticker (its PDF): a 10-digit code is emailed to the owner first (server/roomStickers.js).
--  • Change a sticker's room: an 8-digit code is emailed to the owner first, for that sticker and that new room only.
--    The sticker keeps its code; the new room gets it and the old room no longer has a sticker (admin_move_sticker).
--  • Sticker 1 of batch 1 was switched off with "Replace sticker": it works again, on the room it was on (ONCE, the first
--    time this file runs; if that room has been given another sticker since, it becomes blank and can be registered).

-- ── Codes for a download or a move (server only; only a hash of each) ──
create table if not exists public.room_sticker_checks (
  requested_by uuid not null references auth.users (id) on delete cascade,
  purpose text not null check (purpose in ('download', 'move')),
  target text not null, -- the sticker's code (a move: "<code>><new room id>")
  code_hash text not null,
  expires_at timestamptz not null,
  attempts int not null default 0,
  created_at timestamptz not null default now(),
  primary key (requested_by, purpose)
);
alter table public.room_sticker_checks enable row level security; -- no policies: closed to the app
revoke all on public.room_sticker_checks from public, anon, authenticated;
grant all on public.room_sticker_checks to service_role;

-- ── Server only, after the right 8-digit code: the sticker moves to another room → { roomCode, roomCodeAt, propertyId, fromId } ──
create or replace function public.admin_move_sticker(p_code text, p_property_id uuid, p_actor uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_code text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
  s record;
  a record;
  b record;
  v_at timestamptz;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'superadmin') then
    raise exception 'Only the main admin can do this.';
  end if;
  select * into s from public.room_stickers where code = v_code for update;
  if not found then raise exception 'This QR code is not a Renta sticker.'; end if;
  if s.retired_at is not null then raise exception 'This sticker was replaced and no longer works.'; end if;
  select id, name into a from public.properties where room_code = v_code for update;
  if not found then raise exception 'This sticker has no room yet. Scan it to register it.'; end if;
  select id, name, room_code into b from public.properties where id = p_property_id for update;
  if not found then raise exception 'House or room not found.'; end if;
  if b.id = a.id then raise exception 'The sticker is already on %.', b.name; end if;
  if b.room_code is not null then raise exception '% already has a QR code.', b.name; end if;

  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code = null where id = a.id;
  update public.properties set room_code = v_code where id = b.id returning room_code_at into v_at;
  perform set_config('renta.room_code', 'off', true);
  update public.room_stickers set property_id = b.id, assigned_at = now(), assigned_by = p_actor where code = v_code;
  delete from public.room_code_changes where property_id = a.id; -- a replace that was waiting for the old room

  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (p_actor, 'room_stickers.move', 'property', b.id,
    format('Moved QR sticker %s of batch %s from %s to %s', s.seq, s.batch_id, a.name, b.name));
  return jsonb_build_object('roomCode', v_code, 'roomCodeAt', v_at, 'propertyId', b.id, 'fromId', a.id);
end $$;
revoke execute on function public.admin_move_sticker(text, uuid, uuid) from public, anon, authenticated;
grant execute on function public.admin_move_sticker(text, uuid, uuid) to service_role;

-- ── Sticker 1 of batch 1 works again (once) ──
do $$
declare
  s record;
  v_room uuid;
  v_by uuid;
  v_name text;
begin
  if exists (select 1 from public.renta_once where name = 'sticker_1_back') then
    return;
  end if;
  insert into public.renta_once (name) values ('sticker_1_back');

  select * into s from public.room_stickers where batch_id = 1 and seq = 1 and retired_at is not null for update;
  if not found then return; end if;

  -- The room it was on: the last time it was registered (after its batch was made)
  select x.target_id, x.actor into v_room, v_by
  from public.admin_audit x
  where x.action = 'room_stickers.set'
    and x.summary like format('Put QR sticker %s of batch %s on %%', s.seq, s.batch_id)
    and x.created_at >= (select created_at from public.room_sticker_batches where id = s.batch_id)
  order by x.created_at desc
  limit 1;

  update public.room_stickers set retired_at = null, property_id = null, assigned_at = null, assigned_by = null where code = s.code;
  delete from public.room_codes_retired where code = s.code;

  if v_room is not null and exists (select 1 from public.properties where id = v_room and room_code is null) then
    perform set_config('renta.room_code', 'on', true);
    update public.properties set room_code = s.code where id = v_room returning name into v_name;
    perform set_config('renta.room_code', 'off', true);
    update public.room_stickers set property_id = v_room, assigned_at = now(), assigned_by = v_by where code = s.code;
  end if;

  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (null, 'room_stickers.restore', 'property', v_room,
    case when v_name is not null then format('QR sticker %s of batch %s works again, on %s', s.seq, s.batch_id, v_name)
         else format('QR sticker %s of batch %s works again (blank: register it for a room)', s.seq, s.batch_id) end);
end $$;
