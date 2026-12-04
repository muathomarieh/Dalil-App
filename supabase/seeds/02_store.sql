-- Dalil Store seed: port of server/Sources/App/Features/Store/StoreSeed.swift. Idempotent.
-- Prices are JOD minor units (1 JOD = 1000). Images are iOS asset-catalog names, like the places.
--
-- Section 1 (digital catalog): the canonical 6-product App Store catalog (API.md §7.6, mirrored by
-- Dalil/Resources/Dalil.storekit, CommerceSampleData and PreviewAppStoreClient; DalilTests/ContractTests
-- enforces they match) is reference data in migration 20261120002000_reference_data.sql, so hosted
-- projects get it without seeds. Section 1 here only links it to seeded places (also prod-safe).
--
-- Section 2 (demo marketplace) is LOCAL / STAGING ONLY: the payment provider switched to `mock`,
-- three more demo Business accounts and the four demo sellers with 16 listings.
--   business@dalil.dev  a0000000-0000-4000-8000-000000000002 (from 01_core.sql) -> Wadi Musa Silver Workshop
--   madaba@dalil.dev    a0000000-0000-4000-8000-000000000003                     -> Madaba Mosaic Studio
--   deadsea@dalil.dev   a0000000-0000-4000-8000-000000000004                     -> Dead Sea Cosmetics Co-op
--   wadirum@dalil.dev   a0000000-0000-4000-8000-000000000005                     -> Wadi Rum Camp & Tours
-- Password DalilDemo123! (on real Supabase; same mechanism as 01_core.sql).
-- Re-seeding updates content but never resets stock or is_active, so demo orders survive.

begin;

-- =============================================================================================
-- Section 1: Dalil digital items (sold only via In-App Purchase)
-- =============================================================================================
-- The 6 rows are reference data, inserted by migration 20261120002000_reference_data.sql (the single
-- source of truth). Here only the content link: a digital item tied to a place gets its place_id
-- once that place exists. Safe to run on production after a places content load.
update public.products pr
set place_id = pl.id
from (values ('com.dalil.ar.petra.premium', 'petra')) as v(app_store_product_id, place_slug)
join public.places pl on pl.slug = v.place_slug
where pr.app_store_product_id = v.app_store_product_id
  and pr.place_id is distinct from pl.id;

-- =============================================================================================
-- Section 2: demo marketplace (local / staging only)
-- =============================================================================================
update private.store_settings set payment_provider = 'mock' where id;

-- Three more demo Business accounts (the trigger creates their profiles as role business).
insert into auth.users (id, email, raw_user_meta_data, raw_app_meta_data, email_confirmed_at)
select v.id, v.email, v.meta, '{"provider": "email", "providers": ["email"]}'::jsonb, now()
from (values
  ('a0000000-0000-4000-8000-000000000003'::uuid, 'madaba@dalil.dev',
   '{"displayName": "Madaba Mosaic Studio", "userType": "Business"}'::jsonb),
  ('a0000000-0000-4000-8000-000000000004'::uuid, 'deadsea@dalil.dev',
   '{"displayName": "Dead Sea Cosmetics Co-op", "userType": "Business"}'::jsonb),
  ('a0000000-0000-4000-8000-000000000005'::uuid, 'wadirum@dalil.dev',
   '{"displayName": "Wadi Rum Camp & Tours", "userType": "Business"}'::jsonb)
) as v(id, email, meta)
where not exists (select 1 from auth.users u where u.id = v.id or u.email = v.email);

-- Real Supabase only: password + GoTrue bookkeeping (guarded like 01_core.sql, so the shim works).
do $$
declare
  ids constant uuid[] := array['a0000000-0000-4000-8000-000000000003', 'a0000000-0000-4000-8000-000000000004',
                               'a0000000-0000-4000-8000-000000000005']::uuid[];
  col record;
begin
  if exists (select 1 from information_schema.columns
             where table_schema = 'auth' and table_name = 'users' and column_name = 'encrypted_password') then
    execute $q$
      update auth.users
         set encrypted_password = extensions.crypt('DalilDemo123!', extensions.gen_salt('bf'))
       where id = any($1) and coalesce(encrypted_password, '') = ''
    $q$ using ids;
  end if;

  for col in
    select c.column_name, v.val
    from (values ('instance_id', '00000000-0000-0000-0000-000000000000'),
                 ('aud', 'authenticated'), ('role', 'authenticated'),
                 ('confirmation_token', ''), ('recovery_token', ''),
                 ('email_change_token_new', ''), ('email_change', ''),
                 ('email_change_token_current', ''), ('reauthentication_token', ''))
         as v(name, val)
    join information_schema.columns c
      on c.table_schema = 'auth' and c.table_name = 'users' and c.column_name = v.name
    where c.is_generated = 'NEVER'
  loop
    execute format('update auth.users set %I = $2::%s where id = any($1) and %I is null',
                   col.column_name,
                   case when col.column_name = 'instance_id' then 'uuid' else 'text' end,
                   col.column_name)
      using ids, col.val;
  end loop;

  if to_regclass('auth.identities') is not null then
    execute $q$
      insert into auth.identities (provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
      select u.id::text, u.id,
             jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
             'email', now(), now(), now()
      from auth.users u
      where u.id = any($1)
        and not exists (select 1 from auth.identities i where i.user_id = u.id and i.provider = 'email')
    $q$ using ids;
  end if;
end
$$;

-- Seller profiles (stable ids from the server seed).
insert into public.seller_profiles (id, user_id, store_name, bio, city, logo_url, cover_url, rating, review_count, is_verified)
select v.id::uuid, v.user_id::uuid, v.store_name, v.bio, v.city, v.logo, v.cover, v.rating, v.review_count, v.is_verified
from (values
  ('db43f9ba-d2de-414a-9006-611fe001458a', 'a0000000-0000-4000-8000-000000000002', 'Wadi Musa Silver Workshop',
   'Family silversmiths at the gate of Petra since 1987. Every piece is hand-made in Wadi Musa.',
   'Petra', 'petra-treasury-camels', 'petra-monastery-above', 4.8, 214, true),
  ('5c042fc9-afeb-4953-b1e1-410c30e43187', 'a0000000-0000-4000-8000-000000000003', 'Madaba Mosaic Studio',
   'Mosaic artisans from the City of Mosaics, keeping the Byzantine craft alive stone by stone.',
   'Madaba', 'petra-monastery-cave-frame', 'petra-monastery-above', 4.9, 180, true),
  ('aed71560-686e-483b-9da6-7bcfd80c73b5', 'a0000000-0000-4000-8000-000000000004', 'Dead Sea Cosmetics Co-op',
   'A women-led co-operative from Sweimeh making mineral skincare with Dead Sea mud and salt.',
   'Dead Sea', 'art:sea:drop.fill', 'art:sea:water.waves', 4.6, 320, false),
  ('67466ebe-62e7-4589-9a5c-1b66c3b6836a', 'a0000000-0000-4000-8000-000000000005', 'Wadi Rum Camp & Tours',
   'Zalabia Bedouin guides. Jeep tours, camel treks and nights under the desert stars.',
   'Wadi Rum', 'dalil-compass-mark', 'petra-monastery-above', 4.7, 410, true)
) as v(id, user_id, store_name, bio, city, logo, cover, rating, review_count, is_verified)
where exists (select 1 from public.profiles p where p.id = v.user_id::uuid)
on conflict (user_id) do update set
  store_name = excluded.store_name,
  bio = excluded.bio,
  city = excluded.city,
  logo_url = excluded.logo_url,
  cover_url = excluded.cover_url,
  rating = excluded.rating,
  review_count = excluded.review_count,
  is_verified = excluded.is_verified;

-- Seller listings: physical goods and experiences only. Stock / is_active only on first insert.
insert into public.products (id, kind, category, seller_id, title, description, price_minor, currency,
                             image_urls, stock, place_id, city, rating, review_count, is_active)
select v.id::uuid, v.kind, v.category, sp.id, v.title, v.description, v.price_minor, 'JOD',
       v.images, v.stock, (select p.id from public.places p where p.slug = v.place_slug), v.city,
       v.rating, v.review_count, true
from (values
  -- Wadi Musa Silver Workshop
  ('db43f9ba-d2de-414a-9006-611fe001458a', '7260a1fe-2e7c-4546-8285-e6d75dbafe87', 'physical', 'souvenirs',
   'Nabataean Sun Pendant', 'Sterling silver pendant inspired by Nabataean sun motifs, 2.5 cm.',
   35000::bigint, array['petra-treasury-camels'], 12, 'petra', 'Petra', 4.9, 61),
  ('db43f9ba-d2de-414a-9006-611fe001458a', '6d65d2a1-3f84-4faf-89da-a0a741ade3b1', 'physical', 'crafts',
   'Treasury Façade Ring', 'Hand-engraved silver ring showing the façade of Al-Khazneh.',
   28000::bigint, array['petra-monastery-cave-frame'], 8, 'petra', 'Petra', 4.7, 38),
  ('db43f9ba-d2de-414a-9006-611fe001458a', 'f7d5590a-180d-4301-a617-58a52add43ea', 'physical', 'crafts',
   'Silver Filigree Earrings', 'Delicate Bedouin-style filigree, sterling silver.',
   22000::bigint, array['petra-monastery-above'], 15, null, 'Petra', 4.6, 27),
  ('db43f9ba-d2de-414a-9006-611fe001458a', 'dd0c10fc-d1ba-4d2f-8aeb-253033bc254a', 'experience', 'workshops',
   'Silversmithing Workshop (2 h)', 'Make your own silver charm with our master silversmith. Tea included.',
   45000::bigint, array['petra-treasury-camels', 'dalil-compass-mark'], null, 'petra', 'Petra', 4.9, 88),
  -- Madaba Mosaic Studio
  ('5c042fc9-afeb-4953-b1e1-410c30e43187', '551ce075-24f9-4a9f-997a-3ba3c050d3d8', 'physical', 'crafts',
   'Tree of Life Mosaic (30 cm)', 'Hand-set natural stone mosaic, framed and ready to hang.',
   65000::bigint, array['petra-monastery-cave-frame'], 5, null, 'Madaba', 4.9, 44),
  ('5c042fc9-afeb-4953-b1e1-410c30e43187', '82ded75a-8e11-4588-abaa-177fa84aae58', 'physical', 'souvenirs',
   'Madaba Map Coaster Set', 'Four stone coasters featuring details of the 6th-century Madaba Map.',
   12000::bigint, array['petra-monastery-above'], 40, null, 'Madaba', 4.5, 73),
  ('5c042fc9-afeb-4953-b1e1-410c30e43187', 'a8a615eb-e0e6-4052-be4b-3370e265d8e0', 'experience', 'workshops',
   'Mosaic-Making Workshop', 'Three hours in the studio — leave with your own 15 cm mosaic.',
   30000::bigint, array['petra-monastery-cave-frame', 'petra-treasury-camels'], null, null, 'Madaba', 4.8, 52),
  -- Dead Sea Cosmetics Co-op
  ('aed71560-686e-483b-9da6-7bcfd80c73b5', 'e032cee8-7b17-4bdf-bada-ffa67dcc0206', 'physical', 'cosmetics',
   'Dead Sea Mud Mask (250 g)', 'Pure black mineral mud, nothing added.',
   8500::bigint, array['art:sea:water.waves'], 100, null, 'Dead Sea', 4.6, 140),
  ('aed71560-686e-483b-9da6-7bcfd80c73b5', '8f69803e-c473-47f7-8275-eae0f665700f', 'physical', 'cosmetics',
   'Mineral Salt Scrub', 'Dead Sea salt with olive oil and lavender, 300 g.',
   9500::bigint, array['art:sea:water.waves'], 80, null, 'Dead Sea', 4.5, 96),
  ('aed71560-686e-483b-9da6-7bcfd80c73b5', '5d9e1e75-67f5-483a-814d-6f419c7db5c3', 'physical', 'souvenirs',
   'Dead Sea Gift Box', 'Mud mask, salt scrub and olive-oil soap in a hand-woven box.',
   24000::bigint, array['art:sea:water.waves'], 25, null, 'Dead Sea', 4.7, 58),
  ('aed71560-686e-483b-9da6-7bcfd80c73b5', '89c1090d-e56b-45ff-8017-230d37c0ab60', 'experience', 'tours',
   'Float & Mud Spa Morning', 'Private beach access, guided mud ritual and a fresh-water shower.',
   40000::bigint, array['art:sea:water.waves'], null, null, 'Dead Sea', 4.4, 35),
  -- Wadi Rum Camp & Tours
  ('67466ebe-62e7-4589-9a5c-1b66c3b6836a', '059a76bc-a2e7-4d70-b03a-93a28f557860', 'experience', 'tours',
   'Full-Day Jeep Tour', 'Lawrence''s Spring, Khazali Canyon and the red dunes, lunch included.',
   85000::bigint, array['dalil-compass-mark', 'petra-monastery-above'], null, null, 'Wadi Rum', 4.8, 190),
  ('67466ebe-62e7-4589-9a5c-1b66c3b6836a', '8f1540e2-5911-4234-9168-af8d599ee414', 'experience', 'tours',
   'Bedouin Camp Overnight', 'Zarb dinner cooked in the sand, fire-side music and a desert tent.',
   120000::bigint, array['petra-monastery-above'], null, null, 'Wadi Rum', 4.9, 155),
  ('67466ebe-62e7-4589-9a5c-1b66c3b6836a', 'aba74d90-7034-41d8-b677-fa6e99d1f48b', 'experience', 'tours',
   'Sunset Camel Trek', 'Two hours by camel to the best sunset ridge in the valley.',
   35000::bigint, array['dalil-compass-mark'], null, null, 'Wadi Rum', 4.6, 77),
  ('67466ebe-62e7-4589-9a5c-1b66c3b6836a', '2cb24a3a-821d-453c-b8fc-ba016dc1d440', 'physical', 'souvenirs',
   'Bedouin Coffee Set', 'Brass dallah and four finjan cups, with cardamom coffee.',
   18000::bigint, array['petra-treasury-camels'], 20, null, 'Wadi Rum', 4.5, 41),
  ('67466ebe-62e7-4589-9a5c-1b66c3b6836a', '0b6a1ffa-df71-4c17-bdee-05db5707093e', 'experience', 'tours',
   'Petra by Night Guided Walk', 'Candle-lit Siq walk to the Treasury with a Bedouin storyteller.',
   30000::bigint, array['dalil-compass-mark', 'petra-monastery-cave-frame'], null, 'petra', 'Petra', 4.7, 120)
) as v(seller_id, id, kind, category, title, description, price_minor, images, stock, place_slug, city, rating, review_count)
join public.seller_profiles sp on sp.id = v.seller_id::uuid
on conflict (id) do update set
  kind = excluded.kind,
  category = excluded.category,
  seller_id = excluded.seller_id,
  title = excluded.title,
  description = excluded.description,
  price_minor = excluded.price_minor,
  currency = excluded.currency,
  image_urls = excluded.image_urls,
  place_id = excluded.place_id,
  city = excluded.city,
  rating = excluded.rating,
  review_count = excluded.review_count;

commit;
