-- Content load for the LIVE project (2026-12-02): the app now covers exactly three places,
-- Petra, Qusayr Amra and Qasr Kharana.
--
-- Run AFTER migrations 20261202000100_desert_castles_achievement.sql,
-- 20261202000200_place_arabic_content.sql and 20261202000300_place_audio.sql (it writes their
-- columns). Run as the postgres / service role (SQL editor). Idempotent: safe to re-run.
--
-- 1. Deletes the places `siq` and `dead-sea`. Nothing blocks it: posts.place_id and
--    products.place_id are `on delete set null`, ar_experiences cascades (neither has one).
--    Posts keep their text; the feed then shows them without a place. The Dead Sea achievement is
--    removed by migration 20261202000100.
-- 2. Upserts the three places (English + Arabic) and their AR experiences. Same rows as
--    supabase/seeds/01_core.sql: keep the two in sync. Facts and sources: content/SOURCES.md.
--    opening_hours holds the current season (Petra winter 06:30-17:00 until 1 March; summer
--    06:00-18:00 from 2 March); the description spells out both.
-- 3. Points narration_url_en / narration_url_ar at the `place-audio` files that exist
--    (<slug>/narration.<lang>.mp3, uploaded after tools/narration/generate_narration.py) and
--    clears the URL when the file is missing, so the app never shows a Listen button for a 404.
--    Re-run this script after uploading audio.
--    `images` are paths in the `place-images` bucket (art/place-images/): upload those files before
--    running this, or run 20261204_place_images.sql, which checks they exist.

begin;

-- 1. Places that are no longer part of the app ----------------------------------------------
delete from public.places where slug in ('siq', 'dead-sea');

-- 2. The three places -------------------------------------------------------------------------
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

-- 3. Narration URLs (only for files present in the place-audio bucket) -----------------------
update public.places pl
set narration_url_en = case when exists (select 1 from storage.objects o
                                         where o.bucket_id = 'place-audio' and o.name = pl.slug || '/narration.en.mp3')
                            then 'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/place-audio/'
                                 || pl.slug || '/narration.en.mp3' end,
    narration_url_ar = case when exists (select 1 from storage.objects o
                                         where o.bucket_id = 'place-audio' and o.name = pl.slug || '/narration.ar.mp3')
                            then 'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/place-audio/'
                                 || pl.slug || '/narration.ar.mp3' end
where pl.slug in ('petra', 'qusayr-amra', 'qasr-kharana');

-- Sanity check: abort (and roll back) unless exactly the three places remain.
do $$
begin
  if (select array_agg(slug order by slug) from public.places) is distinct from
     array['petra', 'qasr-kharana', 'qusayr-amra'] then
    raise exception 'focus_three_places: unexpected places %', (select array_agg(slug order by slug) from public.places);
  end if;
end
$$;

commit;
