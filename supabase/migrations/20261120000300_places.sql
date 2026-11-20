-- Dalil core: places and AR experiences (API.md §3). Public read, admin-managed writes.
-- PostGIS is not used (the server never did geo queries): latitude/longitude are double
-- precision with range checks and a btree index for bounding-box filters.

begin;

create table if not exists public.places (
  id             uuid primary key default gen_random_uuid(),
  -- Stable human-readable key used by the seed (e.g. `petra`).
  slug           text not null constraint places_slug_key unique
                   constraint places_slug_check check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name           text not null constraint places_name_check check (char_length(name) between 1 and 200),
  subtitle       text not null default '',
  description    text not null default '',
  latitude       double precision not null constraint places_latitude_check check (latitude between -90 and 90),
  longitude      double precision not null constraint places_longitude_check check (longitude between -180 and 180),
  address        text not null default '',
  city           text not null,
  category       text not null constraint places_category_check check (
                   category in ('historical', 'cultural', 'natural', 'religious', 'entertainment', 'food', 'shopping')
                 ),
  -- Absolute URLs, iOS asset-catalog names (case-sensitive) or place-images storage paths.
  images         text[] not null default '{}',
  rating         double precision not null default 0 constraint places_rating_check check (rating between 0 and 5),
  review_count   integer not null default 0 constraint places_review_count_check check (review_count >= 0),
  key_facts      text[] not null default '{}',
  -- API.md OpeningHours: { monday…sunday: { isOpen, openTime?, closeTime? } }.
  opening_hours  jsonb not null constraint places_opening_hours_check check (
                   jsonb_typeof(opening_hours) = 'object'
                   and opening_hours ?& array['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday']
                 ),
  pricing        integer not null default 0 constraint places_pricing_check check (pricing >= 0),
  accessibility  boolean not null default false,
  -- GET /places/trending orders by rating * reviewCount desc (REST: order=popularity.desc,id.desc).
  popularity     double precision generated always as (rating * review_count) stored,
  -- Prefix full-text search, `simple` config, weighted name > subtitle > description.
  search_vector  tsvector generated always as (
                   setweight(to_tsvector('simple'::regconfig, coalesce(name, '')), 'A') ||
                   setweight(to_tsvector('simple'::regconfig, coalesce(subtitle, '')), 'B') ||
                   setweight(to_tsvector('simple'::regconfig, coalesce(description, '')), 'C')
                 ) stored,
  -- Lower-cased text for trigram infix matches (Arabic-friendly).
  search_text    text generated always as (
                   lower(coalesce(name, '') || ' ' || coalesce(subtitle, '') || ' ' || coalesce(description, ''))
                 ) stored,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

comment on table public.places is 'Points of interest (API.md §3). Admin-managed; public read.';

create index if not exists places_created_at_id_idx on public.places (created_at desc, id desc);
create index if not exists places_category_feed_idx on public.places (category, created_at desc, id desc);
create index if not exists places_popularity_idx on public.places (popularity desc, id desc);
create index if not exists places_search_vector_idx on public.places using gin (search_vector);
create index if not exists places_search_text_trgm_idx on public.places using gin (search_text extensions.gin_trgm_ops);
create index if not exists places_lat_lng_idx on public.places (latitude, longitude);

drop trigger if exists places_set_updated_at on public.places;
create trigger places_set_updated_at
  before update on public.places
  for each row execute function private.set_updated_at();

create table if not exists public.ar_experiences (
  id               uuid primary key default gen_random_uuid(),
  slug             text not null constraint ar_experiences_slug_key unique,
  -- One experience per place; the unique constraint also indexes the FK.
  place_id         uuid not null constraint ar_experiences_place_id_key unique
                     references public.places (id) on delete cascade,
  title            text not null,
  subtitle         text not null default '',
  model_kind       text not null constraint ar_experiences_model_kind_check check (model_kind in ('bundled', 'remote', 'placeholder')),
  -- Bundle file name (bundled) or absolute URL (remote); null for placeholder.
  model_reference  text,
  -- Longest side of the model in metres when first placed.
  initial_size     double precision not null constraint ar_experiences_initial_size_check check (initial_size > 0),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  constraint ar_experiences_model_reference_check check ((model_kind = 'placeholder') = (model_reference is null))
);

comment on table public.ar_experiences is 'AR experience per place (API.md §3 ARExperience). Public read.';

drop trigger if exists ar_experiences_set_updated_at on public.ar_experiences;
create trigger ar_experiences_set_updated_at
  before update on public.ar_experiences
  for each row execute function private.set_updated_at();

-- RLS: everyone reads; only admins write (seed / dashboard use the service role).
alter table public.places enable row level security;
alter table public.ar_experiences enable row level security;

revoke all on public.places, public.ar_experiences from anon, authenticated;
grant select on public.places, public.ar_experiences to anon, authenticated;
grant insert, update, delete on public.places, public.ar_experiences to authenticated;
grant all on public.places, public.ar_experiences to service_role;

drop policy if exists places_select_all on public.places;
create policy places_select_all on public.places for select to anon, authenticated using (true);
drop policy if exists places_insert_admin on public.places;
create policy places_insert_admin on public.places for insert to authenticated with check ((select private.is_admin()));
drop policy if exists places_update_admin on public.places;
create policy places_update_admin on public.places for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));
drop policy if exists places_delete_admin on public.places;
create policy places_delete_admin on public.places for delete to authenticated using ((select private.is_admin()));

drop policy if exists ar_experiences_select_all on public.ar_experiences;
create policy ar_experiences_select_all on public.ar_experiences for select to anon, authenticated using (true);
drop policy if exists ar_experiences_insert_admin on public.ar_experiences;
create policy ar_experiences_insert_admin on public.ar_experiences for insert to authenticated with check ((select private.is_admin()));
drop policy if exists ar_experiences_update_admin on public.ar_experiences;
create policy ar_experiences_update_admin on public.ar_experiences for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));
drop policy if exists ar_experiences_delete_admin on public.ar_experiences;
create policy ar_experiences_delete_admin on public.ar_experiences for delete to authenticated using ((select private.is_admin()));

commit;
