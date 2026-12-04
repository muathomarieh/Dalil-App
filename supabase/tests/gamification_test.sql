-- Dalil gamification: Photo Challenge rewards, place reviews (+ derived places.rating) and the
-- automatic achievement grants (20261204000100-000300). Plain SQL, rolled back.
--
-- Run after the shim, all migrations and seeds (ON_ERROR_STOP=1; needs pgvector for ai_chat_start):
--   psql -v ON_ERROR_STOP=1 -d dalil_gamification_check -f supabase/tests/gamification_test.sql
-- Prints "gamification_test: OK" on success.

\set QUIET on
\o /dev/null
begin;

create function pg_temp.expect_error(stmt text, expected_state text, label text)
returns void language plpgsql as $$
begin
  execute stmt;
  raise exception 'FAIL [%]: expected SQLSTATE % but statement succeeded', label, expected_state;
exception
  when others then
    if sqlerrm like 'FAIL [%' then raise; end if;
    if sqlstate <> expected_state then
      raise exception 'FAIL [%]: expected SQLSTATE %, got % (%)', label, expected_state, sqlstate, sqlerrm;
    end if;
end;
$$;

create function pg_temp.check(ok boolean, label text)
returns void language plpgsql as $$
begin
  if ok is distinct from true then raise exception 'FAIL [%]', label; end if;
end;
$$;

create function pg_temp.expect_rows(stmt text, expected integer, label text)
returns void language plpgsql as $$
declare
  n integer;
begin
  execute stmt;
  get diagnostics n = row_count;
  if n <> expected then raise exception 'FAIL [%]: expected % rows, got %', label, expected, n; end if;
end;
$$;

create function pg_temp.login(p_user uuid)
returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
$$;

create function pg_temp.xp(p_user uuid)
returns integer language sql as $$
  select current_xp from public.profiles where id = p_user;
$$;

create function pg_temp.has(p_user uuid, p_slug text)
returns boolean language sql as $$
  select exists (select 1 from public.user_achievements ua join public.achievements a on a.id = ua.achievement_id
                 where ua.user_id = p_user and a.slug = p_slug);
$$;

-- Fixtures: T = traveler (seed, 200 XP), B = business (seed, reviewed Petra), A = admin, D = to delete.
-- Places: P = petra, Q = qusayr-amra, K = qasr-kharana.
insert into auth.users (id, email, raw_user_meta_data) values
  ('c0000000-0000-4000-8000-0000000000ad', 'admin@test.dev', '{"displayName": "Admin"}'),
  ('c0000000-0000-4000-8000-00000000000d', 'delete@test.dev', '{"displayName": "Deleter"}');
update public.profiles set role = 'admin' where id = 'c0000000-0000-4000-8000-0000000000ad';

-- ---------------------------------------------------------------------------------------------
-- Catalog and seed state
-- ---------------------------------------------------------------------------------------------
select pg_temp.check((select count(*) = 9 from public.achievements where slug in (
  'photo-challenge-petra', 'photo-challenge-qusayr-amra', 'photo-challenge-qasr-kharana', 'photo-challenge-all',
  'first-review', 'review-all-places', 'first-ar', 'first-question', 'level-5')), 'new achievements in the catalog');
select pg_temp.check((select xp_reward = 50 from public.achievements where slug = 'photo-challenge-petra'),
  'photo challenge pays 50 XP');
select pg_temp.check((select rating = 5 and review_count = 1 and popularity = 5 from public.places where slug = 'petra'),
  'seeded Petra numbers replaced by the real aggregate (1 review, 5 stars)');
select pg_temp.check((select bool_and(rating = 0 and review_count = 0) from public.places where slug <> 'petra'),
  'castles without reviews: 0 / 0');
select pg_temp.check(pg_temp.has('a0000000-0000-4000-8000-000000000002', 'first-review'), 'seeded review granted first-review');
select pg_temp.check(pg_temp.xp('a0000000-0000-4000-8000-000000000001') = 200, 'traveler starts at 200 XP');

-- ---------------------------------------------------------------------------------------------
-- anon
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"role":"anon"}', true);
set local role anon;
select pg_temp.expect_error($$select public.complete_photo_challenge('7782cc42-6029-4891-99a4-ae9b14eebc34')$$,
  '42501', 'anon cannot call complete_photo_challenge');
select pg_temp.expect_error('select * from public.photo_challenge_completions', '42501', 'anon cannot read completions');
select pg_temp.expect_error('select * from public.place_reviews', '42501', 'anon cannot read reviews');
select pg_temp.expect_error('select * from public.place_reviews_feed', '42501', 'anon cannot read the review feed');
select pg_temp.expect_error($$insert into public.place_reviews (place_id, rating) values ('7782cc42-6029-4891-99a4-ae9b14eebc34', 5)$$,
  '42501', 'anon cannot review');
reset role;

-- authenticated role without a user id (no session) -> PT401
select set_config('request.jwt.claims', '{"role":"authenticated"}', true);
set local role authenticated;
select pg_temp.expect_error($$select public.complete_photo_challenge('7782cc42-6029-4891-99a4-ae9b14eebc34')$$,
  'PT401', 'no session: unauthorized');
reset role;

-- ---------------------------------------------------------------------------------------------
-- Photo Challenge: traveler
-- ---------------------------------------------------------------------------------------------
select pg_temp.login('a0000000-0000-4000-8000-000000000001');
set local role authenticated;

select pg_temp.check((select (r ->> 'alreadyCompleted')::boolean = false and (r ->> 'xpAwarded')::int = 50
                             and r -> 'achievements' = '[]'::jsonb and r ? 'completedAt'
                      from (select public.complete_photo_challenge('7782cc42-6029-4891-99a4-ae9b14eebc34') r) x),
  'first Petra success: +50 XP, no other achievement');
select pg_temp.check((select current_xp = 250 from public.profiles where id = 'a0000000-0000-4000-8000-000000000001'),
  'XP credited through the achievement (200 -> 250)');
select pg_temp.check(pg_temp.has('a0000000-0000-4000-8000-000000000001', 'photo-challenge-petra'), 'photo-challenge-petra earned');
select pg_temp.check((select count(*) = 1 from public.photo_challenge_completions), 'owner reads the completion');

select pg_temp.check((select (r ->> 'alreadyCompleted')::boolean and (r ->> 'xpAwarded')::int = 0
                      from (select public.complete_photo_challenge('7782cc42-6029-4891-99a4-ae9b14eebc34') r) x),
  'second Petra success: already completed, 0 XP');
select pg_temp.check((select current_xp = 250 from public.profiles where id = 'a0000000-0000-4000-8000-000000000001'),
  'no XP for a repeat');
select pg_temp.check((select count(*) = 1 from public.photo_challenge_completions), 'still one completion for Petra');

select pg_temp.expect_error($$select public.complete_photo_challenge('00000000-0000-4000-8000-000000000000')$$,
  'PT404', 'unknown place: not found');
select pg_temp.expect_error($$insert into public.photo_challenge_completions (user_id, place_id)
                              values ('a0000000-0000-4000-8000-000000000001', 'ef8ae5dd-5374-43b6-b242-c1975885bc26')$$,
  '42501', 'no direct insert of completions');
select pg_temp.expect_error($$delete from public.photo_challenge_completions$$, '42501', 'no delete of completions');
select pg_temp.expect_error($$update public.photo_challenge_completions set completed_at = now()$$, '42501', 'no update of completions');

-- Qusayr Amra, then Qasr Kharana: the third grants photo-challenge-all (150), which lifts the
-- traveler to 500 XP = level 5 and grants level-5 (100) on the way.
select pg_temp.check((select (r ->> 'xpAwarded')::int = 50 and r -> 'achievements' = '[]'::jsonb
                      from (select public.complete_photo_challenge('ef8ae5dd-5374-43b6-b242-c1975885bc26') r) x),
  'Qusayr Amra: +50');
select pg_temp.check((select (r ->> 'xpAwarded')::int = 50
                             and (select array_agg(e ->> 'slug' order by e ->> 'slug') from jsonb_array_elements(r -> 'achievements') e)
                                 = array['level-5', 'photo-challenge-all']
                      from (select public.complete_photo_challenge('0d2e1e37-39cb-4b01-b327-4eff3351f2a1') r) x),
  'third place: photo-challenge-all and level-5 reported');
select pg_temp.check((select current_xp = 600 and level = 6 and next_level_xp = 700 from public.profiles
                      where id = 'a0000000-0000-4000-8000-000000000001'),
  'XP 350 + 150 (all three) + 100 (level 5) = 600');
reset role;

select pg_temp.check((select count(*) = 1 from public.user_achievements ua join public.achievements a on a.id = ua.achievement_id
                      where ua.user_id = 'a0000000-0000-4000-8000-000000000001' and a.slug = 'level-5'),
  'level-5 granted once despite the nested XP update');

-- other users cannot see the traveler's completions
select pg_temp.login('a0000000-0000-4000-8000-000000000002');
set local role authenticated;
select pg_temp.check((select count(*) = 0 from public.photo_challenge_completions), 'others cannot read my completions');
reset role;

-- ---------------------------------------------------------------------------------------------
-- Reviews: traveler
-- ---------------------------------------------------------------------------------------------
select pg_temp.login('a0000000-0000-4000-8000-000000000001');
set local role authenticated;

select pg_temp.check((select count(*) = 1 from public.place_reviews_feed
                      where author_display_name = 'Demo Business' and rating = 5), 'signed-in users read reviews with the author');

insert into public.place_reviews (place_id, rating, text)
values ('7782cc42-6029-4891-99a4-ae9b14eebc34', 3, '  Crowded at noon.  ');
select pg_temp.check((select user_id = 'a0000000-0000-4000-8000-000000000001' and text = 'Crowded at noon.'
                      from public.place_reviews where rating = 3), 'review saved for the caller, text trimmed');
select pg_temp.check((select rating = 4 and review_count = 2 and popularity = 8 from public.places where slug = 'petra'),
  'Petra aggregate: (5 + 3) / 2 = 4, 2 reviews');
select pg_temp.check(pg_temp.has('a0000000-0000-4000-8000-000000000001', 'first-review'), 'first-review earned');
select pg_temp.check(pg_temp.xp('a0000000-0000-4000-8000-000000000001') = 650, 'first-review +50 XP');

select pg_temp.expect_error($$insert into public.place_reviews (place_id, rating) values ('7782cc42-6029-4891-99a4-ae9b14eebc34', 4)$$,
  '23505', 'one review per user and place');
select pg_temp.expect_error($$insert into public.place_reviews (place_id, rating) values ('ef8ae5dd-5374-43b6-b242-c1975885bc26', 0)$$,
  '23514', 'rating below 1 rejected');
select pg_temp.expect_error($$insert into public.place_reviews (place_id, rating) values ('ef8ae5dd-5374-43b6-b242-c1975885bc26', 6)$$,
  '23514', 'rating above 5 rejected');
select pg_temp.expect_error($$insert into public.place_reviews (place_id, rating, text)
                              values ('ef8ae5dd-5374-43b6-b242-c1975885bc26', 4, repeat('a', 501))$$,
  '23514', 'text over 500 characters rejected');
select pg_temp.expect_error($$insert into public.place_reviews (place_id, user_id, rating)
                              values ('ef8ae5dd-5374-43b6-b242-c1975885bc26', 'a0000000-0000-4000-8000-000000000002', 4)$$,
  '42501', 'user_id cannot be set by the client');
select pg_temp.expect_error($$update public.place_reviews set place_id = 'ef8ae5dd-5374-43b6-b242-c1975885bc26'
                              where user_id = 'a0000000-0000-4000-8000-000000000001'$$,
  '42501', 'the place of a review cannot change');
select pg_temp.expect_rows($$update public.place_reviews set rating = 5, text = 'Better at sunset.'
                             where user_id = 'a0000000-0000-4000-8000-000000000001'$$, 1, 'author edits their review');
select pg_temp.check((select rating = 5 and review_count = 2 from public.places where slug = 'petra'), 'aggregate follows the edit');
select pg_temp.expect_rows($$update public.place_reviews set rating = 1 where user_id = 'a0000000-0000-4000-8000-000000000002'$$,
  0, 'cannot edit another user review');
select pg_temp.expect_rows($$delete from public.place_reviews where user_id = 'a0000000-0000-4000-8000-000000000002'$$,
  0, 'cannot delete another user review');
select pg_temp.expect_rows($$update public.places set rating = 1 where slug = 'petra'$$, 0, 'travelers cannot write places.rating');

-- Review the two castles: review-all-places
insert into public.place_reviews (place_id, rating) values ('ef8ae5dd-5374-43b6-b242-c1975885bc26', 4);
select pg_temp.check(not pg_temp.has('a0000000-0000-4000-8000-000000000001', 'review-all-places'), 'two places are not all three');
insert into public.place_reviews (place_id, rating, text) values ('0d2e1e37-39cb-4b01-b327-4eff3351f2a1', 5, '');
select pg_temp.check(pg_temp.has('a0000000-0000-4000-8000-000000000001', 'review-all-places'), 'review-all-places earned');
select pg_temp.check(pg_temp.xp('a0000000-0000-4000-8000-000000000001') = 800, 'review-all-places +150 XP');
select pg_temp.check((select rating = 4 and review_count = 1 from public.places where slug = 'qusayr-amra'), 'castle aggregate');

-- Deleting a review recomputes the aggregate and keeps the achievements
select pg_temp.expect_rows($$delete from public.place_reviews where place_id = 'ef8ae5dd-5374-43b6-b242-c1975885bc26'$$,
  1, 'author deletes their review');
select pg_temp.check((select rating = 0 and review_count = 0 and popularity = 0 from public.places where slug = 'qusayr-amra'),
  'no reviews left: 0 / 0');
select pg_temp.check(pg_temp.has('a0000000-0000-4000-8000-000000000001', 'review-all-places')
                     and pg_temp.xp('a0000000-0000-4000-8000-000000000001') = 800, 'achievements and XP kept after a delete');
reset role;

-- ---------------------------------------------------------------------------------------------
-- Admin: places.rating is derived even for admins; admins may delete any review
-- ---------------------------------------------------------------------------------------------
select pg_temp.login('c0000000-0000-4000-8000-0000000000ad');
set local role authenticated;
update public.places set rating = 1, review_count = 999 where slug = 'petra';
select pg_temp.check((select rating = 5 and review_count = 2 from public.places where slug = 'petra'),
  'hand-written rating / review_count are replaced by the aggregate');
select pg_temp.expect_rows($$delete from public.place_reviews where user_id = 'a0000000-0000-4000-8000-000000000002'$$,
  1, 'admin deletes any review');
select pg_temp.check((select rating = 5 and review_count = 1 from public.places where slug = 'petra'), 'aggregate after admin delete');
reset role;

-- A new place starts at 0 / 0 whatever the insert says
insert into public.places (slug, name, latitude, longitude, city, category, opening_hours, rating, review_count)
select 'test-place', 'Test', 31, 36, 'Amman', 'historical', opening_hours, 4.9, 500 from public.places where slug = 'petra';
select pg_temp.check((select rating = 0 and review_count = 0 from public.places where slug = 'test-place'), 'new place: 0 / 0');

-- ---------------------------------------------------------------------------------------------
-- first-question (ai_chat_start writes the user turn), first-ar (granted by record_ar_view, tested below)
-- ---------------------------------------------------------------------------------------------
select pg_temp.check(not pg_temp.has('a0000000-0000-4000-8000-000000000002', 'first-question'), 'no first-question yet');
select public.ai_chat_start('a0000000-0000-4000-8000-000000000002', 'What is the Treasury?');
select pg_temp.check(pg_temp.has('a0000000-0000-4000-8000-000000000002', 'first-question'), 'first question grants first-question');
select pg_temp.check(pg_temp.xp('a0000000-0000-4000-8000-000000000002') = 100, 'business XP: first-review 50 + first-question 50');
select public.ai_chat_start('a0000000-0000-4000-8000-000000000002', 'And the Monastery?');
select pg_temp.check(pg_temp.xp('a0000000-0000-4000-8000-000000000002') = 100, 'second question pays nothing');

select pg_temp.check(not pg_temp.has('a0000000-0000-4000-8000-000000000001', 'first-ar'), 'first-ar is not granted automatically');
select pg_temp.check(private.grant_achievement_by_slug('a0000000-0000-4000-8000-000000000001', 'first-ar'), 'first-ar grantable by slug');
select pg_temp.check(not private.grant_achievement_by_slug('a0000000-0000-4000-8000-000000000001', 'first-ar'), 'grant by slug is idempotent');
select pg_temp.check(not private.grant_achievement_by_slug('a0000000-0000-4000-8000-000000000001', 'no-such-slug'), 'unknown slug grants nothing');

-- Clients cannot call the grant helpers
select pg_temp.login('a0000000-0000-4000-8000-000000000001');
set local role authenticated;
select pg_temp.expect_error($$select private.grant_achievement_by_slug('a0000000-0000-4000-8000-000000000001', 'level-5')$$,
  '42501', 'clients cannot grant achievements by slug');
reset role;

-- ---------------------------------------------------------------------------------------------
-- AR Explorer: record_ar_view grants first-ar once
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"role":"anon"}', true);
set local role anon;
select pg_temp.expect_error($$select public.record_ar_view('68b12c1a-98d0-43bc-b3de-f81bf53c0cca')$$,
  '42501', 'anon cannot call record_ar_view');
reset role;
select pg_temp.login('c0000000-0000-4000-8000-00000000000d');
set local role authenticated;
select pg_temp.check(public.record_ar_view('68b12c1a-98d0-43bc-b3de-f81bf53c0cca'), 'first AR view grants first-ar');
select pg_temp.check(not public.record_ar_view('be83aac6-69fb-40ee-bd5c-83ab0d3cfad2'), 'second AR view grants nothing');
select pg_temp.expect_error($$select public.record_ar_view(gen_random_uuid())$$, 'PT404', 'unknown experience is not found');
reset role;
select pg_temp.check((select count(*) = 1 from public.user_achievements ua join public.achievements a on a.id = ua.achievement_id
                      where ua.user_id = 'c0000000-0000-4000-8000-00000000000d' and a.slug = 'first-ar'), 'first-ar granted once');

-- ---------------------------------------------------------------------------------------------
-- Account deletion: completions and reviews cascade, aggregates follow
-- ---------------------------------------------------------------------------------------------
select pg_temp.login('c0000000-0000-4000-8000-00000000000d');
set local role authenticated;
insert into public.place_reviews (place_id, rating) values ('0d2e1e37-39cb-4b01-b327-4eff3351f2a1', 1);
select public.complete_photo_challenge('0d2e1e37-39cb-4b01-b327-4eff3351f2a1');
reset role;
select pg_temp.check((select rating = 3 and review_count = 2 from public.places where slug = 'qasr-kharana'), 'Kharana (5 + 1) / 2');
delete from auth.users where id = 'c0000000-0000-4000-8000-00000000000d';
select pg_temp.check(not exists (select 1 from public.place_reviews where user_id = 'c0000000-0000-4000-8000-00000000000d')
                     and not exists (select 1 from public.photo_challenge_completions where user_id = 'c0000000-0000-4000-8000-00000000000d'),
  'reviews and completions removed with the account');
select pg_temp.check((select rating = 5 and review_count = 1 from public.places where slug = 'qasr-kharana'), 'aggregate after account deletion');

-- Deleting a place removes its reviews and completions
delete from public.places where slug = 'qasr-kharana';
select pg_temp.check(not exists (select 1 from public.place_reviews where place_id = '0d2e1e37-39cb-4b01-b327-4eff3351f2a1')
                     and not exists (select 1 from public.photo_challenge_completions where place_id = '0d2e1e37-39cb-4b01-b327-4eff3351f2a1'),
  'reviews and completions removed with the place');

rollback;
\o
\echo gamification_test: OK
