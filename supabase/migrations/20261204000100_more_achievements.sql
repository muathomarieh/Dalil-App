-- More achievements for the three places (Petra, Qusayr Amra, Qasr Kharana), and the automatic
-- grants that have a real server-side event behind them.
--
--   slug                          event (who grants it)
--   photo-challenge-<place slug>  photo_challenge_completions insert (20261204000200); its xp_reward
--                                 IS the Photo Challenge reward (50 XP), so the XP flows through the
--                                 usual user_achievements -> award_xp path
--   photo-challenge-all           the third of the three photo challenges (20261204000200)
--   first-review                  first place_reviews insert (20261204000300)
--   review-all-places             a review of each of the three places (20261204000300)
--   first-question                first user message in ai_messages (trigger below; the ai-chat Edge
--                                 Function writes it through ai_chat_start)
--   level-5                       profiles.level reaches 5 (trigger below)
--   first-ar                      NO automatic grant: opening an AR experience never reaches the
--                                 server (the .usdz is a public Storage file). Grant it with
--                                 private.grant_achievement_by_slug(user, 'first-ar') once a
--                                 server-side hook exists (docs/database/FUNCTIONS.md).
--
-- Grants are never revoked when the underlying row goes away (a deleted review keeps its badge).
-- image_url stays '' like the rest of the catalog: the app draws a rarity-coloured rosette.
-- Idempotent: upserts by slug, `create or replace`, `drop trigger if exists`, backfills `on conflict do nothing`.

begin;

-- ---------------------------------------------------------------------------------------------
-- Catalog
-- ---------------------------------------------------------------------------------------------
insert into public.achievements (slug, title, description, image_url, rarity, xp_reward)
values
  ('photo-challenge-petra', 'Petra Photo Challenge', 'Complete the Photo Challenge at Petra.', '', 'common', 50),
  ('photo-challenge-qusayr-amra', 'Qusayr Amra Photo Challenge', 'Complete the Photo Challenge at Qusayr Amra.', '', 'common', 50),
  ('photo-challenge-qasr-kharana', 'Qasr Kharana Photo Challenge', 'Complete the Photo Challenge at Qasr Kharana.', '', 'common', 50),
  ('photo-challenge-all', 'Through the Lens', 'Complete the Photo Challenge at Petra, Qusayr Amra and Qasr Kharana.', '', 'rare', 150),
  ('first-review', 'First Review', 'Rate and review a place.', '', 'common', 50),
  ('review-all-places', 'Seasoned Critic', 'Review Petra, Qusayr Amra and Qasr Kharana.', '', 'rare', 150),
  ('first-ar', 'AR Explorer', 'Open an AR experience.', '', 'common', 50),
  ('first-question', 'Curious Mind', 'Ask the Dalil guide your first question.', '', 'common', 50),
  ('level-5', 'Seasoned Explorer', 'Reach level 5.', '', 'epic', 100)
on conflict (slug) do update set
  title = excluded.title, description = excluded.description, image_url = excluded.image_url,
  rarity = excluded.rarity, xp_reward = excluded.xp_reward;

-- ---------------------------------------------------------------------------------------------
-- Grant by slug: what the event triggers call. Same contract as private.grant_achievement (true =
-- newly granted, XP credited once by the user_achievements triggers); false when the user already
-- has it or the slug is not in the catalog (an achievement removed by an admin just stops granting).
-- ---------------------------------------------------------------------------------------------
create or replace function private.grant_achievement_by_slug(p_user_id uuid, p_slug text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_achievement_id uuid;
begin
  select a.id into v_achievement_id from public.achievements a where a.slug = p_slug;
  if v_achievement_id is null or p_user_id is null then
    return false;
  end if;
  return private.grant_achievement(p_user_id, v_achievement_id);
end;
$$;
revoke execute on function private.grant_achievement_by_slug(uuid, text) from public, anon, authenticated;
grant execute on function private.grant_achievement_by_slug(uuid, text) to service_role;

-- ---------------------------------------------------------------------------------------------
-- first-question: the first user turn stored by ai_chat_start (service role, Edge Function).
-- ---------------------------------------------------------------------------------------------
create or replace function private.ai_messages_grant_first_question()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.grant_achievement_by_slug(c.user_id, 'first-question')
  from public.ai_conversations c
  where c.id = new.conversation_id;
  return new;
end;
$$;
revoke execute on function private.ai_messages_grant_first_question() from public;

drop trigger if exists ai_messages_grant_first_question on public.ai_messages;
create trigger ai_messages_grant_first_question
  after insert on public.ai_messages
  for each row when (new.role = 'user')
  execute function private.ai_messages_grant_first_question();

-- ---------------------------------------------------------------------------------------------
-- level-5: fires when an XP change moves the generated `level` from below 5 to 5 or more. The grant's
-- own XP updates the profile again, but then old.level >= 5 and the WHEN clause stops the recursion.
-- ---------------------------------------------------------------------------------------------
create or replace function private.profiles_grant_level_achievements()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.grant_achievement_by_slug(new.id, 'level-5');
  return new;
end;
$$;
revoke execute on function private.profiles_grant_level_achievements() from public;

drop trigger if exists profiles_grant_level_achievements on public.profiles;
create trigger profiles_grant_level_achievements
  after update of current_xp on public.profiles
  for each row when (new.level >= 5 and old.level < 5)
  execute function private.profiles_grant_level_achievements();

-- ---------------------------------------------------------------------------------------------
-- Backfill the events that already happened (idempotent).
-- ---------------------------------------------------------------------------------------------
select private.grant_achievement_by_slug(u.user_id, 'first-question')
from (
  select distinct c.user_id
  from public.ai_messages m
  join public.ai_conversations c on c.id = m.conversation_id
  where m.role = 'user'
) u;

select private.grant_achievement_by_slug(p.id, 'level-5')
from public.profiles p
where p.level >= 5;

commit;
