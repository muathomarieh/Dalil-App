-- The app now covers three places: Petra, Qusayr Amra and Qasr Kharana. The Dead Sea is gone, so
-- its achievement (reference data from 20261120002000_reference_data.sql) is replaced by one for
-- the two Umayyad desert castles. Same shape as the rest of the catalog: common, 100 XP.
--
-- Deleting the achievement cascades to user_achievements (FK on delete cascade); the
-- user_achievements_apply_xp trigger debits the XP each grant had awarded, so profiles stay
-- consistent. The places themselves are content and are removed by
-- supabase/content/20261202_focus_three_places.sql, not here.
-- Idempotent: safe to re-run.

begin;

delete from public.achievements where slug = 'dead-sea';

insert into public.achievements (slug, title, description, image_url, rarity, xp_reward)
values ('desert-castles', 'Desert Castles', 'Visit Qusayr Amra and Qasr Kharana.', '', 'common', 100)
on conflict (slug) do update set
  title = excluded.title, description = excluded.description, image_url = excluded.image_url,
  rarity = excluded.rarity, xp_reward = excluded.xp_reward;

commit;
