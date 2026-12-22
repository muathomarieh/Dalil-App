-- Dalil core RLS / grants / business-rule tests. Plain SQL (pgTAP is not available locally):
-- every check raises on failure, everything runs in one transaction that is rolled back.
--
-- Run after the shim, all migrations and seeds (ON_ERROR_STOP=1):
--   psql -v ON_ERROR_STOP=1 -d dalil_core_check -f supabase/tests/core_rls_test.sql
-- Prints "core_rls_test: OK" on success.

\set QUIET on
\o /dev/null
begin;

-- ---------------------------------------------------------------------------------------------
-- Helpers (temp schema, gone at rollback)
-- ---------------------------------------------------------------------------------------------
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

create function pg_temp.expect_rows(stmt text, expected bigint, label text)
returns void language plpgsql as $$
declare n bigint;
begin
  execute stmt;
  get diagnostics n = row_count;
  if n <> expected then
    raise exception 'FAIL [%]: expected % row(s), got %', label, expected, n;
  end if;
end;
$$;

create function pg_temp.check(ok boolean, label text)
returns void language plpgsql as $$
begin
  if ok is distinct from true then raise exception 'FAIL [%]', label; end if;
end;
$$;


-- Fixtures (as superuser): T = traveler (seed), B = business (seed), S = fresh social user,
-- D = user that deletes their account, A = admin.
insert into auth.users (id, email, raw_user_meta_data) values
  ('c0000000-0000-4000-8000-00000000000a', 'social@test.dev', '{"full_name": "  Social Person  "}'),
  ('c0000000-0000-4000-8000-00000000000d', 'delete@test.dev', '{"displayName": "Deleter", "userType": "traveler"}'),
  ('c0000000-0000-4000-8000-0000000000ad', 'admin@test.dev',  '{"displayName": "Admin", "userType": "admin"}');
update public.profiles set role = 'admin' where id = 'c0000000-0000-4000-8000-0000000000ad';

-- Trigger-created profiles
select pg_temp.check(
  (select display_name = 'Social Person' and user_type = 'Traveler' and role = 'traveler' and user_type_chosen_at is null
   from public.profiles where id = 'c0000000-0000-4000-8000-00000000000a'),
  'social sign-up: profile from full_name, Traveler, type not chosen yet');
select pg_temp.check(
  (select user_type = 'Traveler' from public.profiles where id = 'c0000000-0000-4000-8000-0000000000ad'),
  'metadata userType=admin is ignored (defaults to Traveler)');
select pg_temp.check(
  (select count(*) = 1 from public.user_settings where user_id = 'c0000000-0000-4000-8000-00000000000a'),
  'user_settings row created on sign-up');

-- ---------------------------------------------------------------------------------------------
-- anon
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"role":"anon"}', true);
set local role anon;

select pg_temp.check((select count(*) = 3 from public.places), 'anon reads places');
select pg_temp.check((select count(*) = 3 from public.ar_experiences), 'anon reads AR experiences');
-- 12 from 20261120002000 (dead-sea swapped for desert-castles) + 9 from 20261204000100.
select pg_temp.check((select count(*) = 11 from public.achievements), 'anon reads achievements');
select pg_temp.check((select count(*) >= 1 from public.posts_feed), 'anon reads posts_feed');
select pg_temp.check((select bool_and(not liked_by_me) from public.posts_feed), 'anon likedByMe is false');
select pg_temp.check((select count(*) >= 1 from public.list_posts()), 'anon list_posts');
select pg_temp.check((select count(*) = 1 from public.search_places('pet')), 'search_places prefix pet -> Petra');
select pg_temp.check((select count(*) = 1 from public.search_places('البتر')), 'search_places Arabic prefix -> Petra (name_ar)');
select pg_temp.check((select count(*) = 1 from public.search_places('الملوك الستة')), 'search_places Arabic infix -> Qusayr Amra (description_ar)');
select pg_temp.check((select count(*) = 2 from public.search_places('أموي')), 'search_places Arabic prefix -> both Umayyad castles');
select pg_temp.check((select count(*) = 1 from public.search_places('وادي الخرانة')), 'search_places Arabic infix ignores diacritics in content');
select pg_temp.check((select count(*) = 1 from public.search_places('rose', 'historical')), 'search_places q + category');
select pg_temp.check((select count(*) = 3 from public.search_places('!!!')), 'search with no letters is ignored');
select pg_temp.check((select id = '7782cc42-6029-4891-99a4-ae9b14eebc34' from public.places order by popularity desc, id desc limit 1),
  'trending places by rating * review_count (seeded review of Petra)');
select pg_temp.check((select display_name = 'Demo Traveler' from public.profiles
                      where id = 'a0000000-0000-4000-8000-000000000001'), 'anon reads UserSummary columns');
select pg_temp.expect_error('select bio from public.profiles', '42501', 'anon cannot read profile bio');
select pg_temp.expect_error('select * from public.user_settings', '42501', 'anon cannot read settings');
select pg_temp.check((select count(*) = 0 from public.post_likes), 'anon sees no likes');
select pg_temp.expect_error('select * from public.user_achievements', '42501', 'anon cannot read user achievements');
select pg_temp.expect_error($$insert into public.posts (text, category) values ('x', 'personal')$$, '42501', 'anon cannot post');
select pg_temp.expect_error($$select public.like_post('b0000000-0000-4000-8000-000000000001')$$, '42501', 'anon cannot like');
select pg_temp.expect_error($$select public.list_posts(p_sort => 'hot')$$, '22023', 'unknown sort -> 400');
select pg_temp.expect_error($$select public.list_posts(p_category => 'nope')$$, '22023', 'unknown category -> 400');
select pg_temp.expect_error($$select public.search_places(p_category => 'nope')$$, '22023', 'unknown place category -> 400');
select pg_temp.expect_error($$select public.list_posts(p_cursor_created_at => now(), p_cursor_id => gen_random_uuid(), p_cursor_score => 1, p_window_end => now())$$,
  '22023', 'trending cursor used with newest -> 400');
select pg_temp.expect_error($$update public.places set name = 'x'$$, '42501', 'anon cannot update places');
select pg_temp.expect_error($$select private.award_xp('a0000000-0000-4000-8000-000000000001', 1000)$$, '42501', 'anon cannot award XP');

reset role;

-- ---------------------------------------------------------------------------------------------
-- owner: traveler T
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;

select pg_temp.check(private.current_user_role() = 'traveler', 'current_user_role traveler');
select pg_temp.check(not private.is_admin(), 'traveler is not admin');
select pg_temp.check((select current_xp = 200 and level = 2 and next_level_xp = 300 from public.profiles
                      where id = 'a0000000-0000-4000-8000-000000000001'), 'seed XP 200 -> level 2, next 300');
select pg_temp.check((select count(*) = 2 from public.user_achievements where user_id = 'a0000000-0000-4000-8000-000000000001'), 'GET /me/achievements returns own 2');

select pg_temp.expect_rows($$update public.profiles set display_name = '  New Name ', bio = 'Hi'
                             where id = 'a0000000-0000-4000-8000-000000000001'$$, 1, 'owner updates own profile');
select pg_temp.check((select display_name = 'New Name' from public.profiles where id = 'a0000000-0000-4000-8000-000000000001'),
  'display_name trimmed');
select pg_temp.expect_error($$update public.profiles set display_name = '   ' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '23514', 'empty display name rejected');
select pg_temp.expect_error($$update public.profiles set avatar_path = 'a0000000-0000-4000-8000-000000000002/x.jpg'
                              where id = 'a0000000-0000-4000-8000-000000000001'$$, '23514', 'avatar must be in own folder');
select pg_temp.expect_rows($$update public.profiles set avatar_path = 'a0000000-0000-4000-8000-000000000001/me.jpg'
                             where id = 'a0000000-0000-4000-8000-000000000001'$$, 1, 'own avatar path ok');
select pg_temp.expect_error($$update public.profiles set role = 'admin' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '42501', 'cannot change own role');
select pg_temp.expect_error($$update public.profiles set user_type = 'Business' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '42501', 'cannot change user_type directly');
select pg_temp.expect_error($$update public.profiles set current_xp = 99999 where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '42501', 'cannot change own XP');
select pg_temp.expect_error($$update public.profiles set stamps_collected = 50 where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '42501', 'cannot change own stats');
select pg_temp.expect_error($$select role from public.profiles$$, '42501', 'role column is not readable');
select pg_temp.expect_error($$insert into public.user_achievements (user_id, achievement_id)
                              select 'a0000000-0000-4000-8000-000000000001', id from public.achievements where slug = 'first-ar'$$,
  '42501', 'cannot self-grant achievements');
select pg_temp.expect_error($$select private.grant_achievement('a0000000-0000-4000-8000-000000000001', gen_random_uuid())$$,
  '42501', 'cannot call grant_achievement');
select pg_temp.expect_rows($$delete from public.user_achievements$$, 0, 'cannot delete own achievements');

select pg_temp.expect_rows($$update public.user_settings set language = 'ar', is_dark_theme = false$$, 1, 'owner updates own settings');
select pg_temp.expect_error($$update public.user_settings set user_id = gen_random_uuid()$$, '42501', 'cannot move settings row');
select pg_temp.check((select count(*) = 1 from public.user_settings), 'owner sees only own settings');

-- Posts
insert into public.posts (title, text, hashtags, category, place_id)
values ('  Hello  ', '  Wadi Rum nights  ', array['#WadiRum', ' wadirum ', '##Stars', '', 'stars'], 'adventure',
        '0d2e1e37-39cb-4b01-b327-4eff3351f2a1');
select pg_temp.check(
  (select title = 'Hello' and text = 'Wadi Rum nights' and hashtags = array['WadiRum', 'Stars']
          and author_id = 'a0000000-0000-4000-8000-000000000001' and likes_count = 0
   from public.posts where text = 'Wadi Rum nights'),
  'post normalised: trimmed, hashtags deduped without #, author defaulted');
select pg_temp.check((select place_name = 'Qasr Kharana' and author_display_name = 'New Name'
                      from public.posts_feed where text = 'Wadi Rum nights'), 'posts_feed joins author + place');
select pg_temp.check((select count(*) = 1 from public.list_posts(p_q => '#wadi')), 'post search by hashtag prefix');
select pg_temp.check((select count(*) = 1 from public.list_posts(p_q => 'rum nig')), 'post search every term must match');
select pg_temp.check((select count(*) = 0 from public.list_posts(p_q => 'rum zzz')), 'post search AND semantics');
select pg_temp.check((select count(*) = 1 from public.list_posts(p_category => 'adventure')), 'post category filter');
select pg_temp.expect_error($$insert into public.posts (author_id, text, category)
                              values ('a0000000-0000-4000-8000-000000000002', 'spoof', 'personal')$$,
  '42501', 'cannot post as someone else');
select pg_temp.expect_error($$insert into public.posts (text, category) values ('', 'personal')$$,
  '23514', 'text or image required');
select pg_temp.expect_error($$insert into public.posts (text, category, image_paths)
                              values ('', 'personal', array['a0000000-0000-4000-8000-000000000002/x.jpg'])$$,
  '23514', 'image paths must be own uploads');
select pg_temp.expect_error($$insert into public.posts (text, category, image_paths)
                              values ('x', 'personal', array['a0000000-0000-4000-8000-000000000001/1.jpg',
                                'a0000000-0000-4000-8000-000000000001/2.jpg', 'a0000000-0000-4000-8000-000000000001/3.jpg',
                                'a0000000-0000-4000-8000-000000000001/4.jpg', 'a0000000-0000-4000-8000-000000000001/5.jpg'])$$,
  '23514', 'max 4 images');
select pg_temp.expect_error($$insert into public.posts (text, category) values (repeat('a', 501), 'personal')$$,
  '23514', 'text <= 500');
select pg_temp.expect_error($$insert into public.posts (text, category, hashtags) values ('x', 'personal', array[repeat('a', 51)])$$,
  '23514', 'hashtag <= 50 chars');
select pg_temp.expect_error($$insert into public.posts (text, category) values ('x', 'bogus')$$,
  '23514', 'unknown post category -> check violation');
select pg_temp.expect_error($$update public.posts set likes_count = 1000 where author_id = 'a0000000-0000-4000-8000-000000000001'$$,
  '42501', 'cannot write likes_count');
select pg_temp.expect_error($$update public.posts set image_paths = '{}' where author_id = 'a0000000-0000-4000-8000-000000000001'$$,
  '42501', 'imageURLs not editable (API.md PATCH)');
select pg_temp.expect_rows($$update public.posts set text = 'Edited' where id = 'b0000000-0000-4000-8000-000000000001'$$,
  1, 'author edits own post');

-- Likes: idempotent, counted by trigger
select pg_temp.check((select likes_count = 1 and liked_by_me from public.like_post('b0000000-0000-4000-8000-000000000001')), 'like -> 1');
select pg_temp.check((select likes_count = 1 and liked_by_me from public.like_post('b0000000-0000-4000-8000-000000000001')), 'like again -> still 1');
select pg_temp.check((select liked_by_me from public.posts_feed where id = 'b0000000-0000-4000-8000-000000000001'), 'likedByMe true');
select pg_temp.expect_error($$select public.like_post(gen_random_uuid())$$, 'P0002', 'like unknown post -> 404');
select pg_temp.expect_error($$insert into public.post_likes (user_id, post_id)
                              values ('a0000000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000001')$$,
  '42501', 'cannot like on behalf of another user');

-- Trending: the liked seed post ranks above the newer, unliked post
select pg_temp.check((select id = 'b0000000-0000-4000-8000-000000000001' and trending_score = 1
                      from public.list_posts(p_sort => 'trending', p_limit => 1)), 'trending orders by likes in window');
select pg_temp.check(
  (select count(*) = 1 from public.list_posts(p_sort => 'trending', p_limit => 1,
     p_cursor_score => 1, p_cursor_created_at => (select created_at from public.posts where id = 'b0000000-0000-4000-8000-000000000001'),
     p_cursor_id => 'b0000000-0000-4000-8000-000000000001', p_window_end => now())),
  'trending keyset second page');
select pg_temp.check(
  (select count(*) = 1 from public.list_posts(p_limit => 1,
     p_cursor_created_at => (select max(created_at) from public.posts), p_cursor_id => 'ffffffff-ffff-4fff-bfff-ffffffffffff')),
  'newest keyset second page');

select pg_temp.expect_error($$insert into public.places (slug, name, latitude, longitude, city, category, opening_hours)
                              values ('x', 'X', 0, 0, 'X', 'food', '{}')$$, '42501', 'traveler cannot create places');
select pg_temp.expect_rows($$delete from public.achievements$$, 0, 'traveler cannot delete achievements');

-- set_user_type is ignored once chosen
select pg_temp.check(public.set_user_type('Business') = 'Traveler', 'set_user_type ignored for existing choice');

-- Storage: own folder only
select pg_temp.expect_rows($$insert into storage.objects (bucket_id, name, owner)
                             values ('avatars', 'a0000000-0000-4000-8000-000000000001/me.jpg', 'a0000000-0000-4000-8000-000000000001')$$,
  1, 'upload to own avatar folder');
select pg_temp.expect_error($$insert into storage.objects (bucket_id, name)
                              values ('avatars', 'a0000000-0000-4000-8000-000000000002/evil.jpg')$$, '42501', 'cannot upload into another user folder');
select pg_temp.expect_error($$insert into storage.objects (bucket_id, name)
                              values ('place-images', 'a0000000-0000-4000-8000-000000000001/x.jpg')$$, '42501', 'traveler cannot upload place images');
select pg_temp.expect_error($$insert into storage.objects (bucket_id, name)
                              values ('place-audio', 'a0000000-0000-4000-8000-000000000001/x.mp3')$$, '42501', 'traveler cannot upload place audio');
select pg_temp.check((select count(*) = 1 from storage.objects where bucket_id = 'avatars'), 'owner lists own avatar');
select pg_temp.expect_rows($$update storage.objects set metadata = '{}' where bucket_id = 'avatars'$$, 1, 'owner updates own object');
select pg_temp.expect_error($$update storage.objects set name = 'a0000000-0000-4000-8000-000000000002/moved.jpg' where bucket_id = 'avatars'$$,
  '42501', 'cannot move an object into another user folder');
select pg_temp.expect_error($$insert into storage.objects (bucket_id, name)
                              values ('unknown-bucket', 'a0000000-0000-4000-8000-000000000001/x.jpg')$$, '42501', 'no policy for other buckets');

reset role;

-- ---------------------------------------------------------------------------------------------
-- non-owner: business B
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
set local role authenticated;

select pg_temp.check(private.current_user_role() = 'business', 'current_user_role business');
select pg_temp.expect_rows($$update public.profiles set bio = 'hacked' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  0, 'cannot update another profile');
select pg_temp.expect_rows($$update public.posts set text = 'hacked' where id = 'b0000000-0000-4000-8000-000000000001'$$,
  0, 'cannot update another user post');
select pg_temp.expect_rows($$delete from public.posts where id = 'b0000000-0000-4000-8000-000000000001'$$,
  0, 'cannot delete another user post');
select pg_temp.expect_rows($$update public.user_settings set language = 'fr' where user_id = 'a0000000-0000-4000-8000-000000000001'$$,
  0, 'cannot update another user settings');
select pg_temp.check((select count(*) = 0 from public.user_settings where user_id = 'a0000000-0000-4000-8000-000000000001'),
  'cannot read another user settings');
select pg_temp.check((select count(*) >= 1 from public.user_achievements where user_id = 'a0000000-0000-4000-8000-000000000001'),
  'reads another user achievements (public profiles)');
select pg_temp.check((select count(*) = 0 from public.post_likes), 'cannot see who liked');
select pg_temp.check((select not liked_by_me and likes_count = 1 from public.posts_feed
                      where id = 'b0000000-0000-4000-8000-000000000001'), 'likedByMe is per caller');
select pg_temp.expect_rows($$delete from public.post_likes where user_id = 'a0000000-0000-4000-8000-000000000001'$$,
  0, 'cannot remove another user like');
select pg_temp.check((select likes_count = 1 and not liked_by_me from public.unlike_post('b0000000-0000-4000-8000-000000000001')),
  'unlike without a like is a no-op');
select pg_temp.check((select likes_count = 1 from public.posts where id = 'b0000000-0000-4000-8000-000000000001'),
  'non-liker unlike does not change count');
select pg_temp.check((select bio = 'Hi' from public.profiles where id = 'a0000000-0000-4000-8000-000000000001'),
  'authenticated reads other profile (summary + bio)');
select pg_temp.expect_rows($$delete from storage.objects where name like 'a0000000-0000-4000-8000-000000000001/%'$$,
  0, 'cannot delete another user files');

reset role;

-- ---------------------------------------------------------------------------------------------
-- owner unlikes; fresh social user picks Business once; admin writes places; account deletion
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.check((select likes_count = 0 and not liked_by_me from public.unlike_post('b0000000-0000-4000-8000-000000000001')), 'unlike -> 0');
select pg_temp.check((select likes_count = 0 from public.unlike_post('b0000000-0000-4000-8000-000000000001')), 'unlike again -> 0');
reset role;

select set_config('request.jwt.claims', '{"sub":"c0000000-0000-4000-8000-00000000000a","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.check(public.set_user_type('business') = 'Business', 'social user chooses Business');
select pg_temp.check(private.current_user_role() = 'business', 'role follows chosen type');
select pg_temp.check(public.set_user_type('Traveler') = 'Business', 'second choice ignored');
select pg_temp.expect_error($$select public.set_user_type('admin')$$, '23514', 'cannot choose admin');
reset role;

select set_config('request.jwt.claims', '{"sub":"c0000000-0000-4000-8000-0000000000ad","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.check(private.is_admin(), 'admin helper');
select pg_temp.expect_rows($$insert into public.places (slug, name, latitude, longitude, city, category, opening_hours)
                             values ('wadi-rum', 'Wadi Rum', 29.5765, 35.4195, 'Wadi Rum', 'natural',
                                     '{"monday":{"isOpen":true},"tuesday":{"isOpen":true},"wednesday":{"isOpen":true},
                                       "thursday":{"isOpen":true},"friday":{"isOpen":true},"saturday":{"isOpen":true},
                                       "sunday":{"isOpen":true}}')$$, 1, 'admin creates a place');
select pg_temp.expect_error($$insert into public.places (slug, name, latitude, longitude, city, category, opening_hours)
                              values ('bad', 'Bad', 91, 0, 'X', 'food', '{}')$$, '23514', 'latitude range checked');
insert into public.places (slug, name, subtitle, latitude, longitude, city, category, opening_hours)
select 'petra-ar', 'البتراء', 'المدينة الوردية', 30.3285, 35.4444, 'البتراء', 'historical', opening_hours
from public.places where slug = 'petra';
select pg_temp.check((select count(*) = 2 from public.search_places('بتراء')), 'arabic infix match (attached ال): name + seeded name_ar');
select pg_temp.check((select count(*) = 2 from public.search_places('المدينة الوردية')), 'arabic phrase match: subtitle + seeded subtitle_ar');
select pg_temp.expect_rows($$update public.places set narration_url_ar = 'https://example.com/a.mp3' where slug = 'petra'$$,
  1, 'admin sets a narration URL');
select pg_temp.expect_error($$update public.places set narration_url_en = 'petra/narration.en.mp3' where slug = 'petra'$$,
  '23514', 'narration URL must be absolute');
select pg_temp.expect_rows($$insert into storage.objects (bucket_id, name) values ('place-audio', 'petra/narration.en.mp3')$$,
  1, 'admin uploads place audio');
reset role;

-- XP via grant (server-side path) and revoke
select pg_temp.check(private.grant_achievement('c0000000-0000-4000-8000-00000000000d',
                       (select id from public.achievements where slug = 'level-5')), 'grant_achievement inserts');
select pg_temp.check(not private.grant_achievement('c0000000-0000-4000-8000-00000000000d',
                       (select id from public.achievements where slug = 'level-5')), 'grant_achievement idempotent');
select pg_temp.check((select current_xp = 100 and level = 1 and next_level_xp = 200 from public.profiles
                      where id = 'c0000000-0000-4000-8000-00000000000d'), 'XP credited once');

select set_config('request.jwt.claims', '{"sub":"c0000000-0000-4000-8000-00000000000d","role":"authenticated"}', true);
set local role authenticated;
insert into public.posts (text, category) values ('bye', 'personal');
select public.like_post('b0000000-0000-4000-8000-000000000001');
-- DELETE /me goes through the delete-account Edge Function; the old RPC was dropped (20261120003000).
reset role;
select pg_temp.check(to_regprocedure('public.delete_my_account()') is null, 'delete_my_account RPC is gone');
-- What the function's auth.admin.deleteUser does: GoTrue deletes the auth.users row.
delete from auth.users where id = 'c0000000-0000-4000-8000-00000000000d';

select pg_temp.check(not exists (select 1 from auth.users where id = 'c0000000-0000-4000-8000-00000000000d'), 'auth user deleted');
select pg_temp.check(not exists (select 1 from public.profiles where id = 'c0000000-0000-4000-8000-00000000000d'), 'profile cascaded');
select pg_temp.check(not exists (select 1 from public.posts where text = 'bye'), 'posts cascaded');
select pg_temp.check((select likes_count = 0 from public.posts where id = 'b0000000-0000-4000-8000-000000000001'),
  'likes of deleted user removed and counter decremented');

-- Structural checks: RLS on every public table, FK columns indexed, search_path on every function
select pg_temp.check(not exists (
  select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and c.relkind in ('r', 'p') and not c.relrowsecurity
), 'every public table has RLS enabled');

select pg_temp.check(not exists (
  select 1
  from pg_constraint fk
  join pg_namespace n on n.oid = fk.connamespace
  where fk.contype = 'f' and n.nspname = 'public'
    and not exists (
      select 1 from pg_index i
      where i.indrelid = fk.conrelid
        and (i.indkey::int2[])[0:cardinality(fk.conkey) - 1] @> fk.conkey
        and (i.indkey::int2[])[0:cardinality(fk.conkey) - 1] <@ fk.conkey
    )
), 'every public FK has a leading-column index');

select pg_temp.check(not exists (
  select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname in ('public', 'private')
    and p.prokind = 'f'
    and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c where c like 'search_path=%')
), 'every public/private function sets search_path');

-- Review checks (20261120003000-3030).
-- No function in public / private is executable by PUBLIC; anon may execute only this allowlist.
select pg_temp.check(not exists (
  select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace,
       aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
  where n.nspname in ('public', 'private') and a.grantee = 0 and a.privilege_type = 'EXECUTE'
), 'no public/private function is executable by PUBLIC');
select pg_temp.check((
  select coalesce(array_agg(p.oid::regprocedure::text order by p.oid::regprocedure::text), '{}')
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname in ('public', 'private') and has_function_privilege('anon', p.oid, 'execute')
) = array[
  'is_owned(products)', 'list_posts(text,uuid,uuid,text,text,integer,timestamp with time zone,uuid,integer,timestamp with time zone)',
  'private.array_text(text[])', 'private.current_user_role()', 'private.is_admin()',
  'private.post_likes_in_window(uuid,timestamp with time zone,timestamp with time zone)',
  'private.prefix_tsquery(text)', 'private.raise_api(text,text)', 'private.search_phrase(text)',
  'private.search_terms(text)', 'product_count(seller_profiles)',
  'search_places(text,text,integer,timestamp with time zone,uuid)', 'store_config()'
]::text[], 'anon executes only the allowlisted functions');
select pg_temp.check(not has_function_privilege('authenticated', 'private.slice_transition_allowed(text,text)', 'execute')
                     and not has_function_privilege('authenticated', 'private.order_transition_allowed(text,text)', 'execute'),
  'transition helpers are not executable by clients');
-- At most one permissive policy per (table, role, command) in public and storage.
select pg_temp.check(not exists (
  select 1 from pg_policies, unnest(roles) r
  where permissive = 'PERMISSIVE' and schemaname in ('public', 'storage')
  group by schemaname, tablename, r, cmd having count(*) > 1
), 'one permissive policy per table, role and command');
-- No btree index is a leading prefix of another (unique constraints excepted).
select pg_temp.check(not exists (
  select 1 from pg_index a join pg_index b on a.indrelid = b.indrelid and a.indexrelid <> b.indexrelid
  join pg_class ca on ca.oid = a.indexrelid join pg_class cb on cb.oid = b.indexrelid
  join pg_namespace n on n.oid = ca.relnamespace
  where n.nspname in ('public', 'private') and not a.indisunique
    and ca.relam = (select oid from pg_am where amname = 'btree') and cb.relam = ca.relam
    and a.indpred is null and b.indpred is null and a.indexprs is null and b.indexprs is null
    and cardinality(a.indkey::int2[]) <= cardinality(b.indkey::int2[])
    and (b.indkey::int2[])[0:cardinality(a.indkey::int2[]) - 1] = a.indkey::int2[]
    and (b.indoption::int2[])[0:cardinality(a.indkey::int2[]) - 1] = a.indoption::int2[]
), 'no redundant btree index');
select pg_temp.check(to_regclass('public.products_city_idx') is null and to_regclass('public.products_city_trgm_idx') is not null
                     and to_regclass('public.places_lat_lng_idx') is null and to_regclass('public.products_active_rating_idx') is null,
  'unused indexes replaced / dropped');

rollback;
\o
\echo core_rls_test: OK
