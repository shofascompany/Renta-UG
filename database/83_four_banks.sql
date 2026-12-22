-- 83 · a landlord can add up to FOUR bank accounts (safe to run again; no data is deleted)
--
--  Bank accounts stay optional: none, one, two, three or four. They are landlord_pay_accounts.network = 'bank',
--  'bank2', 'bank3' and 'bank4', always filled in that order: removing one moves the ones after it up a place (the app
--  does it, and so does this file for any gap), so 'bank' is there whenever the landlord has a bank account. That is
--  what submit_payment (68) and submit_utility_payment (79) check before a tenant pays by bank.
--
--  41, 68 and 69 no longer delete or reject these accounts when update_existing.sql runs them again.

-- Gaps closed: each landlord's bank accounts take 'bank', 'bank2', … in their order. One at a time, lowest first, so
-- a place is always free before an account moves into it (no two accounts of a landlord share a place).
do $$
declare
  r record;
  v_slots text[] := array['bank', 'bank2', 'bank3', 'bank4'];
begin
  for r in
    select id, network,
           row_number() over (partition by landlord_id order by array_position(v_slots, network)) as n
    from public.landlord_pay_accounts
    where network = any (v_slots)
    order by landlord_id, array_position(v_slots, network)
  loop
    if r.network <> v_slots[r.n] then
      update public.landlord_pay_accounts set network = v_slots[r.n], updated_at = now() where id = r.id;
    end if;
  end loop;
end $$;

alter table public.landlord_pay_accounts drop constraint if exists landlord_pay_accounts_network_check;
alter table public.landlord_pay_accounts add constraint landlord_pay_accounts_network_check
  check (network in ('mtn', 'airtel', 'bank', 'bank2', 'bank3', 'bank4'));
alter table public.landlord_pay_accounts drop constraint if exists pay_accounts_bank_name;
alter table public.landlord_pay_accounts add constraint pay_accounts_bank_name
  check (network not in ('bank', 'bank2', 'bank3', 'bank4') or char_length(trim(coalesce(bank_name, ''))) between 2 and 80) not valid;
