-- Dalil AI listening (Apple Watch): the daily transcription allowance (ai_transcribe_start).
-- Plain SQL, rolled back.
--
-- Run after the shim, all migrations and seeds (ON_ERROR_STOP=1):
--   psql -v ON_ERROR_STOP=1 -d dalil_check -f supabase/tests/ai_transcribe_test.sql
-- Prints "ai_transcribe_test: OK" on success.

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

create function pg_temp.today_row(p_user uuid)
returns public.ai_usage language sql as $$
  select u.* from public.ai_usage u
  where u.user_id = p_user and u.day = (now() at time zone 'Asia/Amman')::date
$$;

do $$
declare
  v_user uuid := (select p.id from public.profiles p order by p.created_at limit 1);
begin
  perform pg_temp.check(v_user is not null, 'a seeded profile exists');
  delete from public.ai_usage where user_id = v_user;

  -- Counting: two questions inside a 20-second allowance.
  perform public.ai_transcribe_start(v_user, 12, 20);
  perform public.ai_transcribe_start(v_user, 8, 20);
  perform pg_temp.check((pg_temp.today_row(v_user)).transcribe_seconds = 20, 'seconds add up to the allowance');

  -- Over the allowance: refused, nothing counted.
  perform pg_temp.expect_error(format('select public.ai_transcribe_start(%L, 1, 20)', v_user), 'PT429', 'cap reached');
  perform pg_temp.check((pg_temp.today_row(v_user)).transcribe_seconds = 20, 'refused audio is not counted');

  -- A question bigger than the whole allowance on a fresh day row is refused too.
  delete from public.ai_usage where user_id = v_user;
  perform pg_temp.expect_error(format('select public.ai_transcribe_start(%L, 30, 20)', v_user), 'PT429', 'question over the allowance');
  perform pg_temp.check(pg_temp.today_row(v_user) is null, 'no row left behind');

  -- Validation and auth.
  perform pg_temp.expect_error(format('select public.ai_transcribe_start(%L, 0)', v_user), 'PT422', 'no audio');
  perform pg_temp.expect_error(format('select public.ai_transcribe_start(%L, 61)', v_user), 'PT422', 'too long');
  perform pg_temp.expect_error('select public.ai_transcribe_start(null, 5)', 'PT401', 'no user');

  -- The chat and voice counters are untouched.
  perform public.ai_transcribe_start(v_user, 5);
  perform pg_temp.check((pg_temp.today_row(v_user)).requests = 0, 'chat requests untouched');
  perform pg_temp.check((pg_temp.today_row(v_user)).voice_chars = 0, 'voice chars untouched');
end;
$$;

-- Clients can't call the service-only function.
set local role authenticated;
select pg_temp.expect_error('select public.ai_transcribe_start(gen_random_uuid(), 5)', '42501', 'authenticated cannot start');
reset role;

rollback;
\o
\echo ai_transcribe_test: OK
