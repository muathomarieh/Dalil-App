-- Post comments: RLS, grants, normalisation, comments_count and the feeds. Plain SQL: every check
-- raises on failure, everything runs in one transaction that is rolled back.
--
-- Run after the shim, all migrations and seeds (ON_ERROR_STOP=1):
--   psql -v ON_ERROR_STOP=1 -d dalil_core_check -f supabase/tests/post_comments_test.sql
-- Prints "post_comments_test: OK" on success.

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

-- Seed: T = traveler a…001 wrote post P b…001; B = business a…002; X = a third user; A = admin.
insert into auth.users (id, email, raw_user_meta_data) values
  ('c0000000-0000-4000-8000-0000000000c1', 'third@test.dev', '{"displayName": "Third", "userType": "traveler"}'),
  ('c0000000-0000-4000-8000-0000000000c2', 'admin2@test.dev', '{"displayName": "Admin", "userType": "traveler"}');
update public.profiles set role = 'admin' where id = 'c0000000-0000-4000-8000-0000000000c2';
grant all on function pg_temp.expect_error(text, text, text), pg_temp.expect_rows(text, bigint, text),
  pg_temp.check(boolean, text) to anon, authenticated;

select pg_temp.check((select comments_count = 0 from public.posts where id = 'b0000000-0000-4000-8000-000000000001'),
  'posts start with comments_count 0');

-- ---------------------------------------------------------------------------------------------
-- B comments on T's post
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
set local role authenticated;

insert into public.post_comments (post_id, text) values ('b0000000-0000-4000-8000-000000000001', '  Beautiful shot!  ');
select pg_temp.check(
  (select text = 'Beautiful shot!' and author_id = 'a0000000-0000-4000-8000-000000000002'
   from public.post_comments where post_id = 'b0000000-0000-4000-8000-000000000001'),
  'comment trimmed, author defaulted to the caller');
insert into public.post_comments (post_id, text) values ('b0000000-0000-4000-8000-000000000001', 'Second one');

select pg_temp.expect_error($$insert into public.post_comments (post_id, text) values ('b0000000-0000-4000-8000-000000000001', '   ')$$,
  '23514', 'empty comment rejected');
select pg_temp.expect_error($$insert into public.post_comments (post_id, text) values ('b0000000-0000-4000-8000-000000000001', repeat('x', 501))$$,
  '23514', 'comment longer than 500 rejected');
select pg_temp.expect_error($$insert into public.post_comments (post_id, author_id, text)
                              values ('b0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 'as T')$$,
  '42501', 'cannot comment as someone else');
select pg_temp.expect_error($$insert into public.post_comments (post_id, text) values (gen_random_uuid(), 'nowhere')$$,
  '23503', 'comment on a missing post rejected');
select pg_temp.expect_error($$update public.post_comments set text = 'edited'$$, '42501', 'comments are not editable');
select pg_temp.expect_error($$update public.posts set comments_count = 99$$, '42501', 'comments_count not writable');

select pg_temp.check(
  (select comments_count = 2 from public.posts_feed where id = 'b0000000-0000-4000-8000-000000000001'),
  'posts_feed.comments_count counts the comments');
select pg_temp.check(
  (select comments_count = 2 from public.list_posts() where id = 'b0000000-0000-4000-8000-000000000001'),
  'list_posts (newest) returns comments_count');
select pg_temp.check(
  (select comments_count = 2 from public.list_posts(p_sort => 'trending') where id = 'b0000000-0000-4000-8000-000000000001'),
  'list_posts (trending) returns comments_count');
select pg_temp.check(
  -- Both rows share this transaction's now(), so compare as a set.
  (select array_agg(text order by text) = array['Beautiful shot!', 'Second one']
          and bool_and(author_display_name is not null and author_level >= 1)
   from public.post_comments_feed where post_id = 'b0000000-0000-4000-8000-000000000001'),
  'post_comments_feed joins the author');

reset role;

-- ---------------------------------------------------------------------------------------------
-- anon reads, cannot write
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"role":"anon"}', true);
set local role anon;
select pg_temp.check((select count(*) = 2 from public.post_comments_feed), 'anon reads comments');
select pg_temp.expect_error($$insert into public.post_comments (post_id, text) values ('b0000000-0000-4000-8000-000000000001', 'hi')$$,
  '42501', 'anon cannot comment');
select pg_temp.expect_error($$delete from public.post_comments$$, '42501', 'anon cannot delete');
reset role;

-- ---------------------------------------------------------------------------------------------
-- X (neither comment author nor post author) cannot delete; the post author T and the admin can
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub":"c0000000-0000-4000-8000-0000000000c1","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.expect_rows($$delete from public.post_comments$$, 0, 'a third user cannot delete others'' comments');
insert into public.post_comments (post_id, text) values ('b0000000-0000-4000-8000-000000000001', 'From X');
select pg_temp.expect_rows($$delete from public.post_comments where text = 'From X'$$, 1, 'author deletes own comment');
reset role;

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.expect_rows($$delete from public.post_comments where text = 'Second one'$$, 1, 'post author deletes a comment on their post');
reset role;

select pg_temp.check((select comments_count = 1 from public.posts where id = 'b0000000-0000-4000-8000-000000000001'),
  'comments_count follows deletes');

select set_config('request.jwt.claims', '{"sub":"c0000000-0000-4000-8000-0000000000c2","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.expect_rows($$delete from public.post_comments where text = 'Beautiful shot!'$$, 1, 'admin deletes any comment');
reset role;

select pg_temp.check((select comments_count = 0 from public.posts where id = 'b0000000-0000-4000-8000-000000000001'),
  'comments_count back to 0');

-- ---------------------------------------------------------------------------------------------
-- Cascades: deleting the commenter's account or the post removes the comments
-- ---------------------------------------------------------------------------------------------
insert into public.post_comments (post_id, author_id, text) values
  ('b0000000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-0000000000c1', 'cascade me');
select pg_temp.check((select comments_count = 1 from public.posts where id = 'b0000000-0000-4000-8000-000000000001'),
  'service insert counted');
delete from auth.users where id = 'c0000000-0000-4000-8000-0000000000c1';
select pg_temp.check((select count(*) = 0 from public.post_comments where text = 'cascade me')
                     and (select comments_count = 0 from public.posts where id = 'b0000000-0000-4000-8000-000000000001'),
  'account deletion removes the comments and the count');

insert into public.post_comments (post_id, author_id, text) values
  ('b0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000002', 'goes with the post');
delete from public.posts where id = 'b0000000-0000-4000-8000-000000000001';
select pg_temp.check((select count(*) = 0 from public.post_comments where text = 'goes with the post'),
  'post deletion removes its comments');

rollback;
\o
\echo post_comments_test: OK
