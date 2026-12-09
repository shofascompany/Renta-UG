-- 76 · "Remove room" from a QR sticker: WHY, and can the sticker still be used?
--      (safe to run again; no room, tenant or payment is deleted)
--
--  • The 6-digit code emailed to the owner is checked FIRST (database/74). Only then does the main admin choose:
--      1. why the room is coming off the sticker: from a list they can search, or "Other" and type it. A typed reason
--         joins the list for next time (room_sticker_reasons).
--      2. can the sticker still be used?
--           yes → the room comes off and the sticker is blank: scanning it registers it for any room (as in 74)
--           no  → the room comes off and the sticker is DELETED: it never works again. Its code is kept in
--                 room_codes_retired (database/71), so no new sticker is ever given it, and scanning it says so.
--  • The reason and what was done are written in the activity log.
--  • Between the code and the choice the server keeps a one-time pass for 15 minutes (room_sticker_checks with
--    purpose 'unassign_ok'), so the emailed code is checked once and the choice can't be made without it.

-- ── The pass between the code and the choice ──
alter table public.room_sticker_checks drop constraint if exists room_sticker_checks_purpose_check;
alter table public.room_sticker_checks
  add constraint room_sticker_checks_purpose_check check (purpose in ('download', 'move', 'unassign', 'unassign_ok'));

-- ── Reasons a room comes off a sticker ──
create table if not exists public.room_sticker_reasons (
  id uuid primary key default gen_random_uuid(),
  label text not null check (char_length(label) between 3 and 120),
  custom boolean not null default true, -- typed by the main admin ("Other"), not one of the list below
  position int, -- the order of the list below
  uses int not null default 0,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);
create unique index if not exists room_sticker_reasons_label_key on public.room_sticker_reasons (lower(label));

alter table public.room_sticker_reasons enable row level security;
drop policy if exists "sticker reasons main admin read" on public.room_sticker_reasons;
create policy "sticker reasons main admin read" on public.room_sticker_reasons for select to authenticated using (public.is_superadmin());
revoke all on public.room_sticker_reasons from public, anon, authenticated;
grant select on public.room_sticker_reasons to authenticated;
grant all on public.room_sticker_reasons to service_role;

insert into public.room_sticker_reasons (label, custom, position) values
  ('Torn or damaged', false, 1),
  ('Faded or hard to scan', false, 2),
  ('Peeled off or fell off the wall', false, 3),
  ('Lost or missing', false, 4),
  ('Stolen', false, 5),
  ('Painted over or covered', false, 6),
  ('Water, sun or weather damage', false, 7),
  ('Printed badly: the QR code does not scan', false, 8),
  ('Stuck on the wrong door', false, 9),
  ('Registered to the wrong room by mistake', false, 10),
  ('Moving it to another room', false, 11),
  ('Room renovated or repainted', false, 12),
  ('Room merged, split or rebuilt', false, 13),
  ('Room no longer rented out', false, 14),
  ('House sold or demolished', false, 15),
  ('Landlord asked for it to be removed', false, 16),
  ('Landlord left Renta UG', false, 17),
  ('Tenant removed or damaged it', false, 18),
  ('Used for testing', false, 19)
on conflict do nothing;

-- ── Server only, after the 6-digit code: take the room off, keep the sticker blank or delete it → { fromId, kept } ──
create or replace function public.admin_remove_sticker_room(p_code text, p_actor uuid, p_reason text, p_keep boolean)
returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_code text := regexp_replace(coalesce(p_code, ''), '\D', '', 'g');
  v_reason text := regexp_replace(btrim(coalesce(p_reason, '')), '\s+', ' ', 'g');
  s record;
  a record;
begin
  if not exists (select 1 from public.profiles where id = p_actor and role = 'superadmin') then
    raise exception 'Only the main admin can do this.';
  end if;
  if char_length(v_reason) not between 3 and 120 then
    raise exception 'Choose why the room is coming off, or type the reason (3 to 120 characters).';
  end if;
  if p_keep is null then
    raise exception 'Choose whether the sticker can still be used.';
  end if;
  select * into s from public.room_stickers where code = v_code for update;
  if not found then raise exception 'This QR code is not a Renta sticker.'; end if;
  if s.retired_at is not null then raise exception 'This sticker was replaced and no longer works.'; end if;
  select id, name into a from public.properties where room_code = v_code for update;
  if not found then raise exception 'This sticker has no room. It is already blank.'; end if;

  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code = null where id = a.id;
  perform set_config('renta.room_code', 'off', true);
  delete from public.room_code_changes where property_id = a.id; -- a replace that was waiting for this room

  if p_keep then
    update public.room_stickers set property_id = null, assigned_at = null, assigned_by = null where code = v_code;
  else
    -- Never works again, and its code is never given to a new sticker
    insert into public.room_codes_retired (code) values (v_code) on conflict (code) do nothing;
    delete from public.room_stickers where code = v_code;
  end if;

  -- The reason joins the list, or is counted once more
  insert into public.room_sticker_reasons as r (label, custom, uses, created_by)
  values (v_reason, true, 1, p_actor)
  on conflict ((lower(label))) do update set uses = r.uses + 1;

  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (p_actor, case when p_keep then 'room_stickers.unassign' else 'room_stickers.delete' end, 'property', a.id,
    format('Took QR sticker %s of batch %s off %s: %s. Reason: %s', s.seq, s.batch_id, a.name,
      case when p_keep then 'it is blank again' else 'the sticker was deleted and never works again' end, v_reason));
  return jsonb_build_object('fromId', a.id, 'kept', p_keep);
end $$;
revoke execute on function public.admin_remove_sticker_room(text, uuid, text, boolean) from public, anon, authenticated;
grant execute on function public.admin_remove_sticker_room(text, uuid, text, boolean) to service_role;
