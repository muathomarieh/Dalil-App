-- Dalil core: extensions, the private schema and shared helpers.
-- `private` holds internals (security definer helpers, trigger functions). It is NOT in the
-- PostgREST exposed schemas (config.toml [api].schemas), so nothing here is callable over HTTP.

begin;

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create extension if not exists pg_trgm with schema extensions;

create schema if not exists private;
revoke all on schema private from public;
-- Policies and generated columns evaluate a few private helpers as the calling role, so the API
-- roles need USAGE on the schema. EXECUTE is granted per function, never by default.
-- Note: the statement below is a no-op. A per-schema ALTER DEFAULT PRIVILEGES can only add to the
-- global defaults, never revoke the built-in EXECUTE-to-PUBLIC, so every function in this project
-- revokes EXECUTE from public explicitly (core_rls_test checks the resulting privileges).
grant usage on schema private to anon, authenticated, service_role;
alter default privileges in schema private revoke execute on functions from public;

-- Shared `updated_at` trigger. Store migrations reference this exact name.
create or replace function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;
revoke execute on function private.set_updated_at() from public;

-- Search helpers (shared by places and posts).
-- No Arabic stemmer exists in Postgres: we use the `simple` config (no stemming) for prefix
-- full-text search (API.md §3/§4), plus a lower-cased text column with a pg_trgm GIN index for
-- infix matches (Arabic words carry attached prefixes such as "ال", which prefix search misses).

-- array_to_string is only STABLE; generated columns need IMMUTABLE.
create or replace function private.array_text(items text[])
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select coalesce(pg_catalog.array_to_string(items, ' '), '')
$$;

-- Splits free user input into search terms: lower-cased, punctuation (ASCII + Arabic) and tsquery
-- operators removed, max 8 terms. Returns an empty array when nothing searchable remains.
create or replace function private.search_terms(input text)
returns text[]
language sql
immutable
parallel safe
set search_path = ''
as $$
  select coalesce(pg_catalog.array_agg(t order by ord), '{}')
  from (
    select t, ord
    from pg_catalog.regexp_split_to_table(
           pg_catalog.lower(coalesce(input, '')),
           '[[:space:][:punct:]،؛؟«»ـ“”‘’…]+'
         ) with ordinality as s(t, ord)
    where t <> ''
    order by ord
    limit 8
  ) terms
$$;

-- `pet ros` -> `pet:* & ros:*` (simple config). Null when the input has no letters/digits.
create or replace function private.prefix_tsquery(input text)
returns tsquery
language sql
immutable
parallel safe
set search_path = ''
as $$
  select case
    when pg_catalog.cardinality(private.search_terms(input)) = 0 then null
    else pg_catalog.to_tsquery(
      'simple'::regconfig,
      (select pg_catalog.string_agg(pg_catalog.quote_literal(t) || ':*', ' & ')
       from pg_catalog.unnest(private.search_terms(input)) as t)
    )
  end
$$;

-- The normalised query used for the trigram infix match (terms joined by one space).
create or replace function private.search_phrase(input text)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select nullif(pg_catalog.array_to_string(private.search_terms(input), ' '), '')
$$;

revoke execute on function private.array_text(text[]) from public;
revoke execute on function private.search_terms(text) from public;
revoke execute on function private.prefix_tsquery(text) from public;
revoke execute on function private.search_phrase(text) from public;
-- array_text is evaluated by generated columns when authenticated users write posts.
grant execute on function private.array_text(text[]) to anon, authenticated, service_role;
grant execute on function private.search_terms(text) to anon, authenticated, service_role;
grant execute on function private.prefix_tsquery(text) to anon, authenticated, service_role;
grant execute on function private.search_phrase(text) to anon, authenticated, service_role;

commit;
