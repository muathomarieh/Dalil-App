-- Dalil core seed: places and AR experiences (content, mirrors
-- server/Sources/App/Core/Commands/SeedCommand.swift and the iOS SampleData) plus the two dev
-- demo accounts. Idempotent (upserts by slug / fixed id). LOCAL / STAGING ONLY for the demo users.
-- The achievements catalog is reference data and lives in migration 20261120002000_reference_data.sql.
-- Places / AR experiences are content: production needs a separate content load (NOTES_CORE.md).
--
-- Fixed ids
--   places:   petra    7782cc42-6029-4891-99a4-ae9b14eebc34
--             siq      76211455-2af2-49f2-9746-a182d3b15831
--             dead-sea 0e721471-a968-46b2-a4fc-07147a85dc40
--             qusayr-amra  ef8ae5dd-5374-43b6-b242-c1975885bc26
--             qasr-kharana 0d2e1e37-39cb-4b01-b327-4eff3351f2a1
--   ar:       petra-treasury 68b12c1a-98d0-43bc-b3de-f81bf53c0cca
--             qusayr-amra    be83aac6-69fb-40ee-bd5c-83ab0d3cfad2  (remote: ar-models/qusayr-amra.usdz)
--             qasr-kharana   a319426c-eff5-46e7-86a2-fc5f0712ab7c  (remote: ar-models/qasr-kharana.usdz)
--   users:    traveler@dalil.dev  a0000000-0000-4000-8000-000000000001  (Traveler)
--             business@dalil.dev  a0000000-0000-4000-8000-000000000002  (Business; the Store seed
--                                 creates its seller profile db43f9ba-d2de-414a-9006-611fe001458a)
--   post:     "Sunrise at the Treasury" b0000000-0000-4000-8000-000000000001
--
-- Passwords: demo password is DalilDemo123!. On real Supabase (local CLI stack or hosted) the
-- DO block below writes auth.users.encrypted_password with bcrypt (extensions.crypt) plus an
-- auth.identities row, so email/password sign-in works. The plain-Postgres verification shim has no
-- password column, so there it only creates the rows; set passwords via Supabase Auth if needed.
-- Image names must match Dalil/Resources/Images.xcassets exactly (case-sensitive).

begin;

-- Places ------------------------------------------------------------------------------------
insert into public.places (id, slug, name, subtitle, description, latitude, longitude, address, city,
                           category, images, rating, review_count, key_facts, opening_hours, pricing, accessibility)
select v.id, v.slug, v.name, v.subtitle, v.description, v.latitude, v.longitude, v.address, v.city,
       v.category, v.images, v.rating, v.review_count, v.key_facts, h.hours, v.pricing, v.accessibility
from (values
  ('7782cc42-6029-4891-99a4-ae9b14eebc34'::uuid, 'petra', 'Petra', 'The Rose City',
   'An ancient Nabataean city carved into rose-coloured sandstone cliffs in southern Jordan.',
   30.3285, 35.4444, 'Wadi Musa', 'Petra', 'historical', array['petra5', 'gate_for_petra', 'petra6'],
   4.8, 12000, array['Built in the 5th century BCE', 'UNESCO World Heritage Site', 'One of the New 7 Wonders'],
   50, false),
  ('76211455-2af2-49f2-9746-a182d3b15831'::uuid, 'siq', 'The Siq', 'Gateway to Petra',
   'A narrow 1.2 km gorge that leads to Al-Khazneh, the Treasury.',
   30.3222, 35.4519, 'Wadi Musa', 'Petra', 'historical', array['siq'],
   4.7, 8400, array['1.2 km long', 'Walls up to 80 m high'],
   0, false),
  ('0e721471-a968-46b2-a4fc-07147a85dc40'::uuid, 'dead-sea', 'Dead Sea', 'The Lowest Point on Earth',
   'A salt lake 430 m below sea level, famous for effortless floating.',
   31.5590, 35.4732, 'Sweimeh', 'Dead Sea', 'natural', array['DeadSea'],
   4.6, 9100, array['430 m below sea level', 'Nearly 10× saltier than the ocean'],
   0, true),
  ('ef8ae5dd-5374-43b6-b242-c1975885bc26'::uuid, 'qusayr-amra', 'Qusayr Amra', 'The Painted Desert Castle',
   'An early 8th-century Umayyad bathhouse and hunting lodge in the eastern desert, famous for its frescoes of hunting scenes, musicians and a domed ceiling painted with the zodiac sky.',
   31.8019, 36.5867, 'Highway 40, Eastern Desert', 'Al-Azraq', 'historical', array[]::text[],
   0, 0, array['Built in the early 8th century', 'UNESCO World Heritage Site since 1985', 'One of the earliest painted skies on a dome'],
   1, false),
  ('0d2e1e37-39cb-4b01-b327-4eff3351f2a1'::uuid, 'qasr-kharana', 'Qasr Kharana', 'The Desert Fortress',
   'A square two-storey Umayyad castle with round corner towers, standing alone in the desert east of Amman. Its exact purpose is still debated: fort, caravan stop or meeting place for Bedouin leaders.',
   31.7290, 36.4630, 'Highway 40, Eastern Desert', 'Al-Kharanah', 'historical', array[]::text[],
   0, 0, array['Dated to before 710 CE by an inscription', 'About 60 rooms over two floors', '35 m square with round corner towers'],
   1, false)
) as v(id, slug, name, subtitle, description, latitude, longitude, address, city, category, images,
       rating, review_count, key_facts, pricing, accessibility)
cross join (
  select jsonb_object_agg(day, '{"isOpen": true, "openTime": "06:00", "closeTime": "18:00"}'::jsonb) as hours
  from unnest(array['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday']) as day
) h
on conflict (slug) do update set
  name = excluded.name, subtitle = excluded.subtitle, description = excluded.description,
  latitude = excluded.latitude, longitude = excluded.longitude, address = excluded.address,
  city = excluded.city, category = excluded.category, images = excluded.images,
  rating = excluded.rating, review_count = excluded.review_count, key_facts = excluded.key_facts,
  opening_hours = excluded.opening_hours, pricing = excluded.pricing, accessibility = excluded.accessibility;

-- AR experiences ----------------------------------------------------------------------------
-- Remote models live in the hosted project's public `ar-models` bucket (migration
-- 20261201000200_ar_models_bucket.sql), so local stacks load them from there too.
insert into public.ar_experiences (id, slug, place_id, title, subtitle, model_kind, model_reference, initial_size)
values ('68b12c1a-98d0-43bc-b3de-f81bf53c0cca', 'petra-treasury', '7782cc42-6029-4891-99a4-ae9b14eebc34',
        'Al-Khazneh', 'The Treasury of Petra', 'placeholder', null, 0.35),
       ('be83aac6-69fb-40ee-bd5c-83ab0d3cfad2', 'qusayr-amra', 'ef8ae5dd-5374-43b6-b242-c1975885bc26',
        'Qusayr Amra', 'The Painted Desert Castle', 'remote',
        'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/qusayr-amra.usdz', 0.4),
       ('a319426c-eff5-46e7-86a2-fc5f0712ab7c', 'qasr-kharana', '0d2e1e37-39cb-4b01-b327-4eff3351f2a1',
        'Qasr Kharana', 'The Desert Fortress', 'remote',
        'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/qasr-kharana.usdz', 0.4)
on conflict (slug) do update set
  place_id = excluded.place_id, title = excluded.title, subtitle = excluded.subtitle,
  model_kind = excluded.model_kind, model_reference = excluded.model_reference, initial_size = excluded.initial_size;

-- Achievements: reference data, inserted by migration 20261120002000_reference_data.sql (hosted
-- projects never run seeds). Nothing to do here; the traveler's grants below look them up by slug.

-- Demo users (dev only) ---------------------------------------------------------------------
-- The on_auth_user_created trigger creates profiles + user_settings from raw_user_meta_data.
insert into auth.users (id, email, raw_user_meta_data, raw_app_meta_data, email_confirmed_at)
select v.id, v.email, v.meta, '{"provider": "email", "providers": ["email"]}'::jsonb, now()
from (values
  ('a0000000-0000-4000-8000-000000000001'::uuid, 'traveler@dalil.dev',
   '{"displayName": "Demo Traveler", "userType": "Traveler"}'::jsonb),
  ('a0000000-0000-4000-8000-000000000002'::uuid, 'business@dalil.dev',
   '{"displayName": "Demo Business", "userType": "Business"}'::jsonb)
) as v(id, email, meta)
where not exists (select 1 from auth.users u where u.id = v.id or u.email = v.email);

-- Real Supabase only: password + GoTrue bookkeeping columns (guarded, so the shim also works).
do $$
declare
  ids constant uuid[] := array['a0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000002']::uuid[];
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

  -- GoTrue expects these to be set (empty strings, not NULL) for password sign-in to work.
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

-- Traveler: 2 achievements (XP credited by trigger: 200 XP -> level 2) and 1 post.
insert into public.user_achievements (user_id, achievement_id)
select 'a0000000-0000-4000-8000-000000000001'::uuid, a.id
from public.achievements a
where a.slug in ('petra', 'dead-sea')
  and exists (select 1 from public.profiles p where p.id = 'a0000000-0000-4000-8000-000000000001')
on conflict do nothing;

insert into public.posts (id, author_id, title, text, hashtags, category, place_id, location, image_paths)
select 'b0000000-0000-4000-8000-000000000001'::uuid, 'a0000000-0000-4000-8000-000000000001'::uuid,
       'Sunrise at the Treasury',
       'Walked the Siq before the crowds arrived — Al-Khazneh glowing pink at 6am is unreal.',
       array['Petra', 'Jordan'], 'historical', '7782cc42-6029-4891-99a4-ae9b14eebc34'::uuid,
       'Petra, Jordan', '{}'::text[]
where exists (select 1 from public.profiles p where p.id = 'a0000000-0000-4000-8000-000000000001')
on conflict (id) do nothing;

commit;
