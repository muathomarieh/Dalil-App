-- Dalil: production reference data. Hosted Supabase never runs supabase/seeds, so every row the
-- API needs in production lives here (the sql-database-design "reference/lookup rows" exception):
--   1. the achievements catalog (12 attractions, common, 100 XP), formerly seeds/01_core.sql;
--   2. the canonical 6-product App Store catalog (API.md §7.6, mirrored by Dalil.storekit,
--      CommerceSampleData and PreviewAppStoreClient), formerly section 1 of seeds/02_store.sql.
--      Without it apple-entitlements / app-store-notifications answer 422 (unknown product).
-- store_currencies and the store_settings singleton are already inserted by
-- 20261120001000_store_settings_and_helpers.sql.
--
-- Not here: places, AR experiences and demo users / sellers / listings (content or dev-only; they
-- stay in seeds). Digital products link to a place by slug; on a fresh database the place does not
-- exist yet, so place_id stays null until the content load runs the backfill in seeds/02_store.sql.
--
-- Idempotent: upserts by natural key (achievements.slug, products.app_store_product_id), values
-- byte-for-byte those of the former seeds. This migration is now the single source of truth; the
-- seeds no longer insert these rows. Change them with a new migration, never by editing this one.

begin;

-- 1. Achievements: one per attraction (common, 100 XP), as in the server seed ------------------
insert into public.achievements (slug, title, description, image_url, rarity, xp_reward)
select trim(both '-' from regexp_replace(lower(name), '[^a-z0-9]+', '-', 'g')), name, 'Visit ' || name || '.', '', 'common', 100
from unnest(array[
  'Petra', 'Dead Sea', 'Jerash', 'Wadi Rum', 'Aqaba', 'Amman Citadel',
  'Mount Nebo', 'Madaba', 'Dana Biosphere Reserve', 'Ajloun Castle',
  'Umm Qais', 'Kerak Castle'
]) as name
on conflict (slug) do update set
  title = excluded.title, description = excluded.description, image_url = excluded.image_url,
  rarity = excluded.rarity, xp_reward = excluded.xp_reward;

-- 2. Dalil digital items (sold only via In-App Purchase). Prices are JOD minor units, display-only.
insert into public.products (id, kind, category, seller_id, app_store_product_id, title, description,
                             price_minor, currency, image_urls, stock, place_id, city, is_active)
select v.id::uuid, 'digital', v.category, null, v.app_store_product_id, v.title, v.description,
       v.price_minor, 'JOD', v.images, null,
       (select p.id from public.places p where p.slug = v.place_slug), v.city, true
from (values
  ('3eb95b0b-dedb-444b-847a-3325900134d0', 'com.dalil.ar.petra.premium', 'arTours', 'Petra Premium AR Tour',
   'Unlock every AR reconstruction along the Siq and at Al-Khazneh, with narrated history.',
   2990::bigint, array['petra5', 'gate_for_petra'], 'petra', 'Petra'),
  ('c5f0a2e4-3b8d-4f61-9a7e-2d4c6b8e1f03', 'com.dalil.ar.jerash.premium', 'arTours', 'Jerash Time Travel AR',
   'Chariots race in the Hippodrome and traders fill the Oval Plaza, overlaid on the ruins in front of you.',
   2490::bigint, array['gate_for_petra'], null, 'Jerash'),
  ('f4d92de1-91be-4d80-800a-dc27a70a1987', 'com.dalil.guide.amman.food', 'guides', 'Amman Food Guide',
   '40 hand-picked spots from Rainbow Street falafel to downtown knafeh, with offline maps.',
   1990::bigint, array['petra6'], null, 'Amman'),
  ('9a3e7c51-6d2f-4b8a-8e15-7f0b3c9d2a64', 'com.dalil.guide.wadirum.nightsky', 'guides', 'Wadi Rum Night Sky Guide',
   'Point your phone at the desert sky to name the stars the Bedouin have navigated by for centuries.',
   1490::bigint, array['Siq'], null, 'Wadi Rum'),
  ('1ebaee36-7dfb-4227-be5e-5fa27cf9ab2a', 'com.dalil.cosmetic.frame.golden', 'cosmetics', 'Golden Profile Frame',
   'A golden Nabataean frame for your Dalil profile picture.',
   990::bigint, array['gate_for_petra'], null, null),
  ('fa2d344f-72aa-4e7a-b1c7-58afbb19c77b', 'com.dalil.pro.monthly', 'subscription', 'Dalil Pro (Monthly)',
   'Auto-renewing monthly subscription: all premium AR tours and city guides while subscribed.',
   3990::bigint, array['augmented-reality'], null, null)
) as v(id, app_store_product_id, category, title, description, price_minor, images, place_slug, city)
on conflict (app_store_product_id) do update set
  kind = excluded.kind,
  category = excluded.category,
  title = excluded.title,
  description = excluded.description,
  price_minor = excluded.price_minor,
  currency = excluded.currency,
  image_urls = excluded.image_urls,
  -- Never unlink a place the content load already attached.
  place_id = coalesce(excluded.place_id, public.products.place_id),
  city = excluded.city,
  is_active = true;

commit;
