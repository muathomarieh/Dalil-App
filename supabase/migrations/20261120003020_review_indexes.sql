-- Review fix: indexes and columns no query uses (see docs/database/REVIEW.md). Every index costs
-- write time and storage; each one dropped here matches no query of the app, an RPC or a policy.
--
--   products_city_idx (lower(city))  the app filters `city=ilike.<value>`; ILIKE cannot use a btree
--                                    on lower(city). Replaced by a trigram GIN, which serves ILIKE.
--   products_active_rating_idx       the `rating` sort orders by `popularity` (rating x reviewCount),
--                                    already served by products_active_popularity_idx.
--   products.search_text + products_search_trgm_idx
--                                    no RPC or client filter reads them (products use the
--                                    search_vector prefix FTS only). A future search_products RPC
--                                    adds them back with its query.
--   places_lat_lng_idx               no bounding-box / geo query exists (the server never had one).

begin;

drop index if exists public.products_city_idx;
create index if not exists products_city_trgm_idx
  on public.products using gin (city extensions.gin_trgm_ops) where is_active;

drop index if exists public.products_active_rating_idx;

drop index if exists public.products_search_trgm_idx;
alter table public.products drop column if exists search_text;

drop index if exists public.places_lat_lng_idx;

commit;
