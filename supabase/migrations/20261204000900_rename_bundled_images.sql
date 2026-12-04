-- Dalil: rename the bundled image asset names stored in rows (2026-12-04).
--
-- The iOS asset catalog renamed its photos to kebab-case names of what they show, and dropped two
-- placeholder graphics. Rows that still hold an old name would render the "missing image"
-- placeholder, so this rewrites them (migration 20261120002000_reference_data.sql must not be
-- edited, and the live store catalog was inserted by it):
--
--   petra5          -> petra-monastery-above       (Ad-Deir seen from above)
--   petra6          -> petra-treasury-camels       (Al-Khazneh with camels in front)
--   gate_for_petra  -> petra-monastery-cave-frame  (Ad-Deir framed by a cave opening)
--   siq, Siq        -> dalil-compass-mark          (the compass app mark; it never showed the Siq)
--   DeadSea         -> art:sea:water.waves         (asset deleted; StoreImage draws the placeholder)
--                      seller logos: art:sea:drop.fill
--
-- Touches places.images, products.image_urls and seller_profiles.logo_url / cover_url. Order-line
-- snapshots (order_items.image_url) are immutable history and stay as they are.
-- Idempotent: a second run finds no old names.

begin;

create temporary table _image_renames (old_name text primary key, new_name text not null) on commit drop;
insert into _image_renames (old_name, new_name) values
  ('petra5',         'petra-monastery-above'),
  ('petra6',         'petra-treasury-camels'),
  ('gate_for_petra', 'petra-monastery-cave-frame'),
  ('siq',            'dalil-compass-mark'),
  ('Siq',            'dalil-compass-mark'),
  ('DeadSea',        'art:sea:water.waves');

update public.places p
set images = (
  select coalesce(array_agg(coalesce(r.new_name, u.name) order by u.ord), '{}')
  from unnest(p.images) with ordinality as u(name, ord)
  left join _image_renames r on r.old_name = u.name
)
where p.images && (select array_agg(old_name) from _image_renames);

update public.products p
set image_urls = (
  select coalesce(array_agg(coalesce(r.new_name, u.name) order by u.ord), '{}')
  from unnest(p.image_urls) with ordinality as u(name, ord)
  left join _image_renames r on r.old_name = u.name
)
where p.image_urls && (select array_agg(old_name) from _image_renames);

update public.seller_profiles s
set logo_url = case when s.logo_url = 'DeadSea' then 'art:sea:drop.fill'
                    else coalesce((select r.new_name from _image_renames r where r.old_name = s.logo_url), s.logo_url) end,
    cover_url = coalesce((select r.new_name from _image_renames r where r.old_name = s.cover_url), s.cover_url)
where s.logo_url in (select old_name from _image_renames)
   or s.cover_url in (select old_name from _image_renames);

commit;
