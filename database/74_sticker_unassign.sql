-- 74 · take the room off a QR sticker (the sticker is blank again) after a 6-digit code emailed to the owner
--      (safe to run again; no room, tenant or payment is deleted)
--
--  • Sticker details → "Remove room": a 6-digit code is emailed to the owner first (server/roomStickers.js).
--  • Once the right code is entered the room no longer has a sticker, and the sticker is blank: scanning it again
--    registers it for any room. The room itself keeps its tenants, payments and everything else.

-- ── Codes can now also be for taking a room off a sticker ──
alter table public.room_sticker_checks drop constraint if exists room_sticker_checks_purpose_check;
alter table public.room_sticker_checks
  add constraint room_sticker_checks_purpose_check check (purpose in ('download', 'move', 'unassign'));

-- ── Server only, after the right 6-digit code: the sticker is blank again → { fromId } ──
create or replace function public.admin_unassign_sticker(p_code text, p_actor uuid) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_code text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
  s record;
  a record;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'superadmin') then
    raise exception 'Only the main admin can do this.';
  end if;
  select * into s from public.room_stickers where code = v_code for update;
  if not found then raise exception 'This QR code is not a Renta sticker.'; end if;
  if s.retired_at is not null then raise exception 'This sticker was replaced and no longer works.'; end if;
  select id, name into a from public.properties where room_code = v_code for update;
  if not found then raise exception 'This sticker has no room. It is already blank.'; end if;

  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code = null where id = a.id;
  perform set_config('renta.room_code', 'off', true);
  update public.room_stickers set property_id = null, assigned_at = null, assigned_by = null where code = v_code;
  delete from public.room_code_changes where property_id = a.id; -- a replace that was waiting for this room

  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (p_actor, 'room_stickers.unassign', 'property', a.id,
    format('Took QR sticker %s of batch %s off %s: it is blank again', s.seq, s.batch_id, a.name));
  return jsonb_build_object('fromId', a.id);
end $$;
revoke execute on function public.admin_unassign_sticker(text, uuid) from public, anon, authenticated;
grant execute on function public.admin_unassign_sticker(text, uuid) to service_role;
