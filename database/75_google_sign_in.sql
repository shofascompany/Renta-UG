-- 75 · Continue with Google (safe to run again; no data is changed or deleted)
--
--  Supabase Auth stays the only list of users and the only sign-in system. This only remembers which Google account
--  belongs to which Renta account, checked by the server (server/googleAuth.js), never by the browser.
--
--  • google_identities: one Google account per Renta account, found by Google's permanent id (google_sub), never by
--    the email alone. Written only by the server. Each person can read their own row (Settings → Account).
--  • google_token_uses: each Google sign-in token works once (a copied token can't be used again). Server only.
--  • profiles.auth_provider: how the account was made ('email' = email and password, or registered by the main admin /
--    a landlord; 'google' = Continue with Google). profiles.avatar_url: the Google picture, set only when empty, so a
--    picture chosen later is never replaced. Neither can be changed from the app (08 lets users edit only name + phone).
--  • sign_in_methods(): whether the account has a password and which Google account is linked. A Google-only account
--    can't unlink Google (it would have no way to sign in).

create table if not exists public.google_identities (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  google_sub text not null,
  google_email text not null,
  email_verified boolean not null default false,
  picture_url text,
  linked_at timestamptz not null default now(),
  last_login_at timestamptz
);
create unique index if not exists google_identities_sub_key on public.google_identities (google_sub);
do $$ begin
  alter table public.google_identities add constraint google_identities_sub_check check (google_sub ~ '^[A-Za-z0-9_-]{1,255}$');
exception when duplicate_object then null; end $$;

alter table public.google_identities enable row level security;
revoke all on public.google_identities from public, anon, authenticated;
grant select on public.google_identities to authenticated;
grant all on public.google_identities to service_role;
drop policy if exists "google identity own" on public.google_identities;
create policy "google identity own" on public.google_identities for select to authenticated using (user_id = auth.uid());

create table if not exists public.google_token_uses (
  token_hash text primary key,
  expires_at timestamptz not null
);
alter table public.google_token_uses enable row level security;
revoke all on public.google_token_uses from public, anon, authenticated;
grant all on public.google_token_uses to service_role;

alter table public.profiles add column if not exists auth_provider text not null default 'email';
alter table public.profiles add column if not exists avatar_url text;
do $$ begin
  alter table public.profiles add constraint profiles_auth_provider_check check (auth_provider in ('email', 'google'));
exception when duplicate_object then null; end $$;

-- { password: true|false, google: { email, linkedAt } | null }
create or replace function public.sign_in_methods(p_user uuid) returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object(
    'password', coalesce((select coalesce(u.encrypted_password, '') <> '' from auth.users u where u.id = p_user), false),
    'google', (select jsonb_build_object('email', g.google_email, 'linkedAt', g.linked_at)
               from public.google_identities g where g.user_id = p_user)
  );
$$;
revoke execute on function public.sign_in_methods(uuid) from public, anon, authenticated;
grant execute on function public.sign_in_methods(uuid) to service_role;

create or replace function public.my_sign_in_methods() returns jsonb
language sql stable security definer set search_path = '' as $$
  select public.sign_in_methods(auth.uid());
$$;
revoke execute on function public.my_sign_in_methods() from public, anon;
grant execute on function public.my_sign_in_methods() to authenticated;
