-- 72 · QR stickers start fresh: every sticker made so far is switched off and deleted
--      (safe to run again: the clean-up below runs ONCE, the first time; later runs change nothing)
--
--  • Every sticker made so far (all downloaded batches) is DELETED, with its batch. Scanning one of them afterwards
--    says the sticker no longer works; it can never work again (its code is kept in room_codes_retired, so no new
--    sticker is ever given the same code).
--  • No room has a code any more: a room only gets one when a sticker from a NEW batch is registered for it on the
--    QR stickers page (database/71). Batches are numbered from 1 again.
--  • The houses and rooms, their tenants and payments are not touched.

-- Things that must happen only once, and when they happened
create table if not exists public.renta_once (
  name text primary key,
  ran_at timestamptz not null default now()
);
alter table public.renta_once enable row level security; -- no policies: closed to the app
revoke all on public.renta_once from public, anon, authenticated;
grant all on public.renta_once to service_role;

do $$
declare
  v_rooms int;
  v_stickers int;
  v_batches int;
begin
  if exists (select 1 from public.renta_once where name = 'stickers_deleted') then
    return;
  end if;

  -- Their codes never work again, and are never given out again
  insert into public.room_codes_retired (code)
  select code from public.room_stickers
  union
  select room_code from public.properties where room_code is not null
  on conflict (code) do nothing;

  -- No room has a code any more
  perform set_config('renta.room_code', 'on', true);
  update public.properties set room_code = null where room_code is not null;
  get diagnostics v_rooms = row_count;
  perform set_config('renta.room_code', 'off', true);

  -- Every sticker and batch made so far is deleted
  select count(*) into v_stickers from public.room_stickers;
  select count(*) into v_batches from public.room_sticker_batches;
  delete from public.room_code_changes;
  delete from public.room_sticker_requests;
  delete from public.room_stickers;
  delete from public.room_sticker_batches;
  alter table public.room_sticker_batches alter column id restart with 1;

  insert into public.renta_once (name) values ('stickers_deleted');
  insert into public.admin_audit (actor, action, target_type, target_id, summary)
  values (null, 'room_stickers.fresh_start', 'sticker_batch', null,
    format('QR stickers start fresh: deleted %s sticker%s in %s batch%s; %s room%s no longer %s a code',
      v_stickers, case when v_stickers = 1 then '' else 's' end, v_batches, case when v_batches = 1 then '' else 'es' end,
      v_rooms, case when v_rooms = 1 then '' else 's' end, case when v_rooms = 1 then 'has' else 'have' end));
end $$;
