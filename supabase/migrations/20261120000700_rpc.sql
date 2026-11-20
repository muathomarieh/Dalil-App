-- Dalil core: public RPCs (PostgREST /rest/v1/rpc/<name>) for the API.md endpoints that plain
-- table access cannot express: search, the trending feed, idempotent like/unlike, choosing the
-- account type after Apple/Google sign-in, and account deletion.
--
-- Error mapping (PostgREST turns SQLSTATE into HTTP status):
--   22023 invalid_parameter_value -> 400 bad_request (unknown category / sort, bad cursor)
--   P0002 no_data_found           -> 404 not_found   (unknown post)
--   42501 insufficient_privilege  -> 401/403
--   23514 check_violation / 23503 -> 400 (client maps to 422 validation_failed)

begin;

-- ---------------------------------------------------------------------------------------------
-- GET /places?category&q&limit&cursor -> rpc/search_places
-- Keyset on (created_at desc, id desc): pass the last row's created_at and id as the cursor.
-- q: prefix full-text (pet -> Petra) OR trigram infix match of the whole phrase.
-- ---------------------------------------------------------------------------------------------
create or replace function public.search_places(
  p_q                 text default null,
  p_category          text default null,
  p_limit             integer default 20,
  p_cursor_created_at timestamptz default null,
  p_cursor_id         uuid default null
)
returns setof public.places
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  tsq    tsquery := private.prefix_tsquery(p_q);
  phrase text    := private.search_phrase(p_q);
  lim    integer := least(greatest(coalesce(p_limit, 20), 1), 50);
begin
  if p_category is not null and p_category <> '' and p_category not in
     ('historical', 'cultural', 'natural', 'religious', 'entertainment', 'food', 'shopping') then
    raise exception 'Unknown category ''%''.', p_category using errcode = 'invalid_parameter_value';
  end if;
  if (p_cursor_created_at is null) <> (p_cursor_id is null) then
    raise exception 'Invalid cursor.' using errcode = 'invalid_parameter_value';
  end if;

  return query
  select pl.*
  from public.places pl
  where (nullif(p_category, '') is null or pl.category = p_category)
    and (tsq is null or pl.search_vector @@ tsq or pl.search_text like '%' || phrase || '%')
    and (p_cursor_id is null or (pl.created_at, pl.id) < (p_cursor_created_at, p_cursor_id))
  order by pl.created_at desc, pl.id desc
  limit lim;
end;
$$;

revoke execute on function public.search_places(text, text, integer, timestamptz, uuid) from public;
grant execute on function public.search_places(text, text, integer, timestamptz, uuid) to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- GET /posts?category&placeId&authorId&q&sort&limit&cursor -> rpc/list_posts
-- newest  : keyset (created_at desc, id desc); cursor = (p_cursor_created_at, p_cursor_id).
-- trending: likes in (window_end - 7 days, window_end] desc, then created_at desc, id desc.
--           First page: omit p_window_end (now() is used). Next pages: pass back window_end,
--           trending_score, created_at and id of the last row, so the window stays frozen.
-- ---------------------------------------------------------------------------------------------
create or replace function public.list_posts(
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
           f.image_paths, f.likes_count, f.liked_by_me, f.created_at, f.updated_at,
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
           s.image_paths, s.likes_count, s.liked_by_me, s.created_at, s.updated_at,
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

-- ---------------------------------------------------------------------------------------------
-- PUT / DELETE /posts/:id/like -> rpc/like_post, rpc/unlike_post. Idempotent, single statement
-- each; likes_count is maintained by the post_likes trigger. Returns { likes_count, liked_by_me }.
-- ---------------------------------------------------------------------------------------------
create or replace function public.like_post(p_post_id uuid)
returns table (likes_count integer, liked_by_me boolean)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
#variable_conflict use_column
begin
  if (select auth.uid()) is null then
    raise exception 'Sign in required.' using errcode = 'insufficient_privilege';
  end if;
  -- user_id defaults to auth.uid() (clients have no INSERT grant on it).
  insert into public.post_likes (post_id)
  select p.id from public.posts p where p.id = p_post_id
  on conflict do nothing;

  return query select p.likes_count, true from public.posts p where p.id = p_post_id;
  if not found then
    raise exception 'Post not found.' using errcode = 'no_data_found';
  end if;
end;
$$;

create or replace function public.unlike_post(p_post_id uuid)
returns table (likes_count integer, liked_by_me boolean)
language plpgsql
volatile
security invoker
set search_path = ''
as $$
#variable_conflict use_column
begin
  if (select auth.uid()) is null then
    raise exception 'Sign in required.' using errcode = 'insufficient_privilege';
  end if;
  delete from public.post_likes l where l.user_id = (select auth.uid()) and l.post_id = p_post_id;

  return query select p.likes_count, false from public.posts p where p.id = p_post_id;
  if not found then
    raise exception 'Post not found.' using errcode = 'no_data_found';
  end if;
end;
$$;

revoke execute on function public.like_post(uuid) from public, anon;
revoke execute on function public.unlike_post(uuid) from public, anon;
grant execute on function public.like_post(uuid) to authenticated, service_role;
grant execute on function public.unlike_post(uuid) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Apple/Google first sign-in with userType (API.md §1): signInWithIdToken cannot carry metadata,
-- so a fresh social account calls rpc/set_user_type once. Allowed only while
-- user_type_chosen_at is null (email sign-ups chose it in their metadata); never grants admin.
-- ---------------------------------------------------------------------------------------------
create or replace function public.set_user_type(p_user_type text)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  chosen text := case pg_catalog.lower(pg_catalog.btrim(coalesce(p_user_type, '')))
                   when 'business' then 'Business' when 'traveler' then 'Traveler' end;
begin
  if (select auth.uid()) is null then
    raise exception 'Sign in required.' using errcode = 'insufficient_privilege';
  end if;
  if chosen is null then
    raise exception 'userType must be Traveler or Business.' using errcode = 'check_violation';
  end if;

  update public.profiles
     set user_type = chosen,
         role = case when role = 'admin' then role else pg_catalog.lower(chosen) end,
         user_type_chosen_at = now()
   where id = (select auth.uid())
     and user_type_chosen_at is null;

  -- Already chosen: ignored, like API.md ("ignored for existing users"). Return the current type.
  return (select p.user_type from public.profiles p where p.id = (select auth.uid()));
end;
$$;

revoke execute on function public.set_user_type(text) from public, anon;
grant execute on function public.set_user_type(text) to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- DELETE /me -> rpc/delete_my_account. Deletes the auth user; profiles, settings, posts, likes and
-- achievements cascade. Store data must be settled by the Store's BEFORE DELETE trigger on
-- public.profiles (it fires inside this same transaction). Storage objects are NOT removed here
-- (Supabase blocks direct storage.objects deletes): use the delete-account Edge Function in
-- production, which removes the user's files via the Storage API and then calls
-- auth.admin.deleteUser(). Revoked from clients in 20261120002010, dropped in 20261120003000.
-- ---------------------------------------------------------------------------------------------
create or replace function public.delete_my_account()
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
begin
  if uid is null then
    raise exception 'Sign in required.' using errcode = 'insufficient_privilege';
  end if;
  -- Serialises with concurrent writes of this user (store checkout locks the same row).
  perform 1 from public.profiles p where p.id = uid for update;
  delete from auth.users u where u.id = uid;
end;
$$;

revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated, service_role;

commit;
