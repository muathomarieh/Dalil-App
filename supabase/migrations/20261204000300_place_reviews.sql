-- Place reviews: 1-5 stars plus an optional short text, one per (user, place). Signed-in users read
-- every review; authors edit and delete their own (admins may delete any).
--
-- places.rating / places.review_count are now DERIVED from the reviews:
--   * places_derive_rating (BEFORE INSERT / UPDATE OF rating, review_count on places) overwrites
--     whatever a writer puts there with the real aggregate, so seeds, content loads and admins can no
--     longer set them by hand;
--   * place_reviews_sync_place (AFTER any review change) touches the place's rating so that trigger
--     recomputes it. The aggregate is recomputed (not incremented): concurrent reviews of one place
--     serialise on the places row and each recount sees the committed rows.
-- rating = average rounded to 2 decimals (0 with no reviews); the generated `popularity`
-- (rating * review_count, the trending order) follows automatically. The backfill at the end replaces
-- the hand-written numbers (Petra's 4.8 / 12000) with the real aggregates.
--
-- Achievements: first-review and review-all-places (catalog in 20261204000100). Deleting a review
-- keeps them.
-- Idempotent: `if not exists`, `create or replace`, `drop ... if exists`.

begin;

create table if not exists public.place_reviews (
  id          uuid primary key default gen_random_uuid(),
  place_id    uuid not null references public.places (id) on delete cascade,
  -- Defaults to the caller; not insertable / updatable by clients (column grants), checked by RLS.
  user_id     uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  rating      smallint not null constraint place_reviews_rating_check check (rating between 1 and 5),
  -- Optional; trimmed by place_reviews_normalize.
  text        text not null default '' constraint place_reviews_text_check check (char_length(text) <= 500),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  -- One review per user and place; also the index for the user_id FK.
  constraint place_reviews_user_place_key unique (user_id, place_id)
);

comment on table public.place_reviews is
  'Place ratings and reviews. Signed-in read; author-only writes. Drives places.rating / review_count.';

-- Keyset list per place, newest first: (created_at desc, id desc). Also the place_id FK index.
create index if not exists place_reviews_place_feed_idx on public.place_reviews (place_id, created_at desc, id desc);

create or replace function private.normalize_place_review()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.text := pg_catalog.btrim(coalesce(new.text, ''));
  return new;
end;
$$;
revoke execute on function private.normalize_place_review() from public;

drop trigger if exists place_reviews_normalize on public.place_reviews;
create trigger place_reviews_normalize
  before insert or update of text on public.place_reviews
  for each row execute function private.normalize_place_review();

drop trigger if exists place_reviews_set_updated_at on public.place_reviews;
create trigger place_reviews_set_updated_at
  before update of rating, text on public.place_reviews
  for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------------------------
-- Derived places.rating / review_count
-- ---------------------------------------------------------------------------------------------
create or replace function private.places_derive_rating()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  select coalesce(pg_catalog.round(pg_catalog.avg(r.rating), 2)::double precision, 0), pg_catalog.count(*)::integer
    into new.rating, new.review_count
    from public.place_reviews r
   where r.place_id = new.id;
  return new;
end;
$$;
revoke execute on function private.places_derive_rating() from public;

drop trigger if exists places_derive_rating on public.places;
create trigger places_derive_rating
  before insert or update of rating, review_count on public.places
  for each row execute function private.places_derive_rating();

create or replace function private.place_reviews_sync_place()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- `set rating = rating` only fires places_derive_rating, which writes the real values.
  if tg_op in ('UPDATE', 'DELETE') then
    update public.places set rating = rating where id = old.place_id;
  end if;
  if tg_op in ('INSERT', 'UPDATE') and (tg_op = 'INSERT' or new.place_id <> old.place_id) then
    update public.places set rating = rating where id = new.place_id;
  end if;
  return null;
end;
$$;
revoke execute on function private.place_reviews_sync_place() from public;

drop trigger if exists place_reviews_sync_place on public.place_reviews;
create trigger place_reviews_sync_place
  after insert or update of rating, place_id or delete on public.place_reviews
  for each row execute function private.place_reviews_sync_place();

-- ---------------------------------------------------------------------------------------------
-- Achievements for a new review
-- ---------------------------------------------------------------------------------------------
create or replace function private.place_reviews_grant_achievements()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.grant_achievement_by_slug(new.user_id, 'first-review');

  -- The app covers exactly these three places; `review-all-places` means all of them.
  if (select count(*)
        from public.place_reviews r
        join public.places p on p.id = r.place_id
       where r.user_id = new.user_id
         and p.slug in ('petra', 'qusayr-amra', 'qasr-kharana')) = 3 then
    perform private.grant_achievement_by_slug(new.user_id, 'review-all-places');
  end if;
  return new;
end;
$$;
revoke execute on function private.place_reviews_grant_achievements() from public;

drop trigger if exists place_reviews_grant_achievements on public.place_reviews;
create trigger place_reviews_grant_achievements
  after insert on public.place_reviews
  for each row execute function private.place_reviews_grant_achievements();

-- ---------------------------------------------------------------------------------------------
-- RLS and grants
-- ---------------------------------------------------------------------------------------------
alter table public.place_reviews enable row level security;

revoke all on public.place_reviews from anon, authenticated;
grant all on public.place_reviews to service_role;
grant select on public.place_reviews to authenticated;
-- user_id comes from the default (auth.uid()); the place of a review never changes.
grant insert (place_id, rating, text) on public.place_reviews to authenticated;
grant update (rating, text) on public.place_reviews to authenticated;
grant delete on public.place_reviews to authenticated;

drop policy if exists place_reviews_select_authenticated on public.place_reviews;
create policy place_reviews_select_authenticated on public.place_reviews for select to authenticated
  using (true);
drop policy if exists place_reviews_insert_own on public.place_reviews;
create policy place_reviews_insert_own on public.place_reviews for insert to authenticated
  with check (user_id = (select auth.uid()));
drop policy if exists place_reviews_update_own on public.place_reviews;
create policy place_reviews_update_own on public.place_reviews for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
drop policy if exists place_reviews_delete_own_or_admin on public.place_reviews;
create policy place_reviews_delete_own_or_admin on public.place_reviews for delete to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));

-- ---------------------------------------------------------------------------------------------
-- place_reviews_feed: a review with its author (UserSummary). security_invoker, so the caller's
-- RLS on place_reviews / profiles applies (anon has no grant and sees nothing).
-- List: place_reviews_feed?place_id=eq.<id>&order=created_at.desc,id.desc (keyset on both).
-- ---------------------------------------------------------------------------------------------
create or replace view public.place_reviews_feed
with (security_invoker = true)
as
select
  r.id,
  r.place_id,
  r.user_id      as author_id,
  a.display_name as author_display_name,
  a.avatar_path  as author_avatar_path,
  a.level        as author_level,
  r.rating,
  r.text,
  r.created_at,
  r.updated_at
from public.place_reviews r
join public.profiles a on a.id = r.user_id;

comment on view public.place_reviews_feed is 'Place reviews with their author, for the app. Signed-in read.';

revoke all on public.place_reviews_feed from anon, authenticated;
grant select on public.place_reviews_feed to authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Backfill: every place's rating / review_count from its (so far no) reviews.
-- ---------------------------------------------------------------------------------------------
update public.places set rating = rating;

commit;
