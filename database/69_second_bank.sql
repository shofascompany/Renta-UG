-- 69 · a landlord can add up to TWO bank accounts (safe to run again; no data is deleted)
--
--  Bank accounts are optional: none, one or two. The first is landlord_pay_accounts.network = 'bank', the second
--  network = 'bank2'. The app keeps 'bank' filled first (removing the first moves the second into its place), so
--  submit_payment's check for a 'bank' account still means "the landlord has a bank account".

alter table public.landlord_pay_accounts drop constraint if exists landlord_pay_accounts_network_check;
-- (the third and fourth places of 83 are allowed too, so running this again keeps them)
alter table public.landlord_pay_accounts add constraint landlord_pay_accounts_network_check
  check (network in ('mtn', 'airtel', 'bank', 'bank2', 'bank3', 'bank4'));
alter table public.landlord_pay_accounts drop constraint if exists pay_accounts_bank_name;
alter table public.landlord_pay_accounts add constraint pay_accounts_bank_name
  check (network not in ('bank', 'bank2', 'bank3', 'bank4') or char_length(trim(coalesce(bank_name, ''))) between 2 and 80) not valid;

-- A second account left on its own (e.g. the first removed outside the app) becomes the first
update public.landlord_pay_accounts b set network = 'bank'
where b.network = 'bank2'
  and not exists (select 1 from public.landlord_pay_accounts a where a.landlord_id = b.landlord_id and a.network = 'bank');
