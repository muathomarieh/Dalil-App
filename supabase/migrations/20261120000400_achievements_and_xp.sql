-- Dalil core: achievements (API.md §5), earned achievements (GET /me/achievements) and XP.
-- XP is server-owned: clients have no write grant on profiles.current_xp; it changes only through
-- private.award_xp(), called by the user_achievements triggers below. Level and nextLevelXP are
-- generated columns on public.profiles, so they can never disagree with current_xp.

begin;

create table if not exists public.achievements (
  id          uuid primary key default gen_random_uuid(),
  slug        text not null constraint achievements_slug_key unique,
  title       text not null constraint achievements_title_check check (char_length(title) between 1 and 200),
  description text not null default '',
  -- Absolute URL or asset-catalog name; '' = no image (API.md imageURL is a required string).
  image_url   text not null default '',
  rarity      text not null default 'common'
                constraint achievements_rarity_check check (rarity in ('common', 'rare', 'epic', 'legendary')),
  xp_reward   integer not null default 0 constraint achievements_xp_reward_check check (xp_reward >= 0),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

comment on table public.achievements is 'Achievement catalog (API.md §5). Public read, admin-managed.';

-- GET /achievements order: xp_reward asc, title asc.
create index if not exists achievements_list_idx on public.achievements (xp_reward, title);

drop trigger if exists achievements_set_updated_at on public.achievements;
create trigger achievements_set_updated_at
  before update on public.achievements
  for each row execute function private.set_updated_at();

create table if not exists public.user_achievements (
  user_id        uuid not null references public.profiles (id) on delete cascade,
  achievement_id uuid not null references public.achievements (id) on delete cascade,
  earned_at      timestamptz not null default now(),
  -- XP actually credited for this grant (so a later xp_reward edit or a revoke stays consistent).
  xp_awarded     integer not null default 0 constraint user_achievements_xp_awarded_check check (xp_awarded >= 0),
  primary key (user_id, achievement_id)
);

comment on table public.user_achievements is 'Achievements earned per user. Written only by the server (service role / admin).';

create index if not exists user_achievements_achievement_id_idx on public.user_achievements (achievement_id);
-- GET /me/achievements order: earned_at desc, achievement_id desc.
create index if not exists user_achievements_user_feed_idx on public.user_achievements (user_id, earned_at desc, achievement_id desc);

-- ---------------------------------------------------------------------------------------------
-- XP
-- ---------------------------------------------------------------------------------------------
-- Adds (or with a negative amount removes) XP atomically; never goes below 0. Returns new XP.
create or replace function private.award_xp(p_user_id uuid, p_amount integer)
returns integer
language sql
security definer
set search_path = ''
as $$
  update public.profiles
     set current_xp = greatest(0, current_xp + p_amount)
   where id = p_user_id
  returning current_xp
$$;
revoke execute on function private.award_xp(uuid, integer) from public, anon, authenticated;
grant execute on function private.award_xp(uuid, integer) to service_role;

-- BEFORE INSERT: snapshot the reward. AFTER INSERT/DELETE: credit / debit it.
create or replace function private.user_achievements_snapshot_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  select a.xp_reward into new.xp_awarded from public.achievements a where a.id = new.achievement_id;
  new.xp_awarded := coalesce(new.xp_awarded, 0);
  return new;
end;
$$;

create or replace function private.user_achievements_apply_xp()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    perform private.award_xp(new.user_id, new.xp_awarded);
    return new;
  else
    perform private.award_xp(old.user_id, -old.xp_awarded);
    return old;
  end if;
end;
$$;
revoke execute on function private.user_achievements_snapshot_xp() from public;
revoke execute on function private.user_achievements_apply_xp() from public;

drop trigger if exists user_achievements_snapshot_xp on public.user_achievements;
create trigger user_achievements_snapshot_xp
  before insert on public.user_achievements
  for each row execute function private.user_achievements_snapshot_xp();

drop trigger if exists user_achievements_apply_xp on public.user_achievements;
create trigger user_achievements_apply_xp
  after insert or delete on public.user_achievements
  for each row execute function private.user_achievements_apply_xp();

-- Idempotent grant for server-side SQL (admin tools, the SQL editor, future definer RPCs). It is in
-- `private`, which PostgREST does not expose, so Edge Functions cannot call it through supabase-js.
-- Returns true when newly granted (XP credited once), false when the user already had it.
create or replace function private.grant_achievement(p_user_id uuid, p_achievement_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  inserted integer;
begin
  insert into public.user_achievements (user_id, achievement_id)
  values (p_user_id, p_achievement_id)
  on conflict do nothing;
  get diagnostics inserted = row_count;
  return inserted > 0;
end;
$$;
revoke execute on function private.grant_achievement(uuid, uuid) from public, anon, authenticated;
grant execute on function private.grant_achievement(uuid, uuid) to service_role;

-- ---------------------------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------------------------
alter table public.achievements enable row level security;
alter table public.user_achievements enable row level security;

revoke all on public.achievements, public.user_achievements from anon, authenticated;
grant all on public.achievements, public.user_achievements to service_role;

grant select on public.achievements to anon, authenticated;
grant insert, update, delete on public.achievements to authenticated;   -- admin only (policies)

grant select on public.user_achievements to authenticated;
grant insert (user_id, achievement_id, earned_at), delete on public.user_achievements to authenticated; -- admin only

drop policy if exists achievements_select_all on public.achievements;
create policy achievements_select_all on public.achievements for select to anon, authenticated using (true);
drop policy if exists achievements_insert_admin on public.achievements;
create policy achievements_insert_admin on public.achievements for insert to authenticated with check ((select private.is_admin()));
drop policy if exists achievements_update_admin on public.achievements;
create policy achievements_update_admin on public.achievements for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));
drop policy if exists achievements_delete_admin on public.achievements;
create policy achievements_delete_admin on public.achievements for delete to authenticated using ((select private.is_admin()));

drop policy if exists user_achievements_select_own on public.user_achievements;
create policy user_achievements_select_own on public.user_achievements for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
drop policy if exists user_achievements_insert_admin on public.user_achievements;
create policy user_achievements_insert_admin on public.user_achievements for insert to authenticated
  with check ((select private.is_admin()));
drop policy if exists user_achievements_delete_admin on public.user_achievements;
create policy user_achievements_delete_admin on public.user_achievements for delete to authenticated
  using ((select private.is_admin()));

commit;
