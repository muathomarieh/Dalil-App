-- Dalil AI chat (docs/AI_PLAN.md): the RAG knowledge base and the chat history / daily cap.
--
-- knowledge_chunks  place guides (content/places/<slug>/<lang>.md) and place rows, chunked and embedded
--                   with OpenAI text-embedding-3-small (1536 dimensions) by tools/rag/ingest.py.
--                   Server only: no client grants. The `ai-chat` Edge Function searches it through
--                   match_knowledge_chunks() with the service role.
-- ai_conversations  one chat thread per user (owner reads / deletes).
-- ai_messages       the turns of a thread (owner reads). Written only by the Edge Function.
-- ai_usage          per-user, per-day request and token counts. ai_chat_start() enforces the daily cap
--                   (PT429, hint rate_limited) before any OpenAI call is made.

begin;

create extension if not exists vector with schema extensions;

-- ---------------------------------------------------------------------------------------------
-- Knowledge base
-- ---------------------------------------------------------------------------------------------
create table if not exists public.knowledge_chunks (
  id             uuid primary key default gen_random_uuid(),
  -- Null for general knowledge that is not about one place.
  place_id       uuid references public.places (id) on delete cascade,
  lang           text not null constraint knowledge_chunks_lang_check check (lang in ('en', 'ar')),
  -- Where the text came from: `content/places/petra/en.md` or `places:petra` (the place row).
  source         text not null constraint knowledge_chunks_source_check check (char_length(source) between 1 and 300),
  heading        text not null default '' constraint knowledge_chunks_heading_check check (char_length(heading) <= 300),
  chunk_index    integer not null default 0 constraint knowledge_chunks_chunk_index_check check (chunk_index >= 0),
  content        text not null constraint knowledge_chunks_content_check check (char_length(content) between 1 and 12000),
  token_count    integer not null constraint knowledge_chunks_token_count_check check (token_count > 0),
  -- sha256 (hex) of the embedded text plus the embedding model: unchanged chunks are never re-embedded.
  content_hash   text not null constraint knowledge_chunks_content_hash_key unique
                   constraint knowledge_chunks_content_hash_check check (content_hash ~ '^[0-9a-f]{64}$'),
  embedding_model text not null,
  embedding      extensions.vector(1536) not null,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

comment on table public.knowledge_chunks is 'AI chat knowledge base (RAG). Service role only; filled by tools/rag/ingest.py.';

-- Cosine distance, matching the `<=>` used by match_knowledge_chunks. HNSW needs no training data,
-- so it works from the first row (ivfflat would need a rebuild once the table is filled).
create index if not exists knowledge_chunks_embedding_hnsw_idx
  on public.knowledge_chunks using hnsw (embedding extensions.vector_cosine_ops);
create index if not exists knowledge_chunks_place_lang_idx on public.knowledge_chunks (place_id, lang);
create index if not exists knowledge_chunks_source_idx on public.knowledge_chunks (source);

drop trigger if exists knowledge_chunks_set_updated_at on public.knowledge_chunks;
create trigger knowledge_chunks_set_updated_at
  before update on public.knowledge_chunks
  for each row execute function private.set_updated_at();

alter table public.knowledge_chunks enable row level security;
revoke all on public.knowledge_chunks from anon, authenticated;
grant all on public.knowledge_chunks to service_role;
-- No policies: anon / authenticated have no grants and RLS would deny them anyway.

-- Nearest chunks to a question. Called only by the `ai-chat` Edge Function (service role).
--   filter_place_id  only that place's chunks plus general ones (place_id null); null = everything
--   filter_lang      chunks in that language come first; the other language fills the remaining slots
--                    (so a place without an Arabic guide still answers Arabic questions)
-- Candidates are the match_count * 4 nearest by cosine distance; similarity = 1 - distance.
create or replace function public.match_knowledge_chunks(
  query_embedding extensions.vector(1536),
  match_count integer default 6,
  filter_place_id uuid default null,
  filter_lang text default null
)
returns table (
  id uuid,
  place_id uuid,
  place_slug text,
  place_name text,
  lang text,
  source text,
  heading text,
  content text,
  similarity double precision
)
language sql
stable
security definer
set search_path = ''
as $$
  with candidates as (
    select c.id, c.place_id, c.lang, c.source, c.heading, c.content,
           c.embedding operator(extensions.<=>) query_embedding as distance
    from public.knowledge_chunks c
    where filter_place_id is null or c.place_id = filter_place_id or c.place_id is null
    order by c.embedding operator(extensions.<=>) query_embedding
    limit least(greatest(coalesce(match_count, 6), 1), 20) * 4
  )
  select k.id, k.place_id, p.slug, p.name, k.lang, k.source, k.heading, k.content,
         1 - k.distance as similarity
  from candidates k
  left join public.places p on p.id = k.place_id
  order by (filter_lang is not null and k.lang = filter_lang) desc, k.distance asc
  limit least(greatest(coalesce(match_count, 6), 1), 20)
$$;

revoke execute on function public.match_knowledge_chunks(extensions.vector, integer, uuid, text) from public, anon, authenticated;
grant execute on function public.match_knowledge_chunks(extensions.vector, integer, uuid, text) to service_role;

-- ---------------------------------------------------------------------------------------------
-- Chat history
-- ---------------------------------------------------------------------------------------------
create table if not exists public.ai_conversations (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles (id) on delete cascade,
  -- The place the chat was opened from, if any.
  place_id    uuid references public.places (id) on delete set null,
  title       text not null default '' constraint ai_conversations_title_check check (char_length(title) <= 120),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

comment on table public.ai_conversations is 'AI chat threads. Owner reads / deletes; written by the ai-chat Edge Function.';

create index if not exists ai_conversations_user_updated_idx on public.ai_conversations (user_id, updated_at desc);
create index if not exists ai_conversations_place_idx on public.ai_conversations (place_id) where place_id is not null;

drop trigger if exists ai_conversations_set_updated_at on public.ai_conversations;
create trigger ai_conversations_set_updated_at
  before update on public.ai_conversations
  for each row execute function private.set_updated_at();

create table if not exists public.ai_messages (
  id               uuid primary key default gen_random_uuid(),
  conversation_id  uuid not null references public.ai_conversations (id) on delete cascade,
  role             text not null constraint ai_messages_role_check check (role in ('user', 'assistant')),
  content          text not null constraint ai_messages_content_check check (char_length(content) between 1 and 8000),
  -- The oryx mood picked with an assistant reply.
  emotion          text constraint ai_messages_emotion_check check (emotion in ('idle', 'happy', 'sad', 'thinking')),
  model            text,
  input_tokens     integer not null default 0 constraint ai_messages_input_tokens_check check (input_tokens >= 0),
  output_tokens    integer not null default 0 constraint ai_messages_output_tokens_check check (output_tokens >= 0),
  created_at       timestamptz not null default now()
);

comment on table public.ai_messages is 'Turns of an AI chat thread. Owner reads (via the conversation); written by the ai-chat Edge Function.';

create index if not exists ai_messages_conversation_created_idx on public.ai_messages (conversation_id, created_at, id);

create table if not exists public.ai_usage (
  user_id        uuid not null references public.profiles (id) on delete cascade,
  -- Calendar day in Jordan (Asia/Amman), so the cap resets at local midnight.
  day            date not null,
  requests       integer not null default 0 constraint ai_usage_requests_check check (requests >= 0),
  input_tokens   bigint not null default 0 constraint ai_usage_input_tokens_check check (input_tokens >= 0),
  output_tokens  bigint not null default 0 constraint ai_usage_output_tokens_check check (output_tokens >= 0),
  updated_at     timestamptz not null default now(),
  primary key (user_id, day)
);

comment on table public.ai_usage is 'AI chat requests and tokens per user per day (Asia/Amman). Owner reads; the daily cap lives in ai_chat_start().';

-- RLS: owners read their own rows and may delete whole conversations; every write goes through the
-- service-role functions below.
alter table public.ai_conversations enable row level security;
alter table public.ai_messages enable row level security;
alter table public.ai_usage enable row level security;

revoke all on public.ai_conversations, public.ai_messages, public.ai_usage from anon, authenticated;
grant all on public.ai_conversations, public.ai_messages, public.ai_usage to service_role;
grant select, delete on public.ai_conversations to authenticated;
grant select on public.ai_messages, public.ai_usage to authenticated;

drop policy if exists ai_conversations_select_own on public.ai_conversations;
create policy ai_conversations_select_own on public.ai_conversations for select to authenticated
  using (user_id = (select auth.uid()));
drop policy if exists ai_conversations_delete_own on public.ai_conversations;
create policy ai_conversations_delete_own on public.ai_conversations for delete to authenticated
  using (user_id = (select auth.uid()));

drop policy if exists ai_messages_select_own on public.ai_messages;
create policy ai_messages_select_own on public.ai_messages for select to authenticated
  using (exists (
    select 1 from public.ai_conversations c
    where c.id = ai_messages.conversation_id and c.user_id = (select auth.uid())
  ));

drop policy if exists ai_usage_select_own on public.ai_usage;
create policy ai_usage_select_own on public.ai_usage for select to authenticated
  using (user_id = (select auth.uid()));

-- ---------------------------------------------------------------------------------------------
-- Edge Function RPCs (service role only)
-- ---------------------------------------------------------------------------------------------

-- Starts one chat turn, atomically:
--   1. counts the request against today's cap (PT429 rate_limited when it is used up; the counter
--      row is locked by the upsert, so concurrent requests cannot both take the last slot);
--   2. creates the conversation, or checks that p_conversation_id belongs to p_user_id (PT404);
--   3. stores the user's message.
-- Returns { conversationId, history: [{ role, content }] }: the previous turns (oldest first, at
-- most p_history_limit), not including the new message.
create or replace function public.ai_chat_start(
  p_user_id uuid,
  p_message text,
  p_conversation_id uuid default null,
  p_place_id uuid default null,
  p_daily_limit integer default 30,
  p_history_limit integer default 10
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_message text := pg_catalog.btrim(coalesce(p_message, ''));
  v_day date := (pg_catalog.now() at time zone 'Asia/Amman')::date;
  v_conversation_id uuid;
  v_counted integer;
  v_history jsonb;
begin
  if p_user_id is null then
    raise exception 'Sign in first.' using errcode = 'PT401', hint = 'unauthorized';
  end if;
  if pg_catalog.char_length(v_message) not between 1 and 1000 then
    raise exception 'Write a question of up to 1000 characters.' using errcode = 'PT422', hint = 'validation_failed';
  end if;

  insert into public.ai_usage as u (user_id, day, requests)
  values (p_user_id, v_day, 1)
  on conflict (user_id, day) do update
    set requests = u.requests + 1, updated_at = pg_catalog.now()
    where u.requests < p_daily_limit
  returning u.requests into v_counted;

  if v_counted is null or v_counted > p_daily_limit then
    raise exception 'You''ve reached today''s limit of % questions. Come back tomorrow!', p_daily_limit
      using errcode = 'PT429', hint = 'rate_limited';
  end if;

  if p_conversation_id is null then
    insert into public.ai_conversations (user_id, place_id, title)
    values (p_user_id, p_place_id, pg_catalog.left(v_message, 120))
    returning id into v_conversation_id;
  else
    update public.ai_conversations c
       set updated_at = pg_catalog.now()
     where c.id = p_conversation_id and c.user_id = p_user_id
    returning c.id into v_conversation_id;
    if v_conversation_id is null then
      raise exception 'This conversation no longer exists.' using errcode = 'PT404', hint = 'not_found';
    end if;
  end if;

  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('role', h.role, 'content', h.content)
                                       order by h.created_at, h.id), '[]'::jsonb)
    into v_history
    from (
      select m.role, m.content, m.created_at, m.id
      from public.ai_messages m
      where m.conversation_id = v_conversation_id
      order by m.created_at desc, m.id desc
      limit greatest(coalesce(p_history_limit, 10), 0)
    ) h;

  insert into public.ai_messages (conversation_id, role, content)
  values (v_conversation_id, 'user', v_message);

  return pg_catalog.jsonb_build_object('conversationId', v_conversation_id, 'history', v_history);
end;
$$;

revoke execute on function public.ai_chat_start(uuid, text, uuid, uuid, integer, integer) from public, anon, authenticated;
grant execute on function public.ai_chat_start(uuid, text, uuid, uuid, integer, integer) to service_role;

-- Finishes a turn: stores the assistant's reply (when there is one) and adds the tokens to today's usage.
create or replace function public.ai_chat_finish(
  p_user_id uuid,
  p_conversation_id uuid,
  p_content text,
  p_emotion text default null,
  p_model text default null,
  p_input_tokens integer default 0,
  p_output_tokens integer default 0
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_content text := pg_catalog.left(pg_catalog.btrim(coalesce(p_content, '')), 8000);
begin
  if not exists (
    select 1 from public.ai_conversations c where c.id = p_conversation_id and c.user_id = p_user_id
  ) then
    raise exception 'This conversation no longer exists.' using errcode = 'PT404', hint = 'not_found';
  end if;

  if v_content <> '' then
    insert into public.ai_messages (conversation_id, role, content, emotion, model, input_tokens, output_tokens)
    values (p_conversation_id, 'assistant', v_content,
            case when p_emotion in ('idle', 'happy', 'sad', 'thinking') then p_emotion end,
            p_model, greatest(coalesce(p_input_tokens, 0), 0), greatest(coalesce(p_output_tokens, 0), 0));
  end if;

  -- Upsert: a reply that finishes just after midnight (Amman) books its tokens on the new day.
  insert into public.ai_usage as u (user_id, day, input_tokens, output_tokens)
  values (p_user_id, (pg_catalog.now() at time zone 'Asia/Amman')::date,
          greatest(coalesce(p_input_tokens, 0), 0), greatest(coalesce(p_output_tokens, 0), 0))
  on conflict (user_id, day) do update
    set input_tokens = u.input_tokens + excluded.input_tokens,
        output_tokens = u.output_tokens + excluded.output_tokens,
        updated_at = pg_catalog.now();
end;
$$;

revoke execute on function public.ai_chat_finish(uuid, uuid, text, text, text, integer, integer) from public, anon, authenticated;
grant execute on function public.ai_chat_finish(uuid, uuid, text, text, text, integer, integer) to service_role;

commit;
