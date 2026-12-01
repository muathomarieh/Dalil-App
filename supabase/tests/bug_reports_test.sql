-- Dalil bug reports: grants, RLS, validation and the daily limit. Plain SQL, rolled back.
--
-- Run after the shim, all migrations and seeds (ON_ERROR_STOP=1):
--   psql -v ON_ERROR_STOP=1 -d dalil_supabase_check -f supabase/tests/bug_reports_test.sql
-- Prints "bug_reports_test: OK" on success.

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

-- Fixtures: T = traveler (seed), B = business (seed), A = admin.
insert into auth.users (id, email, raw_user_meta_data) values
  ('c0000000-0000-4000-8000-0000000000ad', 'admin@test.dev', '{"displayName": "Admin"}');
update public.profiles set role = 'admin' where id = 'c0000000-0000-4000-8000-0000000000ad';

-- ---------------------------------------------------------------------------------------------
-- anon: nothing
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"role":"anon"}', true);
set local role anon;
select pg_temp.expect_error('select * from public.bug_reports', '42501', 'anon cannot read reports');
select pg_temp.expect_error(
  $$insert into public.bug_reports (category, title, description) values ('bug', 'Title', 'Long enough text')$$,
  '42501', 'anon cannot report');
reset role;

-- ---------------------------------------------------------------------------------------------
-- traveler: insert own, read own only
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;

insert into public.bug_reports (category, title, description, app_version, os_version, device_model)
values ('bug', '  Map freezes  ', '  The map freezes when I open Petra.  ', '1.0 (1)', 'iOS 26.5', 'iPhone18,1');
select pg_temp.check(
  (select user_id = 'a0000000-0000-4000-8000-000000000001' and title = 'Map freezes'
          and description = 'The map freezes when I open Petra.' and status = 'open'
   from public.bug_reports),
  'report saved for the caller, trimmed, status open');

select pg_temp.expect_error(
  $$insert into public.bug_reports (user_id, category, title, description)
    values ('a0000000-0000-4000-8000-000000000002', 'bug', 'Spoofed', 'Pretending to be someone else')$$,
  '42501', 'user_id cannot be set by the client');
select pg_temp.expect_error(
  $$insert into public.bug_reports (category, title, description, status) values ('bug', 'Title', 'Long enough text', 'resolved')$$,
  '42501', 'status cannot be set by the client');
select pg_temp.expect_error(
  $$update public.bug_reports set status = 'closed'$$, '42501', 'reporter cannot change status');
select pg_temp.expect_error(
  $$delete from public.bug_reports$$, '42501', 'reporter cannot delete');
select pg_temp.expect_error(
  $$insert into public.bug_reports (category, title, description) values ('spam', 'Title', 'Long enough text')$$,
  '23514', 'unknown category rejected');
select pg_temp.expect_error(
  $$insert into public.bug_reports (category, title, description) values ('bug', 'Hi', 'Long enough text')$$,
  '23514', 'title too short rejected');
select pg_temp.expect_error(
  $$insert into public.bug_reports (category, title, description) values ('bug', 'Title', 'short')$$,
  '23514', 'description too short rejected');

-- Daily limit: 10 per 24 h (1 already sent above).
insert into public.bug_reports (category, title, description)
select 'other', 'Report ' || g, 'Filler report number ' || g from generate_series(2, 10) g;
select pg_temp.expect_error(
  $$insert into public.bug_reports (category, title, description) values ('bug', 'Eleventh', 'One report too many today')$$,
  'PT429', '11th report in 24 h is rate limited');
reset role;

-- business sees none of the traveler's reports
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.check((select count(*) = 0 from public.bug_reports), 'other users cannot read my reports');
reset role;

-- admin reads everyone's
select set_config('request.jwt.claims', '{"sub":"c0000000-0000-4000-8000-0000000000ad","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.check((select count(*) = 10 from public.bug_reports), 'admin reads all reports');
reset role;

-- Deleting the account removes the reports
delete from auth.users where id = 'a0000000-0000-4000-8000-000000000001';
select pg_temp.check((select count(*) = 0 from public.bug_reports), 'reports removed with the account');

rollback;
\o
\echo bug_reports_test: OK
