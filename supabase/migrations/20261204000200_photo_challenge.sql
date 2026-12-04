-- Photo Challenge rewards: once the on-device model recognises the place in the user's photo, the app
-- calls rpc/complete_photo_challenge(place). The first success per (user, place) is stored and pays
-- 50 XP; later successes answer "already completed" and pay nothing.
--
-- XP: the reward is the achievement `photo-challenge-<place slug>` (xp_reward 50, catalog in
-- 20261204000100), granted by the trigger below. So XP still changes only through
-- user_achievements -> private.award_xp (profiles.level / next_level_xp follow), and the third place
-- also grants `photo-challenge-all`.
--
-- Trust: recognition runs on the device (Core ML), so the server cannot check the photo; the client
-- asserts success. The RPC is kept minimal on purpose: signed-in callers only, their own row
-- (auth.uid(), never a parameter), existing places only, once per place. The worst a modified client
-- can do is claim the three challenges: at most 3 x 50 + 150 XP per account.
-- Idempotent: `if not exists`, `create or replace`, `drop ... if exists`.

begin;

create table if not exists public.photo_challenge_completions (
  user_id       uuid not null references public.profiles (id) on delete cascade,
  place_id      uuid not null references public.places (id) on delete cascade,
  completed_at  timestamptz not null default now(),
  primary key (user_id, place_id)
);

comment on table public.photo_challenge_completions is
  'One row per (user, place) Photo Challenge success. Owner reads; written only by public.complete_photo_challenge().';

-- The primary key covers user_id; this covers the place FK (cascade on place delete).
create index if not exists photo_challenge_completions_place_id_idx on public.photo_challenge_completions (place_id);

-- ---------------------------------------------------------------------------------------------
-- Achievements for a new completion (also when an admin inserts one with the service role).
-- ---------------------------------------------------------------------------------------------
create or replace function private.photo_challenge_grant_achievements()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_slug text;
begin
  select p.slug into v_slug from public.places p where p.id = new.place_id;
  perform private.grant_achievement_by_slug(new.user_id, 'photo-challenge-' || v_slug);

  -- The app covers exactly these three places; `photo-challenge-all` means all of them.
  if (select count(*)
        from public.photo_challenge_completions c
        join public.places p on p.id = c.place_id
       where c.user_id = new.user_id
         and p.slug in ('petra', 'qusayr-amra', 'qasr-kharana')) = 3 then
    perform private.grant_achievement_by_slug(new.user_id, 'photo-challenge-all');
  end if;
  return new;
end;
$$;
revoke execute on function private.photo_challenge_grant_achievements() from public;

drop trigger if exists photo_challenge_completions_grant_achievements on public.photo_challenge_completions;
create trigger photo_challenge_completions_grant_achievements
  after insert on public.photo_challenge_completions
  for each row execute function private.photo_challenge_grant_achievements();

-- ---------------------------------------------------------------------------------------------
-- RLS: owners read their completions; nobody but the RPC (definer) and the service role writes.
-- ---------------------------------------------------------------------------------------------
alter table public.photo_challenge_completions enable row level security;

revoke all on public.photo_challenge_completions from anon, authenticated;
grant all on public.photo_challenge_completions to service_role;
grant select on public.photo_challenge_completions to authenticated;

drop policy if exists photo_challenge_completions_select_own on public.photo_challenge_completions;
create policy photo_challenge_completions_select_own on public.photo_challenge_completions for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));

-- ---------------------------------------------------------------------------------------------
-- rpc/complete_photo_challenge(p_place_id)
-- Returns {
--   alreadyCompleted: boolean,   true when this user had completed this place before (nothing paid)
--   xpAwarded: integer,          the challenge reward credited now (50, or 0 when already completed)
--   completedAt: timestamptz,    first completion time
--   achievements: [ { id, slug, title, description, imageUrl, rarity, xpReward } ]
--                                other achievements unlocked by this call (photo-challenge-all, level-5),
--                                not including the challenge's own `photo-challenge-<slug>`
-- }
-- Errors: PT401 unauthorized (no session), PT404 not_found (unknown place).
-- ---------------------------------------------------------------------------------------------
create or replace function public.complete_photo_challenge(p_place_id uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_slug text;
  v_before uuid[];
  v_completed_at timestamptz;
  v_xp integer;
  v_achievements jsonb;
begin
  if v_uid is null then
    raise exception 'Sign in first.' using errcode = 'PT401', hint = 'unauthorized';
  end if;
  select p.slug into v_slug from public.places p where p.id = p_place_id;
  if v_slug is null then
    raise exception 'This place no longer exists.' using errcode = 'PT404', hint = 'not_found';
  end if;

  select coalesce(pg_catalog.array_agg(ua.achievement_id), '{}') into v_before
    from public.user_achievements ua where ua.user_id = v_uid;

  insert into public.photo_challenge_completions (user_id, place_id)
  values (v_uid, p_place_id)
  on conflict (user_id, place_id) do nothing
  returning completed_at into v_completed_at;

  if v_completed_at is null then
    select c.completed_at into v_completed_at
      from public.photo_challenge_completions c
     where c.user_id = v_uid and c.place_id = p_place_id;
    return pg_catalog.jsonb_build_object(
      'alreadyCompleted', true, 'xpAwarded', 0, 'completedAt', v_completed_at,
      'achievements', '[]'::jsonb);
  end if;

  -- What the insert trigger just granted (anything the user did not have before this call).
  select coalesce(sum(ua.xp_awarded) filter (where a.slug = 'photo-challenge-' || v_slug), 0)::integer,
         coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
                    'id', a.id, 'slug', a.slug, 'title', a.title, 'description', a.description,
                    'imageUrl', a.image_url, 'rarity', a.rarity, 'xpReward', ua.xp_awarded)
                  order by ua.xp_awarded, a.title) filter (where a.slug <> 'photo-challenge-' || v_slug),
                  '[]'::jsonb)
    into v_xp, v_achievements
    from public.user_achievements ua
    join public.achievements a on a.id = ua.achievement_id
   where ua.user_id = v_uid
     and ua.achievement_id <> all (v_before);

  return pg_catalog.jsonb_build_object(
    'alreadyCompleted', false, 'xpAwarded', v_xp, 'completedAt', v_completed_at,
    'achievements', v_achievements);
end;
$$;

revoke execute on function public.complete_photo_challenge(uuid) from public, anon;
grant execute on function public.complete_photo_challenge(uuid) to authenticated, service_role;

commit;
