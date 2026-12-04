-- Dalil core seed: places and AR experiences (content, mirrors
-- server/Sources/App/Core/Commands/SeedCommand.swift and the iOS SampleData) plus the two dev
-- demo accounts. Idempotent (upserts by slug / fixed id). LOCAL / STAGING ONLY for the demo users.
-- The achievements catalog is reference data and lives in migration 20261120002000_reference_data.sql.
-- Places / AR experiences are content: production needs a separate content load (NOTES_CORE.md).
--
-- Fixed ids
--   places:   petra        7782cc42-6029-4891-99a4-ae9b14eebc34
--             qusayr-amra  ef8ae5dd-5374-43b6-b242-c1975885bc26
--             qasr-kharana 0d2e1e37-39cb-4b01-b327-4eff3351f2a1
--   ar:       petra-treasury 68b12c1a-98d0-43bc-b3de-f81bf53c0cca  (remote: ar-models/petra-treasury.usdz)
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
-- Same rows as supabase/content/20261202_focus_three_places.sql (the live content load): keep the
-- two in sync. opening_hours holds the current season (Petra: winter 06:30-17:00); the seasonal
-- hours are spelled out in the description. Sources: content/SOURCES.md.
-- rating / review_count are derived from place_reviews since 20261204000300 (the trigger
-- places_derive_rating overwrites the values below with the real aggregate).
insert into public.places (id, slug, name, name_ar, subtitle, subtitle_ar, description, description_ar,
                           latitude, longitude, address, address_ar, city, city_ar, category, images,
                           rating, review_count, key_facts, key_facts_ar, opening_hours, pricing, accessibility)
values
  ('7782cc42-6029-4891-99a4-ae9b14eebc34'::uuid, 'petra', 'Petra', 'البتراء', 'The Rose City', 'المدينة الوردية',
   'Petra was the capital of the Nabataeans, Arab traders who carved temples, tombs and a theatre into the rose-coloured sandstone of southern Jordan and tamed scarce rainwater with dams, channels and cisterns. The way in follows the Siq, a narrow gorge about 1.2 km long that ends at the facade of Al-Khazneh, the Treasury. Beyond it lie the Street of Facades, the theatre, the Royal Tombs and the Colonnaded Street, and a long climb of rock-cut steps leads up to Ad-Deir, the Monastery. The site opens 06:00–18:00 in summer (2 March – 1 October) and 06:30–17:00 in winter. A one-day ticket costs 50 JD for foreign visitors who stay at least one night in Jordan (90 JD for same-day visitors); the Jordan Pass includes entry.',
   'كانت البتراء عاصمةَ الأنباط، وهم عربٌ تجّار نحتوا المعابد والمقابر والمسرح في الحجر الرملي الورديّ جنوبَ الأردن، وروَّضوا مياه الأمطار الشحيحة بالسدود والقنوات والصهاريج. يبدأ الطريق إليها عبر السيق، وهو شقٌّ صخريٌّ ضيّق يمتدّ نحو 1.2 كم وينتهي أمام واجهة الخزنة. وبعدها يمرّ الزائر بشارع الواجهات والمسرح والمقابر الملكية والشارع المعمَّد، ثم يصعد درجاتٍ منحوتةً في الصخر حتى يبلغ الدير. يُفتح الموقع من 06:00 إلى 18:00 صيفًا (من 2 آذار إلى 1 تشرين الأول)، ومن 06:30 إلى 17:00 شتاءً. تبلغ تذكرة اليوم الواحد للزوار الأجانب 50 دينارًا لمن يبيت ليلةً واحدةً على الأقل في الأردن (و90 دينارًا لزوار اليوم الواحد)، وتشمل بطاقة الأردن (Jordan Pass) رسوم الدخول.',
   30.3286, 35.4419, 'Wadi Musa, Ma''an Governorate', 'وادي موسى، محافظة معان', 'Petra', 'البتراء',
   'historical', array['petra/petra-monastery.jpg', 'petra/petra-royal-tombs.jpg', 'petra/petra-siq.jpg'], 4.8, 12000,
   array['Capital of the Nabataeans, annexed by Rome in 106 CE', 'UNESCO World Heritage Site since 1985', 'Named one of the New 7 Wonders of the World in 2007', 'Al-Khazneh''s facade is about 37 m high and 24 m wide', 'Reached through the Siq, a gorge about 1.2 km long'],
   array['عاصمة الأنباط، ضمّتها روما سنة 106 للميلاد', 'موقع تراث عالمي لدى اليونسكو منذ عام 1985', 'اختيرت إحدى عجائب الدنيا السبع الجديدة عام 2007', 'يبلغ ارتفاع واجهة الخزنة نحو 37 مترًا وعرضها نحو 24 مترًا', 'يُدخل إليها عبر السيق، وهو شقّ صخري طوله نحو 1.2 كم'],
   '{"monday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}, "tuesday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}, "wednesday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}, "thursday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}, "friday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}, "saturday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}, "sunday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}}'::jsonb,
   50, false),
  ('ef8ae5dd-5374-43b6-b242-c1975885bc26'::uuid, 'qusayr-amra', 'Qusayr Amra', 'قصير عمرة', 'The Painted Desert Castle', 'قصر الصحراء المزيَّن بالرسوم',
   'A small Umayyad bathhouse and audience hall in the eastern desert, built between about 723 and 743 CE, most likely by the prince al-Walid ibn Yazid before he became Caliph al-Walid II. Behind its plain limestone walls are rare early Islamic wall paintings: hunting scenes, musicians, dancers and craftsmen, the Six Kings panel of the rulers of the time, and, in the hot room of the bath, a dome painted with the constellations of the night sky. UNESCO listed it in 1985. Open daily 08:00–17:00 (often shorter in winter); entry is 3 JD for foreign visitors and is included in the Jordan Pass.',
   'حمّامٌ أمويٌّ صغير وقاعةُ استقبال في البادية الشرقية، بُني بين نحو عامَي 723 و743 للميلاد، والأرجح أنّ بانيه هو الأمير الوليد بن يزيد قبل أن يصبح الخليفة الوليد الثاني. وخلف جدرانه الحجرية البسيطة رسومٌ جداريةٌ نادرة من فجر الفن الإسلامي: مشاهد صيد وموسيقيون وراقصات وحِرفيّون، ولوحة الملوك الستة التي تصوّر حكّام ذلك العصر، وقبّةٌ في الغرفة الساخنة من الحمّام رُسمت عليها كوكبات السماء ليلًا. أدرجته اليونسكو على قائمة التراث العالمي عام 1985. يُفتح يوميًا من 08:00 إلى 17:00 (وكثيرًا ما يُغلق أبكر في الشتاء)، ورسم الدخول 3 دنانير للزوار الأجانب، ويشمله Jordan Pass.',
   31.8017, 36.5873, 'Highway 40, 21 km south-west of Al-Azraq', 'الطريق 40، على بُعد 21 كم جنوب غرب الأزرق', 'Al-Azraq', 'الأزرق',
   'historical', array['qusayr-amra/qusayr-amra-exterior.jpg', 'qusayr-amra/qusayr-amra-dome-zodiac.jpg', 'qusayr-amra/qusayr-amra-desert-view.jpg'], 0, 0,
   array['Built between about 723 and 743 CE', 'UNESCO World Heritage Site since 1985', 'Its dome shows about 35 constellations of the night sky', 'About 85 km east of Amman'],
   array['بُني بين نحو عامَي 723 و743 للميلاد', 'موقع تراث عالمي لدى اليونسكو منذ عام 1985', 'تُظهر قبّته نحو 35 كوكبةً من نجوم السماء', 'يبعد نحو 85 كم شرق عمّان'],
   '{"monday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "tuesday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "wednesday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "thursday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "friday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "saturday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "sunday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}}'::jsonb,
   3, false),
  ('0d2e1e37-39cb-4b01-b327-4eff3351f2a1'::uuid, 'qasr-kharana', 'Qasr Kharana', 'قصر الخرانة', 'The Desert Fortress', 'حصن البادية',
   'A square, two-storey Umayyad building about 35 m on each side, standing alone on a rise above Wadi al-Kharana east of Amman. About 60 rooms open onto a central courtyard with a rainwater basin, and an inscription in an upper room is dated November 710 CE (92 AH). With its rounded corner buttresses and slit windows it looks like a fort, but the slits are too narrow for defence; most scholars now see it as a meeting place between the Umayyads and local Bedouin leaders. Open daily 08:00–17:00 (often shorter in winter); entry is 3 JD for foreign visitors and is included in the Jordan Pass.',
   'بناءٌ أمويٌّ مربّع من طابقين، طول كل ضلع من أضلاعه نحو 35 مترًا، يقف وحيدًا على مرتفعٍ يطلّ على وادي الخرّانة شرقَ عمّان. تنفتح نحو 60 غرفةً على فناءٍ أوسط فيه حوضٌ لجمع مياه الأمطار، وفي إحدى غرف الطابق العلوي نقشٌ مؤرَّخ بشهر تشرين الثاني سنة 710 للميلاد (92 للهجرة). يبدو بدعاماته الركنية المستديرة وفتحاته الضيقة حصنًا عسكريًا، لكن الفتحات أضيق من أن تصلح للدفاع، ويرى معظم الباحثين اليوم أنه كان مكانًا للقاء الأمويين بزعماء القبائل البدوية. يُفتح يوميًا من 08:00 إلى 17:00 (وكثيرًا ما يُغلق أبكر في الشتاء)، ورسم الدخول 3 دنانير للزوار الأجانب، ويشمله Jordan Pass.',
   31.7289, 36.4628, 'Highway 40, about 60 km east of Amman', 'الطريق 40، على بُعد نحو 60 كم شرق عمّان', 'Amman Governorate', 'محافظة العاصمة',
   'historical', array['qasr-kharana/qasr-kharana-exterior.jpg', 'qasr-kharana/qasr-kharana-courtyard.jpg', 'qasr-kharana/qasr-kharana-facade.jpg'], 0, 0,
   array['Inscription dated November 710 CE (92 AH)', 'About 60 rooms on two floors around a courtyard', 'Roughly 35 m square with rounded corner buttresses', 'About 60 km east of Amman'],
   array['نقش مؤرَّخ بتشرين الثاني 710 للميلاد (92 للهجرة)', 'نحو 60 غرفة في طابقين حول فناء أوسط', 'مربّع طول ضلعه نحو 35 مترًا، بدعامات ركنية مستديرة', 'يبعد نحو 60 كم شرق عمّان'],
   '{"monday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "tuesday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "wednesday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "thursday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "friday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "saturday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "sunday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}}'::jsonb,
   3, false)
on conflict (slug) do update set
  name = excluded.name, name_ar = excluded.name_ar, subtitle = excluded.subtitle, subtitle_ar = excluded.subtitle_ar,
  description = excluded.description, description_ar = excluded.description_ar,
  latitude = excluded.latitude, longitude = excluded.longitude, address = excluded.address,
  address_ar = excluded.address_ar, city = excluded.city, city_ar = excluded.city_ar,
  category = excluded.category, images = excluded.images, rating = excluded.rating,
  review_count = excluded.review_count, key_facts = excluded.key_facts, key_facts_ar = excluded.key_facts_ar,
  opening_hours = excluded.opening_hours, pricing = excluded.pricing, accessibility = excluded.accessibility;

-- AR experiences ----------------------------------------------------------------------------
-- Remote models live in the hosted project's public `ar-models` bucket (migration
-- 20261201000200_ar_models_bucket.sql), so local stacks load them from there too.
insert into public.ar_experiences (id, slug, place_id, title, title_ar, subtitle, subtitle_ar,
                                   model_kind, model_reference, initial_size)
values
  ('68b12c1a-98d0-43bc-b3de-f81bf53c0cca', 'petra-treasury', '7782cc42-6029-4891-99a4-ae9b14eebc34',
   'Al-Khazneh', 'الخزنة', 'The Treasury of Petra', 'خزنة البتراء', 'remote',
   'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/petra-treasury.usdz', 0.4),
  ('be83aac6-69fb-40ee-bd5c-83ab0d3cfad2', 'qusayr-amra', 'ef8ae5dd-5374-43b6-b242-c1975885bc26',
   'Qusayr Amra', 'قصير عمرة', 'The Painted Desert Castle', 'قصر الصحراء المزيَّن بالرسوم', 'remote',
   'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/qusayr-amra.usdz', 0.4),
  ('a319426c-eff5-46e7-86a2-fc5f0712ab7c', 'qasr-kharana', '0d2e1e37-39cb-4b01-b327-4eff3351f2a1',
   'Qasr Kharana', 'قصر الخرانة', 'The Desert Fortress', 'حصن البادية', 'remote',
   'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/qasr-kharana.usdz', 0.4)
on conflict (slug) do update set
  place_id = excluded.place_id, title = excluded.title, title_ar = excluded.title_ar,
  subtitle = excluded.subtitle, subtitle_ar = excluded.subtitle_ar, model_kind = excluded.model_kind,
  model_reference = excluded.model_reference, initial_size = excluded.initial_size;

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
where a.slug in ('petra', 'desert-castles')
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

-- Business demo user: 1 review of Petra (places.rating / review_count follow by trigger; the
-- first-review achievement credits them 50 XP). The traveler has no review, so its XP stays 200.
insert into public.place_reviews (id, place_id, user_id, rating, text)
select 'b1000000-0000-4000-8000-000000000001'::uuid, '7782cc42-6029-4891-99a4-ae9b14eebc34'::uuid,
       'a0000000-0000-4000-8000-000000000002'::uuid, 5,
       'Go early and walk the Siq slowly. The Treasury appearing at the end of it is worth the whole trip.'
where exists (select 1 from public.profiles p where p.id = 'a0000000-0000-4000-8000-000000000002')
on conflict (id) do nothing;

commit;
