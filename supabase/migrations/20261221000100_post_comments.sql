-- Comments on community posts (API.md §4). Everyone who can read a post reads its comments, oldest
-- first; signed-in users write their own. A comment can be deleted by its author, by the post's
-- author (moderating their own post) or by an admin. Comments are not editable.
--
-- posts.comments_count is maintained by a trigger on post_comments (never read-modify-write by
-- clients, same as likes_count) and is added to posts_feed and rpc/list_posts.
-- Idempotent: `if not exists`, `create or replace`, `drop ... if exists`.

begin;

-- ---------------------------------------------------------------------------------------------
-- post_comments
-- ---------------------------------------------------------------------------------------------
create table if not exists public.post_comments (
  id          uuid primary key default gen_random_uuid(),
  post_id     uuid not null references public.posts (id) on delete cascade,
  -- Defaults to the caller; not insertable by clients (column grants), checked by RLS.
  author_id   uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  -- Trimmed by post_comments_normalize; an empty comment fails the check.
  text        text not null constraint post_comments_text_check check (char_length(text) between 1 and 500),
  created_at  timestamptz not null default now()
);

comment on table public.post_comments is 'Comments on community posts. Public read; author-only writes; author, post author or admin delete.';

-- Keyset thread per post, oldest first: (created_at asc, id asc). Also the post_id FK index.
create index if not exists post_comments_post_thread_idx on public.post_comments (post_id, created_at, id);
-- FK index for the author cascade.
create index if not exists post_comments_author_idx on public.post_comments (author_id);

create or replace function private.normalize_post_comment()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.text := pg_catalog.btrim(coalesce(new.text, ''));
  return new;
end;
$$;
revoke execute on function private.normalize_post_comment() from public;

drop trigger if exists post_comments_normalize on public.post_comments;
create trigger post_comments_normalize
  before insert or update of text on public.post_comments
  for each row execute function private.normalize_post_comment();

-- ---------------------------------------------------------------------------------------------
-- posts.comments_count
-- ---------------------------------------------------------------------------------------------
alter table public.posts
  add column if not exists comments_count integer not null default 0
  constraint posts_comments_count_check check (comments_count >= 0);

comment on column public.posts.comments_count is 'Maintained by the post_comments_count trigger only.';

create or replace function private.post_comments_maintain_count()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    update public.posts set comments_count = comments_count + 1 where id = new.post_id;
    return new;
  else
    update public.posts set comments_count = greatest(comments_count - 1, 0) where id = old.post_id;
    return old;
  end if;
end;
$$;
revoke execute on function private.post_comments_maintain_count() from public;

drop trigger if exists post_comments_count on public.post_comments;
create trigger post_comments_count
  after insert or delete on public.post_comments
  for each row execute function private.post_comments_maintain_count();

-- Backfill (no comments exist yet, so this sets 0; kept for re-runs).
update public.posts p
   set comments_count = (select count(*) from public.post_comments c where c.post_id = p.id)
 where p.comments_count <> (select count(*) from public.post_comments c where c.post_id = p.id);

-- ---------------------------------------------------------------------------------------------
-- RLS and grants
-- ---------------------------------------------------------------------------------------------
alter table public.post_comments enable row level security;

revoke all on public.post_comments from anon, authenticated;
grant all on public.post_comments to service_role;
grant select on public.post_comments to anon, authenticated;
-- author_id comes from the default (auth.uid()); comments are never edited.
grant insert (post_id, text) on public.post_comments to authenticated;
grant delete on public.post_comments to authenticated;

drop policy if exists post_comments_select_all on public.post_comments;
create policy post_comments_select_all on public.post_comments for select to anon, authenticated
  using (true);
drop policy if exists post_comments_insert_own on public.post_comments;
create policy post_comments_insert_own on public.post_comments for insert to authenticated
  with check (author_id = (select auth.uid()));
drop policy if exists post_comments_delete_own_post_author_or_admin on public.post_comments;
create policy post_comments_delete_own_post_author_or_admin on public.post_comments for delete to authenticated
  using (
    author_id = (select auth.uid())
    or exists (select 1 from public.posts p where p.id = post_comments.post_id and p.author_id = (select auth.uid()))
    or (select private.is_admin())
  );

-- ---------------------------------------------------------------------------------------------
-- post_comments_feed: a comment with its author (UserSummary). security_invoker, so the caller's
-- RLS on post_comments / profiles applies.
-- Thread: post_comments_feed?post_id=eq.<id>&order=created_at.asc,id.asc (keyset on both).
-- ---------------------------------------------------------------------------------------------
create or replace view public.post_comments_feed
with (security_invoker = true)
as
select
  c.id,
  c.post_id,
  c.author_id,
  a.display_name as author_display_name,
  a.avatar_path  as author_avatar_path,
  a.level        as author_level,
  c.text,
  c.created_at
from public.post_comments c
join public.profiles a on a.id = c.author_id;

comment on view public.post_comments_feed is 'Post comments with their author, for the app. Public read.';

revoke all on public.post_comments_feed from anon, authenticated;
grant select on public.post_comments_feed to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- posts_feed gains comments_count (appended: `create or replace view` only adds columns at the end).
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
  p.updated_at,
  p.comments_count
from public.posts p
join public.profiles a on a.id = p.author_id
left join public.places pl on pl.id = p.place_id;

-- ---------------------------------------------------------------------------------------------
-- rpc/list_posts returns comments_count too. Its row type changes, so it is dropped and recreated
-- (same parameters, same rules as 20261120000700_rpc.sql).
-- ---------------------------------------------------------------------------------------------
drop function if exists public.list_posts(text, uuid, uuid, text, text, integer, timestamptz, uuid, integer, timestamptz);

create function public.list_posts(
  p_category          text default null,
  p_place_id          uuid default null,
  p_author_id         uuid default null,
  p_q                 text default null,
  p_sort              text default 'newest',
  p_limit             integer default 20,
  p_cursor_created_at timestamptz default null,
  p_cursor_id         uuid default null,
  p_cursor_score      integer default null,
  p_window_end        timestamptz default null
)
returns table (
  id                  uuid,
  author_id           uuid,
  author_display_name text,
  author_avatar_path  text,
  author_level        integer,
  title               text,
  text                text,
  hashtags            text[],
  category            text,
  place_id            uuid,
  place_name          text,
  location            text,
  image_paths         text[],
  likes_count         integer,
  liked_by_me         boolean,
  comments_count      integer,
  created_at          timestamptz,
  updated_at          timestamptz,
  trending_score      integer,
  window_end          timestamptz
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
#variable_conflict use_column
declare
  sort_key text        := coalesce(nullif(pg_catalog.btrim(p_sort), ''), 'newest');
  tsq      tsquery     := private.prefix_tsquery(p_q);
  phrase   text        := private.search_phrase(p_q);
  lim      integer     := least(greatest(coalesce(p_limit, 20), 1), 50);
  w_end    timestamptz := coalesce(p_window_end, now());
  w_from   timestamptz;
begin
  if sort_key not in ('newest', 'trending') then
    raise exception 'sort must be one of newest, trending.' using errcode = 'invalid_parameter_value';
  end if;
  if p_category is not null and p_category <> '' and p_category not in
     ('trending', 'historical', 'food', 'culture', 'adventure', 'personal') then
    raise exception 'Unknown category ''%''.', p_category using errcode = 'invalid_parameter_value';
  end if;
  if (p_cursor_created_at is null) <> (p_cursor_id is null) then
    raise exception 'Invalid cursor.' using errcode = 'invalid_parameter_value';
  end if;
  -- Cursors are sort-specific: a trending cursor carries score + window, a newest one must not.
  if sort_key = 'newest' and (p_cursor_score is not null or p_window_end is not null) then
    raise exception 'Invalid cursor.' using errcode = 'invalid_parameter_value';
  end if;
  if sort_key = 'trending' and p_cursor_id is not null and (p_cursor_score is null or p_window_end is null) then
    raise exception 'Invalid cursor.' using errcode = 'invalid_parameter_value';
  end if;
  w_from := w_end - interval '7 days';

  if sort_key = 'newest' then
    return query
    select f.id, f.author_id, f.author_display_name, f.author_avatar_path, f.author_level,
           f.title, f.text, f.hashtags, f.category, f.place_id, f.place_name, f.location,
           f.image_paths, f.likes_count, f.liked_by_me, f.comments_count, f.created_at, f.updated_at,
           null::integer, null::timestamptz
    from public.posts_feed f
    join public.posts p on p.id = f.id
    where (nullif(p_category, '') is null or f.category = p_category)
      and (p_place_id is null or f.place_id = p_place_id)
      and (p_author_id is null or f.author_id = p_author_id)
      and (tsq is null or p.search_vector @@ tsq or p.search_text like '%' || phrase || '%')
      and (p_cursor_id is null or (f.created_at, f.id) < (p_cursor_created_at, p_cursor_id))
    order by f.created_at desc, f.id desc
    limit lim;
  else
    return query
    select s.id, s.author_id, s.author_display_name, s.author_avatar_path, s.author_level,
           s.title, s.text, s.hashtags, s.category, s.place_id, s.place_name, s.location,
           s.image_paths, s.likes_count, s.liked_by_me, s.comments_count, s.created_at, s.updated_at,
           s.score, w_end
    from (
      select f.*, private.post_likes_in_window(f.id, w_from, w_end) as score
      from public.posts_feed f
      join public.posts p on p.id = f.id
      where (nullif(p_category, '') is null or f.category = p_category)
        and (p_place_id is null or f.place_id = p_place_id)
        and (p_author_id is null or f.author_id = p_author_id)
        and (tsq is null or p.search_vector @@ tsq or p.search_text like '%' || phrase || '%')
    ) s
    where p_cursor_id is null
       or (s.score, s.created_at, s.id) < (p_cursor_score, p_cursor_created_at, p_cursor_id)
    order by s.score desc, s.created_at desc, s.id desc
    limit lim;
  end if;
end;
$$;

revoke execute on function public.list_posts(text, uuid, uuid, text, text, integer, timestamptz, uuid, integer, timestamptz) from public;
grant execute on function public.list_posts(text, uuid, uuid, text, text, integer, timestamptz, uuid, integer, timestamptz)
  to anon, authenticated, service_role;

commit;
