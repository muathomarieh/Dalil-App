-- AI listening for Apple Watch (docs/AI_PLAN.md §12): watchOS has no Speech framework, so the watch
-- records the question and the `ai-transcribe` Edge Function turns it into text with OpenAI. Billed
-- per minute of audio, so it gets its own daily allowance next to the chat and voice caps.
--
-- ai_usage.transcribe_seconds  seconds of audio transcribed today (counted before any OpenAI call)
-- ai_transcribe_start()        counts them, PT429 rate_limited when the day's allowance is used up
--
-- Service-role only, like ai_voice_start. Idempotent.

begin;

alter table public.ai_usage
  add column if not exists transcribe_seconds integer not null default 0
    constraint ai_usage_transcribe_seconds_check check (transcribe_seconds >= 0);

comment on column public.ai_usage.transcribe_seconds is 'Seconds of recorded questions transcribed today (ai-transcribe); capped in ai_transcribe_start().';

-- Counts `p_seconds` (rounded up by the caller) against today's allowance (Asia/Amman).
create or replace function public.ai_transcribe_start(
  p_user_id uuid,
  p_seconds integer,
  p_daily_seconds integer default 600
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_day date := (pg_catalog.now() at time zone 'Asia/Amman')::date;
  v_counted integer;
begin
  if p_user_id is null then
    raise exception 'Sign in first.' using errcode = 'PT401', hint = 'unauthorized';
  end if;
  if coalesce(p_seconds, 0) not between 1 and 60 then
    raise exception 'Ask in under 30 seconds.' using errcode = 'PT422', hint = 'validation_failed';
  end if;

  insert into public.ai_usage as u (user_id, day, transcribe_seconds)
  values (p_user_id, v_day, p_seconds)
  on conflict (user_id, day) do update
    set transcribe_seconds = u.transcribe_seconds + excluded.transcribe_seconds, updated_at = pg_catalog.now()
    where u.transcribe_seconds + excluded.transcribe_seconds <= p_daily_seconds
  returning u.transcribe_seconds into v_counted;

  if v_counted is null or v_counted > p_daily_seconds then
    raise exception 'The guide has listened a lot today. Come back tomorrow!'
      using errcode = 'PT429', hint = 'rate_limited';
  end if;
end;
$$;

revoke execute on function public.ai_transcribe_start(uuid, integer, integer) from public, anon, authenticated;
grant execute on function public.ai_transcribe_start(uuid, integer, integer) to service_role;

commit;
