-- AI voice (docs/AI_PLAN.md §11): the oryx speaks the guide's replies through the `ai-voice` Edge
-- Function (OpenAI Realtime, text in, audio out). Speech is billed per audio token, so it gets its
-- own daily cap next to the chat's request cap.
--
-- ai_usage.voice_chars          characters sent to speech today (counted before any OpenAI call)
-- ai_usage.voice_output_tokens  audio tokens OpenAI reported for them
-- ai_voice_start()  counts the characters, PT429 rate_limited when the day's allowance is used up
-- ai_voice_finish() adds the audio tokens once the speech is done
--
-- Both are service-role only, like ai_chat_start / ai_chat_finish. Idempotent.

begin;

alter table public.ai_usage
  add column if not exists voice_chars integer not null default 0
    constraint ai_usage_voice_chars_check check (voice_chars >= 0),
  add column if not exists voice_output_tokens bigint not null default 0
    constraint ai_usage_voice_output_tokens_check check (voice_output_tokens >= 0);

comment on column public.ai_usage.voice_chars is 'Characters the oryx spoke today (ai-voice); capped in ai_voice_start().';
comment on column public.ai_usage.voice_output_tokens is 'Audio output tokens OpenAI billed for today''s speech.';

-- Counts `p_chars` against today's allowance (Asia/Amman) before the speech is made.
create or replace function public.ai_voice_start(
  p_user_id uuid,
  p_chars integer,
  p_daily_chars integer default 8000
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
  if coalesce(p_chars, 0) not between 1 and 1000 then
    raise exception 'Speak up to 1000 characters at a time.' using errcode = 'PT422', hint = 'validation_failed';
  end if;

  insert into public.ai_usage as u (user_id, day, voice_chars)
  values (p_user_id, v_day, p_chars)
  on conflict (user_id, day) do update
    set voice_chars = u.voice_chars + excluded.voice_chars, updated_at = pg_catalog.now()
    where u.voice_chars + excluded.voice_chars <= p_daily_chars
  returning u.voice_chars into v_counted;

  if v_counted is null or v_counted > p_daily_chars then
    raise exception 'The guide''s voice is resting for today. You can still read the answers.'
      using errcode = 'PT429', hint = 'rate_limited';
  end if;
end;
$$;

revoke execute on function public.ai_voice_start(uuid, integer, integer) from public, anon, authenticated;
grant execute on function public.ai_voice_start(uuid, integer, integer) to service_role;

-- Adds the audio tokens of one finished speech to the day it ended on.
create or replace function public.ai_voice_finish(p_user_id uuid, p_output_tokens integer default 0)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.ai_usage as u (user_id, day, voice_output_tokens)
  values (p_user_id, (pg_catalog.now() at time zone 'Asia/Amman')::date, greatest(coalesce(p_output_tokens, 0), 0))
  on conflict (user_id, day) do update
    set voice_output_tokens = u.voice_output_tokens + excluded.voice_output_tokens,
        updated_at = pg_catalog.now();
end;
$$;

revoke execute on function public.ai_voice_finish(uuid, integer) from public, anon, authenticated;
grant execute on function public.ai_voice_finish(uuid, integer) to service_role;

commit;
