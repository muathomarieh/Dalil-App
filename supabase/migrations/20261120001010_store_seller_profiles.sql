-- Dalil Store: seller profiles (API.md §7.1 / §7.3 SellerProfile). One storefront per Business user.
--
-- Reads: public (GET /sellers/:id, /store/home topSellers). `productCount` is the computed field
-- public.product_count(seller_profiles) (PostgREST: select=*,product_count).
-- Writes: PUT /me/seller = upsert on (user_id) by a Business user, plain table access under RLS.
-- Omit user_id from the payload (it defaults to auth.uid()). rating, review_count and
-- is_verified are Dalil-owned (seed / admin with the service role) and not client-writable.

begin;

create table if not exists public.seller_profiles (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null default auth.uid()
                 references public.profiles (id) on delete cascade,
  store_name   text not null
                 constraint seller_profiles_store_name_check check (char_length(store_name) between 1 and 80),
  bio          text not null default ''
                 constraint seller_profiles_bio_check check (char_length(bio) <= 500),
  -- Image strings: a storage object path (bucket product-images) or, for seeded demo sellers, a
  -- bundled asset-catalog name. Never validated as a URL here (see NOTES_STORE.md open risks).
  logo_url     text constraint seller_profiles_logo_url_check check (char_length(logo_url) <= 2048),
  cover_url    text constraint seller_profiles_cover_url_check check (char_length(cover_url) <= 2048),
  city         text not null
                 constraint seller_profiles_city_check check (char_length(city) between 1 and 80),
  rating       numeric(3, 2) not null default 0
                 constraint seller_profiles_rating_check check (rating between 0 and 5),
  review_count integer not null default 0
                 constraint seller_profiles_review_count_check check (review_count >= 0),
  -- `rating × reviewCount`, the topSellers sort key (PostgREST cannot order by an expression).
  popularity   numeric generated always as (rating * review_count) stored,
  is_verified  boolean not null default false,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  constraint seller_profiles_user_id_key unique (user_id)
);

comment on table public.seller_profiles is 'Business seller storefronts (API.md SellerProfile). rating / review_count / is_verified are Dalil-owned.';

create index if not exists seller_profiles_top_idx on public.seller_profiles (popularity desc, id desc);

-- Trim user text; empty image strings become null.
create or replace function private.normalize_seller_profile()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.store_name := pg_catalog.btrim(new.store_name);
  new.bio        := pg_catalog.btrim(coalesce(new.bio, ''));
  new.city       := pg_catalog.btrim(new.city);
  new.logo_url   := nullif(pg_catalog.btrim(new.logo_url), '');
  new.cover_url  := nullif(pg_catalog.btrim(new.cover_url), '');
  if new.store_name = '' then
    perform private.raise_api('validation_failed', 'storeName must not be empty.');
  end if;
  if new.city = '' then
    perform private.raise_api('validation_failed', 'city must not be empty.');
  end if;
  return new;
end;
$$;
revoke execute on function private.normalize_seller_profile() from public;

drop trigger if exists seller_profiles_normalize on public.seller_profiles;
create trigger seller_profiles_normalize
  before insert or update of store_name, bio, city, logo_url, cover_url on public.seller_profiles
  for each row execute function private.normalize_seller_profile();

drop trigger if exists seller_profiles_set_updated_at on public.seller_profiles;
create trigger seller_profiles_set_updated_at
  before update on public.seller_profiles
  for each row execute function private.set_updated_at();

-- ---------------------------------------------------------------------------------------------
-- Grants and RLS
-- ---------------------------------------------------------------------------------------------
alter table public.seller_profiles enable row level security;

revoke all on public.seller_profiles from anon, authenticated;
grant all on public.seller_profiles to service_role;
grant select on public.seller_profiles to anon, authenticated;
grant insert (user_id, store_name, bio, logo_url, cover_url, city) on public.seller_profiles to authenticated;
grant update (store_name, bio, logo_url, cover_url, city) on public.seller_profiles to authenticated;

drop policy if exists seller_profiles_select on public.seller_profiles;
create policy seller_profiles_select on public.seller_profiles
  for select to anon, authenticated using (true);

-- API.md §7.3: Business accounts only (403 otherwise), checked against the database role.
drop policy if exists seller_profiles_insert_own on public.seller_profiles;
create policy seller_profiles_insert_own on public.seller_profiles
  for insert to authenticated
  with check (user_id = (select auth.uid()) and (select private.current_user_role()) = 'business');

drop policy if exists seller_profiles_update_own on public.seller_profiles;
create policy seller_profiles_update_own on public.seller_profiles
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()) and (select private.current_user_role()) = 'business');

commit;
