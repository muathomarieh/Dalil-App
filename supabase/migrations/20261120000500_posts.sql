-- Dalil core: community posts and likes (API.md §4).
-- likes_count is maintained by a trigger on post_likes (never read-modify-write by clients).

begin;

create table if not exists public.posts (
  id             uuid primary key default gen_random_uuid(),
  -- Defaults to the caller; not insertable/updatable by clients (column grants), checked by RLS.
  author_id      uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  title          text constraint posts_title_check check (title is null or char_length(title) between 1 and 120),
  text           text not null default '' constraint posts_text_check check (char_length(text) <= 500),
  -- Normalised by private.normalize_post(): no '#', no empties, case-insensitive unique.
  hashtags       text[] not null default '{}' constraint posts_hashtags_check check (cardinality(hashtags) <= 10),
  category       text not null constraint posts_category_check check (
                   category in ('trending', 'historical', 'food', 'culture', 'adventure', 'personal')
                 ),
  place_id       uuid references public.places (id) on delete set null,
  location       text constraint posts_location_check check (location is null or char_length(location) between 1 and 120),
  -- Storage object paths in bucket post-images, each under `<author_id>/` (API.md imageURLs).
  image_paths    text[] not null default '{}' constraint posts_image_paths_check check (cardinality(image_paths) <= 4),
  likes_count    integer not null default 0 constraint posts_likes_count_check check (likes_count >= 0),
  search_vector  tsvector generated always as (
                   setweight(to_tsvector('simple'::regconfig, coalesce(title, '')), 'A') ||
                   setweight(to_tsvector('simple'::regconfig, private.array_text(hashtags)), 'A') ||
                   setweight(to_tsvector('simple'::regconfig, coalesce(text, '')), 'B')
                 ) stored,
  search_text    text generated always as (
                   lower(coalesce(title, '') || ' ' || private.array_text(hashtags) || ' ' || coalesce(text, ''))
                 ) stored,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  constraint posts_text_or_image check (text <> '' or cardinality(image_paths) > 0)
);

comment on table public.posts is 'Community posts (API.md §4). Public read; author-only writes.';
comment on column public.posts.likes_count is 'Maintained by the post_likes_count trigger only.';

-- Keyset feeds: (created_at desc, id desc), optionally filtered.
create index if not exists posts_created_at_id_idx on public.posts (created_at desc, id desc);
create index if not exists posts_author_feed_idx on public.posts (author_id, created_at desc, id desc);
create index if not exists posts_place_feed_idx on public.posts (place_id, created_at desc, id desc) where place_id is not null;
create index if not exists posts_category_feed_idx on public.posts (category, created_at desc, id desc);
create index if not exists posts_search_vector_idx on public.posts using gin (search_vector);
create index if not exists posts_search_text_trgm_idx on public.posts using gin (search_text extensions.gin_trgm_ops);

-- Normalisation shared by insert and update (API.md §4 Hashtags rules).
create or replace function private.normalize_post()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  tag  text;
  path text;
begin
  new.title := nullif(pg_catalog.btrim(new.title), '');
  new.location := nullif(pg_catalog.btrim(new.location), '');
  new.text := pg_catalog.btrim(coalesce(new.text, ''));

  -- trim, strip leading '#', drop empties and case-insensitive duplicates (first spelling kept)
  select coalesce(pg_catalog.array_agg(t order by ord), '{}')
    into new.hashtags
    from (
      select distinct on (pg_catalog.lower(t)) t, ord
      from (
        select pg_catalog.btrim(pg_catalog.regexp_replace(pg_catalog.btrim(x), '^#+', '')) as t, ord
        from pg_catalog.unnest(coalesce(new.hashtags, '{}')) with ordinality as u(x, ord)
      ) cleaned
      where t is not null and t <> ''
      order by pg_catalog.lower(t), ord
    ) deduped;

  foreach tag in array new.hashtags loop
    if pg_catalog.char_length(tag) > 50 then
      raise exception 'Hashtags must be at most 50 characters.' using errcode = 'check_violation';
    end if;
  end loop;

  new.image_paths := coalesce(new.image_paths, '{}');
  foreach path in array new.image_paths loop
    if path is null
       or path not like (new.author_id::text || '/%')
       or path like '%..%'
       or pg_catalog.char_length(path) > 1024 then
      raise exception 'imageURLs must be uploads of the author (post-images/<user id>/...).'
        using errcode = 'check_violation';
    end if;
  end loop;
  return new;
end;
$$;
revoke execute on function private.normalize_post() from public;

drop trigger if exists posts_normalize on public.posts;
create trigger posts_normalize
  before insert or update of title, text, hashtags, location, image_paths, author_id on public.posts
  for each row execute function private.normalize_post();

-- updated_at changes on content edits only, not when likes_count moves.
drop trigger if exists posts_set_updated_at on public.posts;
create trigger posts_set_updated_at
  before update of title, text, hashtags, category, place_id, location, image_paths on public.posts
  for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------------------------
-- post_likes
-- ---------------------------------------------------------------------------------------------
create table if not exists public.post_likes (
  user_id    uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  post_id    uuid not null references public.posts (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, post_id)
);

comment on table public.post_likes is 'One row per (user, post) like. Visible to the liker only.';

-- FK index on post_id that also serves trending (likes per post inside a time window).
create index if not exists post_likes_post_created_idx on public.post_likes (post_id, created_at);

create or replace function private.post_likes_maintain_count()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    update public.posts set likes_count = likes_count + 1 where id = new.post_id;
    return new;
  else
    update public.posts set likes_count = greatest(likes_count - 1, 0) where id = old.post_id;
    return old;
  end if;
end;
$$;
revoke execute on function private.post_likes_maintain_count() from public;

drop trigger if exists post_likes_count on public.post_likes;
create trigger post_likes_count
  after insert or delete on public.post_likes
  for each row execute function private.post_likes_maintain_count();

-- Likes of one post inside (p_from, p_to] — used by the trending feed without exposing who liked.
create or replace function private.post_likes_in_window(p_post_id uuid, p_from timestamptz, p_to timestamptz)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer
  from public.post_likes l
  where l.post_id = p_post_id and l.created_at > p_from and l.created_at <= p_to
$$;
revoke execute on function private.post_likes_in_window(uuid, timestamptz, timestamptz) from public;
grant execute on function private.post_likes_in_window(uuid, timestamptz, timestamptz) to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- RLS and grants
-- ---------------------------------------------------------------------------------------------
alter table public.posts enable row level security;
alter table public.post_likes enable row level security;

revoke all on public.posts, public.post_likes from anon, authenticated;
grant all on public.posts, public.post_likes to service_role;

grant select on public.posts to anon, authenticated;
-- POST /posts body fields; author_id comes from the default (auth.uid()).
grant insert (title, text, hashtags, category, place_id, location, image_paths) on public.posts to authenticated;
-- PATCH /posts/:id body fields (placeId and imageURLs are not editable in API.md).
grant update (title, text, hashtags, category, location) on public.posts to authenticated;
grant delete on public.posts to authenticated;

grant select, delete on public.post_likes to authenticated;
-- anon needs SELECT so posts_feed.liked_by_me can be evaluated; with no anon policy it sees 0 rows.
grant select on public.post_likes to anon;
grant insert (post_id) on public.post_likes to authenticated;

drop policy if exists posts_select_all on public.posts;
create policy posts_select_all on public.posts for select to anon, authenticated using (true);
drop policy if exists posts_insert_own on public.posts;
create policy posts_insert_own on public.posts for insert to authenticated
  with check (author_id = (select auth.uid()));
drop policy if exists posts_update_own on public.posts;
create policy posts_update_own on public.posts for update to authenticated
  using (author_id = (select auth.uid()))
  with check (author_id = (select auth.uid()));
drop policy if exists posts_delete_own_or_admin on public.posts;
create policy posts_delete_own_or_admin on public.posts for delete to authenticated
  using (author_id = (select auth.uid()) or (select private.is_admin()));

drop policy if exists post_likes_select_own on public.post_likes;
create policy post_likes_select_own on public.post_likes for select to authenticated
  using (user_id = (select auth.uid()));
drop policy if exists post_likes_insert_own on public.post_likes;
create policy post_likes_insert_own on public.post_likes for insert to authenticated
  with check (user_id = (select auth.uid()));
drop policy if exists post_likes_delete_own on public.post_likes;
create policy post_likes_delete_own on public.post_likes for delete to authenticated
  using (user_id = (select auth.uid()));

-- ---------------------------------------------------------------------------------------------
-- posts_feed: API.md Post shape (author UserSummary, placeName, likedByMe). security_invoker, so
-- the RLS of posts / profiles / places / post_likes applies to the caller.
-- ---------------------------------------------------------------------------------------------
create or replace view public.posts_feed
with (security_invoker = true)
as
select
  p.id,
  p.author_id,
  a.display_name as author_display_name,
  a.avatar_path  as author_avatar_path,
  a.level        as author_level,
  p.title,
  p.text,
  p.hashtags,
  p.category,
  p.place_id,
  pl.name        as place_name,
  p.location,
  p.image_paths,
  p.likes_count,
  exists (
    select 1 from public.post_likes l
    where l.post_id = p.id and l.user_id = (select auth.uid())
  )              as liked_by_me,
  p.created_at,
  p.updated_at
from public.posts p
join public.profiles a on a.id = p.author_id
left join public.places pl on pl.id = p.place_id;

comment on view public.posts_feed is 'API.md Post rows (GET /posts/:id: posts_feed?id=eq.<id>). Lists use public.list_posts().';

revoke all on public.posts_feed from anon, authenticated;
grant select on public.posts_feed to anon, authenticated, service_role;

commit;
