-- Dalil Store: products (API.md §7.1 Product), including the App Store compliance rules as CHECK
-- constraints so no path (API, seed, SQL editor, service role) can create a seller-owned digital
-- item or an IAP-sold physical one:
--   digital    <=> seller_id is null and app_store_product_id is not null   (Dalil-only, IAP-only)
--   non-digital => seller_id set, no app_store_product_id, never a Dalil-only category
--   stock only on physical goods (null = unlimited)
--
-- Reads: public, plain table access (listings filter is_active = true; GET /products/:id also
-- returns inactive rows so carts / order history can render them). `isOwned` is the computed
-- field public.is_owned(products) (entitlements migration).
-- Writes: sellers create / patch their own physical & experience listings under RLS with column
-- grants; DELETE /me/seller/products/:id is `update ... set is_active = false` (soft delete).
-- Dalil digital items are written only by the seed / service role.

begin;

create table if not exists public.products (
  id                   uuid primary key default gen_random_uuid(),
  kind                 text not null
                         constraint products_kind_check check (kind in ('physical', 'experience', 'digital')),
  category             text not null
                         constraint products_category_check check (category in (
                           'souvenirs', 'crafts', 'food', 'apparel', 'tours', 'workshops',
                           'arTours', 'guides', 'cosmetics', 'subscription')),
  seller_id            uuid references public.seller_profiles (id) on delete cascade,
  title                text not null
                         constraint products_title_check check (char_length(title) between 1 and 120),
  description          text not null default ''
                         constraint products_description_check check (char_length(description) <= 2000),
  -- StoreLimits.maxPriceMinor keeps price * quantity far inside bigint.
  price_minor          bigint not null
                         constraint products_price_minor_check check (price_minor between 1 and 1000000000),
  currency             text not null references public.store_currencies (code) on delete restrict,
  image_urls           text[] not null default '{}'
                         constraint products_image_urls_check check (pg_catalog.cardinality(image_urls) <= 8),
  -- Physical goods only; null = unlimited. Changed by checkout / cancellation in private functions;
  -- the owning seller may also set it (PATCH stock).
  stock                integer
                         constraint products_stock_check check (stock between 0 and 1000000),
  app_store_product_id text constraint products_app_store_product_id_key unique,
  place_id             uuid references public.places (id) on delete set null,
  city                 text constraint products_city_check check (char_length(city) <= 80),
  rating               numeric(3, 2) not null default 0
                         constraint products_rating_check check (rating between 0 and 5),
  review_count         integer not null default 0
                         constraint products_review_count_check check (review_count >= 0),
  -- `rating × reviewCount`, the /store/home `featured` sort key.
  popularity           numeric generated always as (rating * review_count) stored,
  is_active            boolean not null default true,
  -- Prefix full-text search (simple config, title > description > city), like the server.
  search_vector        tsvector generated always as (
                         pg_catalog.setweight(pg_catalog.to_tsvector('simple'::regconfig, coalesce(title, '')), 'A') ||
                         pg_catalog.setweight(pg_catalog.to_tsvector('simple'::regconfig, coalesce(description, '')), 'B') ||
                         pg_catalog.setweight(pg_catalog.to_tsvector('simple'::regconfig, coalesce(city, '')), 'C')
                       ) stored,
  -- Lower-cased text for pg_trgm infix matches (Arabic words carry attached prefixes).
  search_text          text generated always as (pg_catalog.lower(title || ' ' || coalesce(city, ''))) stored,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  constraint products_digital_is_dalil_iap check (
    (kind = 'digital') = (seller_id is null and app_store_product_id is not null)
  ),
  constraint products_non_digital_has_seller check (
    kind = 'digital' or (seller_id is not null and app_store_product_id is null)
  ),
  constraint products_stock_physical_only check (kind = 'physical' or stock is null),
  constraint products_seller_categories check (
    kind = 'digital' or category not in ('arTours', 'guides', 'subscription')
  )
);

comment on table public.products is 'Store items (API.md Product). digital = Dalil-only IAP; physical / experience = Business sellers.';
comment on column public.products.price_minor is 'Minor units of currency (1 JOD = 1000). Display-only for digital items.';

-- FKs
create index if not exists products_seller_feed_idx on public.products (seller_id, created_at desc, id desc);
create index if not exists products_place_id_idx on public.products (place_id) where place_id is not null;
create index if not exists products_currency_idx on public.products (currency);
-- Browse sorts / filters over the active catalogue (API.md §7.2)
create index if not exists products_active_newest_idx on public.products (created_at desc, id desc) where is_active;
create index if not exists products_active_price_idx on public.products (price_minor, id) where is_active;
create index if not exists products_active_rating_idx on public.products (rating desc, id desc) where is_active;
create index if not exists products_active_popularity_idx on public.products (popularity desc, id desc) where is_active;
create index if not exists products_kind_idx on public.products (kind, created_at desc, id desc) where is_active;
create index if not exists products_category_idx on public.products (category, created_at desc, id desc) where is_active;
create index if not exists products_city_idx on public.products (pg_catalog.lower(city)) where is_active;
create index if not exists products_search_idx on public.products using gin (search_vector);
create index if not exists products_search_trgm_idx on public.products using gin (search_text extensions.gin_trgm_ops);

-- ---------------------------------------------------------------------------------------------
-- Validation (SellerController.normalizeAndValidate): friendly 422s before the CHECKs fire.
-- ---------------------------------------------------------------------------------------------
create or replace function private.validate_product()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_url text;
begin
  new.title       := pg_catalog.btrim(new.title);
  new.description := pg_catalog.btrim(coalesce(new.description, ''));
  new.currency    := pg_catalog.upper(pg_catalog.btrim(new.currency));
  new.city        := nullif(pg_catalog.btrim(new.city), '');
  new.image_urls  := coalesce(new.image_urls, '{}');

  if new.seller_id is not null then
    if new.kind = 'digital' then
      perform private.raise_api('validation_failed', 'Digital items are sold only by Dalil via In-App Purchase.');
    end if;
    if new.category in ('arTours', 'guides', 'subscription') then
      perform private.raise_api('validation_failed',
        pg_catalog.format('Category ''%s'' is reserved for Dalil digital items.', new.category));
    end if;
    if new.app_store_product_id is not null then
      perform private.raise_api('validation_failed', 'Seller items cannot have an App Store product id.');
    end if;
  end if;
  if new.title = '' then
    perform private.raise_api('validation_failed', 'title must not be empty.');
  end if;
  if not exists (select 1 from public.store_currencies c where c.code = new.currency) then
    perform private.raise_api('validation_failed', (
      select 'currency must be one of ' || pg_catalog.string_agg(c.code, ', ' order by c.code) || '.'
      from public.store_currencies c));
  end if;
  if new.stock is not null and new.kind <> 'physical' then
    perform private.raise_api('validation_failed', 'stock applies to physical products only.');
  end if;
  if new.stock is not null and (new.stock < 0 or new.stock > 1000000) then
    perform private.raise_api('validation_failed', 'stock must be between 0 and 1000000.');
  end if;
  if pg_catalog.cardinality(new.image_urls) > 8 then
    perform private.raise_api('validation_failed', 'imageURLs must contain at most 8 images.');
  end if;
  foreach v_url in array new.image_urls loop
    if v_url is null or pg_catalog.btrim(v_url) = '' or pg_catalog.char_length(v_url) > 2048 then
      perform private.raise_api('validation_failed', 'imageURLs must be non-empty strings of at most 2048 characters.');
    end if;
  end loop;
  if new.place_id is not null and not exists (select 1 from public.places p where p.id = new.place_id) then
    perform private.raise_api('validation_failed', 'placeId does not reference an existing place.');
  end if;
  return new;
end;
$$;
revoke execute on function private.validate_product() from public;

drop trigger if exists products_validate on public.products;
create trigger products_validate
  before insert or update of kind, category, seller_id, title, description, price_minor, currency,
                             image_urls, stock, app_store_product_id, place_id, city
  on public.products
  for each row execute function private.validate_product();

drop trigger if exists products_set_updated_at on public.products;
create trigger products_set_updated_at
  before update on public.products
  for each row execute function private.set_updated_at();

-- SellerProfile.productCount: active listings. PostgREST computed field (select=*,product_count).
create or replace function public.product_count(p_seller public.seller_profiles)
returns integer
language sql
stable
set search_path = ''
as $$
  select pg_catalog.count(*)::integer from public.products pr where pr.seller_id = p_seller.id and pr.is_active
$$;
revoke execute on function public.product_count(public.seller_profiles) from public, anon, authenticated;
grant execute on function public.product_count(public.seller_profiles) to anon, authenticated, service_role;

-- ---------------------------------------------------------------------------------------------
-- Grants and RLS
-- ---------------------------------------------------------------------------------------------
alter table public.products enable row level security;

revoke all on public.products from anon, authenticated;
grant all on public.products to service_role;
grant select on public.products to anon, authenticated;
-- No rating / review_count / app_store_product_id: Dalil-owned. seller_id only on insert.
grant insert (seller_id, kind, category, title, description, price_minor, currency, image_urls,
              stock, place_id, city, is_active)
  on public.products to authenticated;
grant update (kind, category, title, description, price_minor, currency, image_urls, stock,
              place_id, city, is_active)
  on public.products to authenticated;

drop policy if exists products_select on public.products;
create policy products_select on public.products
  for select to anon, authenticated using (true);

-- Business user, own seller profile only (API.md §7.3: 403 otherwise).
drop policy if exists products_insert_own_seller on public.products;
create policy products_insert_own_seller on public.products
  for insert to authenticated
  with check (
    seller_id in (select sp.id from public.seller_profiles sp where sp.user_id = (select auth.uid()))
    and (select private.current_user_role()) = 'business'
  );

drop policy if exists products_update_own_seller on public.products;
create policy products_update_own_seller on public.products
  for update to authenticated
  using (seller_id in (select sp.id from public.seller_profiles sp where sp.user_id = (select auth.uid())))
  with check (
    seller_id in (select sp.id from public.seller_profiles sp where sp.user_id = (select auth.uid()))
    and (select private.current_user_role()) = 'business'
  );

commit;
