-- Dalil AI chat: knowledge base access, match_knowledge_chunks, chat history RLS and the daily cap.
-- Plain SQL, rolled back. Needs pgvector (`brew install pgvector` for Homebrew Postgres).
--
-- Run after the shim, all migrations and seeds (ON_ERROR_STOP=1):
--   psql -v ON_ERROR_STOP=1 -d dalil_check -f supabase/tests/ai_chat_test.sql
-- Prints "ai_chat_test: OK" on success.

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

-- A 1536-dimension vector pointing mostly along axis `axis`, with a little of axis `lean`.
create function pg_temp.vec(axis integer, lean integer default null, lean_weight real default 0)
returns extensions.vector language sql as $$
  select (select array_agg(case when g = axis then 1.0 when g = lean then lean_weight else 0.0 end order by g)
          from generate_series(1, 1536) g)::real[]::extensions.vector
$$;

-- Fixtures (seed places): P = petra, Q = qusayr-amra, K = qasr-kharana. T = traveler, B = business.
insert into public.knowledge_chunks (place_id, lang, source, heading, content, token_count, content_hash, embedding_model, embedding)
values
  ('7782cc42-6029-4891-99a4-ae9b14eebc34', 'en', 'content/places/petra/en.md', 'History', 'Petra was the Nabataean capital.', 8,
   repeat('a', 64), 'text-embedding-3-small', pg_temp.vec(1)),
  ('7782cc42-6029-4891-99a4-ae9b14eebc34', 'ar', 'content/places/petra/ar.md', 'التاريخ', 'كانت البتراء عاصمة الأنباط.', 12,
   repeat('b', 64), 'text-embedding-3-small', pg_temp.vec(1, 2, 0.5)),
  ('ef8ae5dd-5374-43b6-b242-c1975885bc26', 'en', 'content/places/qusayr-amra/en.md', 'Overview', 'Qusayr Amra has frescoes.', 7,
   repeat('c', 64), 'text-embedding-3-small', pg_temp.vec(3)),
  (null, 'en', 'content/general/en.md', 'Jordan Pass', 'The Jordan Pass covers entry to many sites.', 9,
   repeat('d', 64), 'text-embedding-3-small', pg_temp.vec(4));

select pg_temp.expect_error(
  $$insert into public.knowledge_chunks (lang, source, content, token_count, content_hash, embedding_model, embedding)
    values ('fr', 'x', 'y', 1, repeat('e', 64), 'm', pg_temp.vec(5))$$, '23514', 'only en / ar chunks');
select pg_temp.expect_error(
  $$insert into public.knowledge_chunks (lang, source, content, token_count, content_hash, embedding_model, embedding)
    values ('en', 'x', 'y', 1, repeat('a', 64), 'm', pg_temp.vec(5))$$, '23505', 'content hash is unique');

-- ---------------------------------------------------------------------------------------------
-- Clients never see the knowledge base or the service RPCs
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"role":"anon"}', true);
set local role anon;
select pg_temp.expect_error('select * from public.knowledge_chunks', '42501', 'anon cannot read chunks');
select pg_temp.expect_error('select * from public.match_knowledge_chunks(pg_temp.vec(1))', '42501', 'anon cannot match');
select pg_temp.expect_error('select * from public.ai_conversations', '42501', 'anon cannot read conversations');
reset role;

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.expect_error('select * from public.knowledge_chunks', '42501', 'users cannot read chunks');
select pg_temp.expect_error($$delete from public.knowledge_chunks$$, '42501', 'users cannot delete chunks');
select pg_temp.expect_error('select * from public.match_knowledge_chunks(pg_temp.vec(1))', '42501', 'users cannot match');
select pg_temp.expect_error(
  $$select public.ai_chat_start('a0000000-0000-4000-8000-000000000001', 'hi')$$, '42501', 'users cannot start a chat turn directly');
select pg_temp.expect_error(
  $$select public.ai_chat_finish('a0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'x')$$, '42501', 'users cannot finish a turn');
select pg_temp.expect_error(
  $$insert into public.ai_conversations (user_id) values ('a0000000-0000-4000-8000-000000000001')$$, '42501', 'users cannot insert conversations');
select pg_temp.expect_error(
  $$insert into public.ai_usage (user_id, day) values ('a0000000-0000-4000-8000-000000000001', current_date)$$, '42501', 'users cannot write usage');
reset role;

-- ---------------------------------------------------------------------------------------------
-- match_knowledge_chunks (service role)
-- ---------------------------------------------------------------------------------------------
set local role service_role;

select pg_temp.check(
  (select array_agg(heading order by ordinality) = array['History', 'التاريخ']
   from (select heading, row_number() over () as ordinality
         from public.match_knowledge_chunks(pg_temp.vec(1), 2)) r),
  'nearest first, cosine similarity');

select pg_temp.check(
  (select similarity > 0.99 and place_slug = 'petra' and place_name = 'Petra'
   from public.match_knowledge_chunks(pg_temp.vec(1), 1)),
  'similarity and place slug / name returned');

select pg_temp.check(
  (select heading = 'التاريخ' from public.match_knowledge_chunks(pg_temp.vec(1), 1, null, 'ar')),
  'preferred language comes first');

select pg_temp.check(
  (select count(*) = 4 and bool_or(lang = 'en')
   from public.match_knowledge_chunks(pg_temp.vec(3), 10, null, 'ar')),
  'the other language fills the remaining slots');

select pg_temp.check(
  (select bool_and(place_id = '7782cc42-6029-4891-99a4-ae9b14eebc34' or place_id is null) and count(*) = 3
   from public.match_knowledge_chunks(pg_temp.vec(3), 10, '7782cc42-6029-4891-99a4-ae9b14eebc34')),
  'place filter keeps that place plus general chunks');

select pg_temp.check(
  (select count(*) = 4 from public.match_knowledge_chunks(pg_temp.vec(1), 500)),
  'match_count is clamped (max 20)');

-- ---------------------------------------------------------------------------------------------
-- ai_chat_start / ai_chat_finish and the daily cap
-- ---------------------------------------------------------------------------------------------
select pg_temp.expect_error(
  $$select public.ai_chat_start('a0000000-0000-4000-8000-000000000001', '   ')$$, 'PT422', 'blank question rejected');

create temp table t_turn as
select public.ai_chat_start('a0000000-0000-4000-8000-000000000001', '  When was Petra built?  ',
                            null, '7782cc42-6029-4891-99a4-ae9b14eebc34', 3) as r;
grant select on t_turn to authenticated;

select pg_temp.check(
  (select (r->'history') = '[]'::jsonb and (r->>'conversationId') is not null from t_turn),
  'first turn creates a conversation with no history');
select pg_temp.check(
  (select c.title = 'When was Petra built?' and c.place_id = '7782cc42-6029-4891-99a4-ae9b14eebc34'
   from public.ai_conversations c join t_turn t on c.id = (t.r->>'conversationId')::uuid),
  'conversation title and place saved');

select public.ai_chat_finish('a0000000-0000-4000-8000-000000000001', (r->>'conversationId')::uuid,
                             'Petra dates from around the 5th century BCE.', 'happy', 'gpt-6-luna', 900, 60)
from t_turn;
select public.ai_chat_finish('a0000000-0000-4000-8000-000000000001', (r->>'conversationId')::uuid, '', 'weird', null, 10, 0)
from t_turn;

select pg_temp.check(
  (select count(*) = 2 and bool_or(role = 'assistant' and emotion = 'happy' and output_tokens = 60)
   from public.ai_messages m join t_turn t on m.conversation_id = (t.r->>'conversationId')::uuid),
  'user and assistant messages stored (empty reply not stored)');
select pg_temp.check(
  (select requests = 1 and input_tokens = 910 and output_tokens = 60
   from public.ai_usage where user_id = 'a0000000-0000-4000-8000-000000000001'),
  'usage counts requests and tokens');
select pg_temp.check(
  (select day = (now() at time zone 'Asia/Amman')::date
   from public.ai_usage where user_id = 'a0000000-0000-4000-8000-000000000001'),
  'usage day is the Amman calendar day');

select pg_temp.check(
  (select jsonb_array_length(public.ai_chat_start('a0000000-0000-4000-8000-000000000001', 'And who built it?',
                                                  (r->>'conversationId')::uuid, null, 3)->'history') = 2
   from t_turn),
  'follow-up gets the earlier turns as history');

select pg_temp.expect_error(
  format($$select public.ai_chat_start('a0000000-0000-4000-8000-000000000002', 'Hi', %L)$$,
         (select r->>'conversationId' from t_turn)),
  'PT404', 'cannot continue another user''s conversation');
select pg_temp.expect_error(
  $$select public.ai_chat_finish('a0000000-0000-4000-8000-000000000002',
                                 (select (r->>'conversationId')::uuid from t_turn), 'x')$$,
  'PT404', 'cannot write into another user''s conversation');

select public.ai_chat_start('a0000000-0000-4000-8000-000000000001', 'Third question', null, null, 3);
select pg_temp.expect_error(
  $$select public.ai_chat_start('a0000000-0000-4000-8000-000000000001', 'Fourth question', null, null, 3)$$,
  'PT429', 'daily cap reached');
select pg_temp.check(
  (select requests = 3 from public.ai_usage where user_id = 'a0000000-0000-4000-8000-000000000001'),
  'a refused request is not counted');
reset role;

-- ---------------------------------------------------------------------------------------------
-- Owner RLS on the history
-- ---------------------------------------------------------------------------------------------
select set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.check((select count(*) = 2 from public.ai_conversations), 'owner reads own conversations');
select pg_temp.check((select count(*) = 4 from public.ai_messages), 'owner reads own messages');
select pg_temp.check((select count(*) = 1 from public.ai_usage), 'owner reads own usage');
select pg_temp.expect_error($$update public.ai_usage set requests = 0$$, '42501', 'owner cannot reset usage');
select pg_temp.expect_error($$update public.ai_messages set content = 'x'$$, '42501', 'owner cannot edit messages');
reset role;

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
set local role authenticated;
select pg_temp.check((select count(*) = 0 from public.ai_conversations), 'others see no conversations');
select pg_temp.check((select count(*) = 0 from public.ai_messages), 'others see no messages');
select pg_temp.check((select count(*) = 0 from public.ai_usage), 'others see no usage');
delete from public.ai_conversations;
reset role;
select pg_temp.check((select count(*) = 2 from public.ai_conversations), 'others cannot delete my conversations');

select set_config('request.jwt.claims', '{"sub":"a0000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
set local role authenticated;
delete from public.ai_conversations where id = (select (r->>'conversationId')::uuid from t_turn);
reset role;
select pg_temp.check(
  (select count(*) = 1 from public.ai_conversations) and
  (select count(*) = 1 from public.ai_messages),
  'owner deletes a conversation with its messages');

-- Deleting the account removes the chat history and usage.
delete from auth.users where id = 'a0000000-0000-4000-8000-000000000001';
select pg_temp.check(
  (select count(*) = 0 from public.ai_conversations) and (select count(*) = 0 from public.ai_usage),
  'history removed with the account');

-- Deleting a place removes its chunks.
delete from public.places where slug = 'qusayr-amra';
select pg_temp.check((select count(*) = 3 from public.knowledge_chunks), 'chunks removed with their place');

rollback;
\o
\echo ai_chat_test: OK
