-- Content load for the LIVE project (2026-12-04): real photos for the three places.
--
-- Sets places.images for petra, qusayr-amra and qasr-kharana to object paths in the public
-- `place-images` bucket (the app turns a path into its public URL; the first image is the card /
-- hero image). Files, sources and licences: art/place-images/ and art/place-images/CREDITS.md.
--
-- Run AFTER uploading the nine files to `place-images` at exactly these paths (as an admin, in the
-- dashboard). Run as the postgres / service role (SQL editor). Idempotent: safe to re-run.
-- It ABORTS (nothing changes) if any referenced object is missing from storage.objects, or if one
-- of the three places does not exist.

begin;

create temporary table _place_images (slug text primary key, images text[] not null) on commit drop;
insert into _place_images (slug, images) values
  ('petra',        array['petra/petra-monastery.jpg', 'petra/petra-royal-tombs.jpg', 'petra/petra-siq.jpg']),
  ('qusayr-amra',  array['qusayr-amra/qusayr-amra-exterior.jpg', 'qusayr-amra/qusayr-amra-dome-zodiac.jpg',
                         'qusayr-amra/qusayr-amra-desert-view.jpg']),
  ('qasr-kharana', array['qasr-kharana/qasr-kharana-exterior.jpg', 'qasr-kharana/qasr-kharana-courtyard.jpg',
                         'qasr-kharana/qasr-kharana-facade.jpg']);

do $$
declare
  v_missing text;
begin
  select string_agg(u.path, ', ' order by u.path) into v_missing
  from _place_images pi
  cross join lateral unnest(pi.images) as u(path)
  where not exists (select 1 from storage.objects o where o.bucket_id = 'place-images' and o.name = u.path);
  if v_missing is not null then
    raise exception 'place-images: missing objects, upload them first: %', v_missing;
  end if;

  select string_agg(pi.slug, ', ') into v_missing
  from _place_images pi
  where not exists (select 1 from public.places p where p.slug = pi.slug);
  if v_missing is not null then
    raise exception 'places not found: % (run 20261202_focus_three_places.sql first)', v_missing;
  end if;
end
$$;

update public.places p
set images = pi.images
from _place_images pi
where p.slug = pi.slug
  and p.images is distinct from pi.images;

commit;

-- Check: select slug, images[1] from public.places order by slug;  -> 3 rows, one hero path each.
