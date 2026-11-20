-- Dalil core: profiles (API.md §2 User / UserSummary / UserStats), user settings and role helpers.
-- Identity (email, password, Apple/Google identities, refresh tokens) lives in auth.users and is
-- managed by Supabase Auth; the server's users / auth_identities / refresh_tokens tables are gone.

begin;

-- ---------------------------------------------------------------------------------------------
-- profiles: one row per auth user, created by the on_auth_user_created trigger.
-- ---------------------------------------------------------------------------------------------
create table if not exists public.profiles (
  id                  uuid primary key references auth.users (id) on delete cascade,
  -- Wire value of API.md `UserType`.
  user_type           text not null default 'Traveler'
                        constraint profiles_user_type_check check (user_type in ('Traveler', 'Business')),
  -- Authorization role. Never user-editable: no column grant, changed only by private functions
  -- or an admin with the service role. `admin` is assigned by hand.
  role                text not null default 'traveler'
                        constraint profiles_role_check check (role in ('traveler', 'business', 'admin')),
  -- Set once the account type was chosen (email sign-up metadata or public.set_user_type()).
  -- Null for a fresh Apple/Google account that may still pick `Business` once.
  user_type_chosen_at timestamptz,
  display_name        text not null
                        constraint profiles_display_name_check check (char_length(display_name) between 1 and 50),
  bio                 text not null default ''
                        constraint profiles_bio_check check (char_length(bio) <= 300),
  -- Storage object path in bucket `avatars` (`<id>/<file>`), never a URL. Null = no avatar.
  avatar_path         text
                        constraint profiles_avatar_path_check check (
                          avatar_path is null
                          or (char_length(avatar_path) <= 1024 and avatar_path like (id::text || '/%') and avatar_path not like '%..%')
                        ),
  -- Server-owned stats (API.md UserStats). XP changes only through private.award_xp().
  current_xp          integer not null default 0 constraint profiles_current_xp_check check (current_xp >= 0),
  -- Levelling rule, single source of truth: reaching level L+1 needs (L+1) * 100 total XP,
  -- so level = max(1, floor(xp / 100)) and nextLevelXP = (level + 1) * 100.
  level               integer generated always as (greatest(1, current_xp / 100)) stored,
  next_level_xp       integer generated always as ((greatest(1, current_xp / 100) + 1) * 100) stored,
  current_title       text not null default 'Beginner Explorer',
  stamps_collected    integer not null default 0 constraint profiles_stamps_collected_check check (stamps_collected >= 0),
  places_visited      integer not null default 0 constraint profiles_places_visited_check check (places_visited >= 0),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  constraint profiles_role_matches_type check (
    role = 'admin' or role = lower(user_type)
  )
);

comment on table public.profiles is 'App profile per auth user (API.md §2). Stats are server-owned.';
comment on column public.profiles.avatar_path is 'Path in storage bucket avatars; the client builds the public URL.';

create index if not exists profiles_role_idx on public.profiles (role) where role <> 'traveler';

-- Normalise user-editable text before constraints run.
create or replace function private.normalize_profile()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.display_name := pg_catalog.btrim(new.display_name);
  if new.avatar_path is not null and pg_catalog.btrim(new.avatar_path) = '' then
    new.avatar_path := null;
  end if;
  return new;
end;
$$;
revoke execute on function private.normalize_profile() from public;

drop trigger if exists profiles_normalize on public.profiles;
create trigger profiles_normalize
  before insert or update of display_name, avatar_path on public.profiles
  for each row execute function private.normalize_profile();

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------------------------
-- user_settings: API.md UserSettings, owner-only (kept out of profiles so other users never see it).
-- ---------------------------------------------------------------------------------------------
create table if not exists public.user_settings (
  user_id               uuid primary key references public.profiles (id) on delete cascade,
  notifications_enabled boolean not null default true,
  email_notifications   boolean not null default true,
  push_notifications    boolean not null default true,
  location_sharing      boolean not null default true,
  language              text not null default 'en'
                          constraint user_settings_language_check check (language ~ '^[a-z]{2,3}(-[A-Za-z0-9]{2,8})?$'),
  is_dark_theme         boolean not null default true,
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now()
);

comment on table public.user_settings is 'Per-user app settings (API.md §2 UserSettings). Owner-only.';

drop trigger if exists user_settings_set_updated_at on public.user_settings;
create trigger user_settings_set_updated_at
  before update on public.user_settings
  for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------------------------
-- Role helpers. Store migrations reference these exact names.
-- ---------------------------------------------------------------------------------------------
create or replace function private.current_user_role()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select p.role from public.profiles p where p.id = (select auth.uid())
$$;

create or replace function private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select private.current_user_role()) = 'admin', false)
$$;

revoke execute on function private.current_user_role() from public;
revoke execute on function private.is_admin() from public;
grant execute on function private.current_user_role() to anon, authenticated, service_role;
grant execute on function private.is_admin() to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Auto-create profile + settings on sign-up.
-- raw_user_meta_data is user-controlled: only displayName / userType are read from it, and the
-- role is derived from userType (never `admin`). Email sign-up passes
-- `options.data = { displayName, userType }`; Apple/Google provide `full_name` / `name`.
-- ---------------------------------------------------------------------------------------------
create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  meta        jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  raw_type    text  := pg_catalog.lower(pg_catalog.btrim(coalesce(meta ->> 'userType', meta ->> 'user_type', '')));
  chosen_type text;
  name        text;
begin
  chosen_type := case raw_type when 'business' then 'Business' when 'traveler' then 'Traveler' else null end;

  name := pg_catalog.btrim(coalesce(
    nullif(pg_catalog.btrim(meta ->> 'displayName'), ''),
    nullif(pg_catalog.btrim(meta ->> 'display_name'), ''),
    nullif(pg_catalog.btrim(meta ->> 'full_name'), ''),
    nullif(pg_catalog.btrim(meta ->> 'name'), ''),
    nullif(pg_catalog.split_part(coalesce(new.email, ''), '@', 1), ''),
    'Explorer'
  ));
  name := pg_catalog.left(name, 50);

  insert into public.profiles (id, user_type, role, user_type_chosen_at, display_name)
  values (
    new.id,
    coalesce(chosen_type, 'Traveler'),
    pg_catalog.lower(coalesce(chosen_type, 'Traveler')),
    case when chosen_type is not null then now() end,
    name
  )
  on conflict (id) do nothing;

  insert into public.user_settings (user_id) values (new.id) on conflict (user_id) do nothing;
  return new;
end;
$$;
revoke execute on function private.handle_new_user() from public;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_user();

-- ---------------------------------------------------------------------------------------------
-- Grants and RLS
-- ---------------------------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.user_settings enable row level security;

revoke all on public.profiles from anon, authenticated;
revoke all on public.user_settings from anon, authenticated;
grant all on public.profiles, public.user_settings to service_role;

-- anon sees UserSummary columns only (post authors in the public feed).
grant select (id, display_name, avatar_path, level) on public.profiles to anon;
-- authenticated: everything except `role` (read it via private.current_user_role()).
grant select (id, user_type, user_type_chosen_at, display_name, bio, avatar_path, current_xp, level,
              next_level_xp, current_title, stamps_collected, places_visited, created_at, updated_at)
  on public.profiles to authenticated;
-- PATCH /me: only these columns are writable. role, user_type, XP and stats are not.
grant update (display_name, bio, avatar_path) on public.profiles to authenticated;

grant select on public.user_settings to authenticated;
grant update (notifications_enabled, email_notifications, push_notifications, location_sharing,
              language, is_dark_theme)
  on public.user_settings to authenticated;

drop policy if exists profiles_select_anon on public.profiles;
create policy profiles_select_anon on public.profiles
  for select to anon using (true);

drop policy if exists profiles_select_authenticated on public.profiles;
create policy profiles_select_authenticated on public.profiles
  for select to authenticated using (true);

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

drop policy if exists user_settings_select_own on public.user_settings;
create policy user_settings_select_own on public.user_settings
  for select to authenticated using (user_id = (select auth.uid()));

drop policy if exists user_settings_update_own on public.user_settings;
create policy user_settings_update_own on public.user_settings
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

commit;
