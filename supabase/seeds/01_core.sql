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
--             jordan-museum           0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a01
--             wadi-rum                0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a02
--             king-abdullah-i-mosque  0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a03
--             royal-automobile-museum 0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a04
--             hashem-restaurant       0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a05
--             souk-jara               0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a06
--   ar:       petra-treasury 68b12c1a-98d0-43bc-b3de-f81bf53c0cca  (remote: ar-models/petra-treasury-v2.usdz)
--             qusayr-amra    be83aac6-69fb-40ee-bd5c-83ab0d3cfad2  (remote: ar-models/qusayr-amra-v2.usdz)
--             qasr-kharana   a319426c-eff5-46e7-86a2-fc5f0712ab7c  (remote: ar-models/qasr-kharana-v2.usdz)
--             jordan-museum-statue        5b7e2c10-3a94-4c8f-8d21-9e4b6a7f1c01  (remote)
--             wadi-rum-um-frouth          5b7e2c10-3a94-4c8f-8d21-9e4b6a7f1c02  (remote)
--             king-abdullah-i-mosque      5b7e2c10-3a94-4c8f-8d21-9e4b6a7f1c03  (remote)
--             royal-automobile-museum-car 5b7e2c10-3a94-4c8f-8d21-9e4b6a7f1c04  (remote)
--             hashem-table                5b7e2c10-3a94-4c8f-8d21-9e4b6a7f1c05  (remote)
--             souk-jara-stall             5b7e2c10-3a94-4c8f-8d21-9e4b6a7f1c06  (remote)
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
-- Same rows as supabase/content/20261202_focus_three_places.sql and 20261228_six_new_places.sql (the
-- live content loads): keep them in sync. opening_hours holds the current season (Petra: winter
-- 06:30-17:00); the seasonal hours are spelled out in the description. Sources: content/SOURCES.md.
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
   'historical', array['petra-monastery.jpg', 'petra-royal-tombs.jpg', 'petra-siq.jpg'], 4.8, 12000,
   array['Capital of the Nabataeans, annexed by Rome in 106 CE', 'UNESCO World Heritage Site since 1985', 'Named one of the New 7 Wonders of the World in 2007', 'Al-Khazneh''s facade is about 37 m high and 24 m wide', 'Reached through the Siq, a gorge about 1.2 km long'],
   array['عاصمة الأنباط، ضمّتها روما سنة 106 للميلاد', 'موقع تراث عالمي لدى اليونسكو منذ عام 1985', 'اختيرت إحدى عجائب الدنيا السبع الجديدة عام 2007', 'يبلغ ارتفاع واجهة الخزنة نحو 37 مترًا وعرضها نحو 24 مترًا', 'يُدخل إليها عبر السيق، وهو شقّ صخري طوله نحو 1.2 كم'],
   '{"monday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}, "tuesday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}, "wednesday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}, "thursday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}, "friday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}, "saturday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}, "sunday": {"isOpen": true, "openTime": "06:30", "closeTime": "17:00"}}'::jsonb,
   50, false),
  ('ef8ae5dd-5374-43b6-b242-c1975885bc26'::uuid, 'qusayr-amra', 'Qusayr Amra', 'قصير عمرة', 'The Painted Desert Castle', 'قصر الصحراء المزيَّن بالرسوم',
   'A small Umayyad bathhouse and audience hall in the eastern desert, built between about 723 and 743 CE, most likely by the prince al-Walid ibn Yazid before he became Caliph al-Walid II. Behind its plain limestone walls are rare early Islamic wall paintings: hunting scenes, musicians, dancers and craftsmen, the Six Kings panel of the rulers of the time, and, in the hot room of the bath, a dome painted with the constellations of the night sky. UNESCO listed it in 1985. Open daily 08:00–17:00 (often shorter in winter); entry is 3 JD for foreign visitors and is included in the Jordan Pass.',
   'حمّامٌ أمويٌّ صغير وقاعةُ استقبال في البادية الشرقية، بُني بين نحو عامَي 723 و743 للميلاد، والأرجح أنّ بانيه هو الأمير الوليد بن يزيد قبل أن يصبح الخليفة الوليد الثاني. وخلف جدرانه الحجرية البسيطة رسومٌ جداريةٌ نادرة من فجر الفن الإسلامي: مشاهد صيد وموسيقيون وراقصات وحِرفيّون، ولوحة الملوك الستة التي تصوّر حكّام ذلك العصر، وقبّةٌ في الغرفة الساخنة من الحمّام رُسمت عليها كوكبات السماء ليلًا. أدرجته اليونسكو على قائمة التراث العالمي عام 1985. يُفتح يوميًا من 08:00 إلى 17:00 (وكثيرًا ما يُغلق أبكر في الشتاء)، ورسم الدخول 3 دنانير للزوار الأجانب، ويشمله Jordan Pass.',
   31.8017, 36.5873, 'Highway 40, 21 km south-west of Al-Azraq', 'الطريق 40، على بُعد 21 كم جنوب غرب الأزرق', 'Al-Azraq', 'الأزرق',
   'historical', array['qusayr-amra-exterior.jpg', 'qusayr-amra-dome-zodiac.jpg', 'qusayr-amra-desert-view.jpg'], 0, 0,
   array['Built between about 723 and 743 CE', 'UNESCO World Heritage Site since 1985', 'Its dome shows about 35 constellations of the night sky', 'About 85 km east of Amman'],
   array['بُني بين نحو عامَي 723 و743 للميلاد', 'موقع تراث عالمي لدى اليونسكو منذ عام 1985', 'تُظهر قبّته نحو 35 كوكبةً من نجوم السماء', 'يبعد نحو 85 كم شرق عمّان'],
   '{"monday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "tuesday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "wednesday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "thursday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "friday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "saturday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "sunday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}}'::jsonb,
   3, false),
  ('0d2e1e37-39cb-4b01-b327-4eff3351f2a1'::uuid, 'qasr-kharana', 'Qasr Kharana', 'قصر الخرانة', 'The Desert Fortress', 'حصن البادية',
   'A square, two-storey Umayyad building about 35 m on each side, standing alone on a rise above Wadi al-Kharana east of Amman. About 60 rooms open onto a central courtyard with a rainwater basin, and an inscription in an upper room is dated November 710 CE (92 AH). With its rounded corner buttresses and slit windows it looks like a fort, but the slits are too narrow for defence; most scholars now see it as a meeting place between the Umayyads and local Bedouin leaders. Open daily 08:00–17:00 (often shorter in winter); entry is 3 JD for foreign visitors and is included in the Jordan Pass.',
   'بناءٌ أمويٌّ مربّع من طابقين، طول كل ضلع من أضلاعه نحو 35 مترًا، يقف وحيدًا على مرتفعٍ يطلّ على وادي الخرّانة شرقَ عمّان. تنفتح نحو 60 غرفةً على فناءٍ أوسط فيه حوضٌ لجمع مياه الأمطار، وفي إحدى غرف الطابق العلوي نقشٌ مؤرَّخ بشهر تشرين الثاني سنة 710 للميلاد (92 للهجرة). يبدو بدعاماته الركنية المستديرة وفتحاته الضيقة حصنًا عسكريًا، لكن الفتحات أضيق من أن تصلح للدفاع، ويرى معظم الباحثين اليوم أنه كان مكانًا للقاء الأمويين بزعماء القبائل البدوية. يُفتح يوميًا من 08:00 إلى 17:00 (وكثيرًا ما يُغلق أبكر في الشتاء)، ورسم الدخول 3 دنانير للزوار الأجانب، ويشمله Jordan Pass.',
   31.7289, 36.4628, 'Highway 40, about 60 km east of Amman', 'الطريق 40، على بُعد نحو 60 كم شرق عمّان', 'Amman Governorate', 'محافظة العاصمة',
   'historical', array['qasr-kharana-exterior.jpg', 'qasr-kharana-courtyard.jpg', 'qasr-kharana-facade.jpg'], 0, 0,
   array['Inscription dated November 710 CE (92 AH)', 'About 60 rooms on two floors around a courtyard', 'Roughly 35 m square with rounded corner buttresses', 'About 60 km east of Amman'],
   array['نقش مؤرَّخ بتشرين الثاني 710 للميلاد (92 للهجرة)', 'نحو 60 غرفة في طابقين حول فناء أوسط', 'مربّع طول ضلعه نحو 35 مترًا، بدعامات ركنية مستديرة', 'يبعد نحو 60 كم شرق عمّان'],
   '{"monday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "tuesday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "wednesday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "thursday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "friday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "saturday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}, "sunday": {"isOpen": true, "openTime": "08:00", "closeTime": "17:00"}}'::jsonb,
   3, false),
  ('0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a01'::uuid, 'jordan-museum', 'The Jordan Museum', 'متحف الأردن', 'Home of the ''Ain Ghazal Statues', 'بيت تماثيل عين غزال',
   'Jordan''s national museum stands in Ras al-Ain, the valley where the city of Amman began. Its galleries follow the people of this land over more than a million years, from the first stone tools to the present day, and visitors are invited to touch, smell and try things as well as look. Its treasures are the plaster statues of ''Ain Ghazal, a village that stood in today''s eastern Amman. Made about 9,000 years ago, they are among the oldest large statues of people ever found, and some have two heads on one body. Nearby lies the Copper Scroll, a Dead Sea Scroll written on metal instead of leather. Open Saturday to Thursday 09:00–17:00 and Friday 15:00–18:00, closed on Tuesday; entry is 5 JD for foreign visitors and 1 JD for Jordanians and residents.',
   'يقع المتحف الوطنيّ الأردنيّ في رأس العين، الوادي الذي بدأت منه مدينة عمّان. وتتتبّع قاعاته حياة الإنسان على هذه الأرض عبر أكثر من مليون سنة، من أولى الأدوات الحجرية إلى يومنا هذا، ويُدعى الزوّار فيه إلى اللمس والشمّ والتجربة، لا إلى المشاهدة وحدها. وأثمن ما فيه تماثيل عين غزال الجصّيّة، نسبةً إلى قريةٍ قامت في ما يُعرف اليوم بشرق عمّان. صُنعت قبل نحو 9,000 سنة، وهي من أقدم التماثيل الكبيرة للإنسان التي عُثر عليها، ولبعضها رأسان على جسدٍ واحد. وبالقرب منها مخطوطة النحاس، وهي من مخطوطات البحر الميت لكنها كُتبت على المعدن بدل الجلد. يُفتح من السبت إلى الخميس من 09:00 إلى 17:00، والجمعة من 15:00 إلى 18:00، ويُغلق يوم الثلاثاء، ورسم الدخول 5 دنانير للزوار الأجانب ودينار واحد للأردنيين والمقيمين.',
   31.9456, 35.9271, 'Ali Ben Abi Taleb Street, Ras al-Ain, next to City Hall', 'شارع علي بن أبي طالب، رأس العين، بجانب أمانة عمّان', 'Amman', 'عمّان',
   'cultural', array['jordan-museum-twin-statue.jpg', 'jordan-museum-courtyard.jpg', 'jordan-museum-standing-statue.jpg'], 0, 0,
   array['The ''Ain Ghazal statues are about 9,000 years old', 'Shows the Copper Scroll, one of the Dead Sea Scrolls', 'The collection covers more than a million years', 'Opened in 2014 in Ras al-Ain, Amman'],
   array['يبلغ عمر تماثيل عين غزال نحو 9,000 سنة', 'يعرض مخطوطة النحاس، وهي من مخطوطات البحر الميت', 'تغطّي مقتنياته أكثر من مليون سنة', 'افتُتح عام 2014 في رأس العين بعمّان'],
   '{"monday": {"isOpen": true, "openTime": "09:00", "closeTime": "17:00"}, "tuesday": {"isOpen": false}, "wednesday": {"isOpen": true, "openTime": "09:00", "closeTime": "17:00"}, "thursday": {"isOpen": true, "openTime": "09:00", "closeTime": "17:00"}, "friday": {"isOpen": true, "openTime": "15:00", "closeTime": "18:00"}, "saturday": {"isOpen": true, "openTime": "09:00", "closeTime": "17:00"}, "sunday": {"isOpen": true, "openTime": "09:00", "closeTime": "17:00"}}'::jsonb,
   5, true),
  ('0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a02'::uuid, 'wadi-rum', 'Wadi Rum', 'وادي رم', 'The Valley of the Moon', 'وادي القمر',
   'Wadi Rum is a protected desert of red sand and sandstone mountains in southern Jordan, about 60 km east of Aqaba. Wind and rain have cut its rock into cliffs, canyons and natural bridges such as Um Frouth, and Jordan''s highest mountain, Jabal Umm ad Dami, rises on its southern edge. People have lived here for about 12,000 years and left thousands of drawings and inscriptions on the rocks, including those in Khaz''ali Canyon. UNESCO lists the area for both its nature and its culture. Local Bedouin families guide visitors by jeep or camel and host them in desert camps under very dark, starry skies. The visitor centre is open from about 08:00 to 16:00 in winter and 08:00 to 18:00 in summer; entry is 5 JD for foreign visitors and is included in the Jordan Pass. Tours and camps are paid separately.',
   'وادي رم صحراء محميّة من الرمال الحمراء وجبال الحجر الرمليّ جنوبَ الأردن، على بُعد نحو 60 كم شرق العقبة. نحتت الرياح والأمطار صخوره جروفًا وأوديةً ضيّقة وجسورًا طبيعية مثل جسر أم فروث، وعند طرفه الجنوبيّ يرتفع جبل أم الدامي، أعلى جبال الأردن. سكن الإنسان هذه الأرض منذ نحو 12,000 سنة، وترك على صخورها آلاف الرسوم والنقوش، ومنها نقوش وادي خزعلي. وقد أدرجتها اليونسكو على قائمة التراث العالميّ لطبيعتها ولثقافتها معًا. ويرافق أهلها من البدو الزوّار بسيارات الدفع الرباعيّ أو على ظهور الجمال، ويستضيفونهم في مخيّماتٍ صحراوية تحت سماءٍ حالكة مليئة بالنجوم. يُفتح مركز الزوار من نحو 08:00 إلى 16:00 شتاءً ومن 08:00 إلى 18:00 صيفًا، ورسم الدخول 5 دنانير للزوار الأجانب، ويشمله Jordan Pass. أما الجولات والمخيّمات فتُدفع على حدة.',
   29.6392, 35.4344, 'Wadi Rum Visitor Centre, about 60 km east of Aqaba', 'مركز زوار وادي رم، على بُعد نحو 60 كم شرق العقبة', 'Aqaba Governorate', 'محافظة العقبة',
   'natural', array['wadi-rum-desert.jpg', 'wadi-rum-um-frouth-bridge.jpg', 'wadi-rum-camels.jpg'], 0, 0,
   array['UNESCO World Heritage Site since 2011, for nature and culture', 'The protected area covers about 720 km²', 'Jabal Umm ad Dami is Jordan''s highest mountain, at over 1,840 m', 'Um Frouth rock bridge stands about 15 m high'],
   array['موقع تراث عالمي لدى اليونسكو منذ عام 2011 لطبيعته وثقافته', 'تبلغ مساحة المحمية نحو 720 كم²', 'جبل أم الدامي أعلى جبال الأردن، ويزيد ارتفاعه على 1,840 مترًا', 'يبلغ ارتفاع جسر أم فروث الصخري نحو 15 مترًا'],
   '{"monday": {"isOpen": true, "openTime": "08:00", "closeTime": "16:00"}, "tuesday": {"isOpen": true, "openTime": "08:00", "closeTime": "16:00"}, "wednesday": {"isOpen": true, "openTime": "08:00", "closeTime": "16:00"}, "thursday": {"isOpen": true, "openTime": "08:00", "closeTime": "16:00"}, "friday": {"isOpen": true, "openTime": "08:00", "closeTime": "16:00"}, "saturday": {"isOpen": true, "openTime": "08:00", "closeTime": "16:00"}, "sunday": {"isOpen": true, "openTime": "08:00", "closeTime": "16:00"}}'::jsonb,
   5, false),
  ('0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a03'::uuid, 'king-abdullah-i-mosque', 'King Abdullah I Mosque', 'مسجد الملك عبدالله الأول', 'The Blue Dome of Amman', 'قبّة عمّان الزرقاء',
   'With its wide blue mosaic dome, the King Abdullah I Mosque is one of the best-known landmarks of modern Amman. King Hussein had it built between 1982 and 1989 in memory of his grandfather, King Abdullah I, the founder of Jordan. The dome is about 35 m across and covers the whole prayer hall without a single pillar in the middle, so thousands of people can pray together under one sky-blue ceiling. The mosque welcomes visitors of every faith outside prayer times, and a small Islamic museum stands beside it. Visitors are usually welcome Saturday to Thursday from about 08:00 to 16:00, except at prayer times; Friday is for worshippers. Non-Muslim visitors pay about 2 JD. Dress modestly: women are lent a robe if they need one.',
   'بقبّته الواسعة المكسوّة بالفسيفساء الزرقاء، يُعدّ مسجد الملك عبدالله الأول من أشهر معالم عمّان الحديثة. أمر ببنائه الملك الحسين بين عامَي 1982 و1989 تخليدًا لذكرى جدّه الملك عبدالله الأول، مؤسّس الأردن. يبلغ قطر القبّة نحو 35 مترًا، وتغطّي قاعة الصلاة كلّها دون عمودٍ واحد في وسطها، فيصلّي الآلاف معًا تحت سقفٍ واحد بلون السماء. ويرحّب المسجد بالزوّار من كل الأديان خارج أوقات الصلاة، وبجانبه متحفٌ إسلاميّ صغير. يُستقبل الزوّار عادةً من السبت إلى الخميس من نحو 08:00 إلى 16:00 ما عدا أوقات الصلاة، أما الجمعة فللمصلّين. ويدفع الزوّار من غير المسلمين نحو دينارين. يُرجى ارتداء لباسٍ محتشم، وتُعار النساء عباءةً عند الحاجة.',
   31.9612, 35.9129, 'Suleiman al-Nabulsi Street, Al-Abdali', 'شارع سليمان النابلسي، العبدلي', 'Amman', 'عمّان',
   'religious', array['king-abdullah-i-mosque-exterior.jpg', 'king-abdullah-i-mosque-dome.jpg', 'king-abdullah-i-mosque-mihrab.jpg'], 0, 0,
   array['Built between 1982 and 1989 in memory of King Abdullah I', 'Its blue mosaic dome is about 35 m across', 'The prayer hall has no pillars in the middle', 'Open to visitors of every faith outside prayer times'],
   array['بُني بين عامَي 1982 و1989 تخليدًا لذكرى الملك عبدالله الأول', 'يبلغ قطر قبّته الفسيفسائية الزرقاء نحو 35 مترًا', 'لا أعمدة في وسط قاعة الصلاة', 'يستقبل الزوّار من كل الأديان خارج أوقات الصلاة'],
   '{"monday": {"isOpen": true, "openTime": "08:00", "closeTime": "16:00"}, "tuesday": {"isOpen": true, "openTime": "08:00", "closeTime": "16:00"}, "wednesday": {"isOpen": true, "openTime": "08:00", "closeTime": "16:00"}, "thursday": {"isOpen": true, "openTime": "08:00", "closeTime": "16:00"}, "friday": {"isOpen": false}, "saturday": {"isOpen": true, "openTime": "08:00", "closeTime": "16:00"}, "sunday": {"isOpen": true, "openTime": "08:00", "closeTime": "16:00"}}'::jsonb,
   2, false),
  ('0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a04'::uuid, 'royal-automobile-museum', 'Royal Automobile Museum', 'متحف السيارات الملكي', 'King Hussein''s Cars and Motorcycles', 'سيارات الملك الحسين ودرّاجاته',
   'King Hussein loved cars, and this museum in King Hussein Park keeps the ones he drove, raced and rode in on state occasions. King Abdullah II opened it in 2003 in his father''s memory, and it was the first public car museum in the Arab region. The halls lead through Jordan''s modern history on wheels, from early models of 1916 to parade cars, sports cars and motorcycles, each beside photos of the people who used it. A visitor from further away is here too: the Mars rover driven in the film The Martian, which was shot in Wadi Rum. Open Saturday to Thursday 10:00–19:00 and Friday 11:00–19:00, closed on Tuesday; entry is about 5 JD for foreign visitors and 3 JD for residents, and is not included in the Jordan Pass.',
   'كان الملك الحسين محبًّا للسيارات، ويحفظ هذا المتحف في حدائق الحسين ما قاده منها وسابق به وركبه في المناسبات الرسمية. افتتحه الملك عبدالله الثاني عام 2003 تخليدًا لذكرى والده، وكان أول متحفٍ عامّ للسيارات في المنطقة العربية. تروي القاعات تاريخ الأردن الحديث على عجلات، من سياراتٍ قديمة تعود إلى عام 1916 إلى سيارات المواكب والسيارات الرياضية والدرّاجات النارية، وإلى جانب كلٍّ منها صورٌ لمن استعملوها. وفيه أيضًا زائرٌ من مكانٍ أبعد: عربة المريخ التي ظهرت في فيلم «المريخي» الذي صُوّر في وادي رم. يُفتح من السبت إلى الخميس من 10:00 إلى 19:00، والجمعة من 11:00 إلى 19:00، ويُغلق يوم الثلاثاء، ورسم الدخول نحو 5 دنانير للزوار الأجانب و3 دنانير للمقيمين، ولا يشمله Jordan Pass.',
   31.9831, 35.8263, 'King Hussein Park, Dabouq', 'حدائق الحسين، دابوق', 'Amman', 'عمّان',
   'entertainment', array['royal-automobile-museum-classic.jpg', 'royal-automobile-museum-black-car.jpg', 'royal-automobile-museum-motorcycle.jpg'], 0, 0,
   array['Opened in 2003 by King Abdullah II', 'First public car museum in the Arab region', 'About 80 cars and motorcycles, the oldest from 1916', 'Shows the rover from the film The Martian'],
   array['افتتحه الملك عبدالله الثاني عام 2003', 'أول متحف عام للسيارات في المنطقة العربية', 'نحو 80 سيارة ودرّاجة نارية، أقدمها من عام 1916', 'يعرض عربة المريخ من فيلم «المريخي»'],
   '{"monday": {"isOpen": true, "openTime": "10:00", "closeTime": "19:00"}, "tuesday": {"isOpen": false}, "wednesday": {"isOpen": true, "openTime": "10:00", "closeTime": "19:00"}, "thursday": {"isOpen": true, "openTime": "10:00", "closeTime": "19:00"}, "friday": {"isOpen": true, "openTime": "11:00", "closeTime": "19:00"}, "saturday": {"isOpen": true, "openTime": "10:00", "closeTime": "19:00"}, "sunday": {"isOpen": true, "openTime": "10:00", "closeTime": "19:00"}}'::jsonb,
   5, true),
  ('0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a05'::uuid, 'hashem-restaurant', 'Hashem Restaurant', 'مطعم هاشم', 'Falafel and Hummus in the Heart of Amman', 'فلافل وحمّص في قلب عمّان',
   'Hashem has been feeding downtown Amman since the 1950s. Its plastic tables fill a narrow open-air alley off King Faisal Street, and they are shared by market workers, students, families and visitors at any hour of the day or night. The food is simple and meat-free: crisp falafel straight from the oil, smooth hummus, warm fava beans called ful, and fatteh, with fresh bread, raw onion, tomato and mint. A small glass of sweet tea ends the meal. There is little ceremony here: sit where you find a chair, and the plates soon arrive. Open 24 hours a day, every day. There is no entry fee; you pay only for what you order, and it is one of the cheapest good meals in the city.',
   'يُطعم مطعم هاشم وسط البلد في عمّان منذ خمسينيّات القرن الماضي. تملأ طاولاته البسيطة زقاقًا ضيّقًا مكشوفًا متفرّعًا من شارع الملك فيصل، ويتقاسمها عمّال السوق والطلاب والعائلات والزوّار في أي ساعةٍ من ليلٍ أو نهار. والطعام فيه بسيطٌ وخالٍ من اللحم: فلافل مقرمشة من الزيت مباشرةً، وحمّصٌ ناعم، وفولٌ ساخن، وفتّة، ومعها خبزٌ طازج وبصل وبندورة ونعنع. ثم تأتي كأس شايٍ صغيرة محلّاة لتختم الوجبة. لا تكلّف هنا: اجلسوا حيث تجدون كرسيًّا، وسرعان ما تصل الصحون. مفتوحٌ على مدار الساعة كل أيام الأسبوع. لا رسم للدخول، تدفعون ثمن ما تطلبونه فقط، وهي من أرخص الوجبات الطيّبة في المدينة.',
   31.9523, 35.9319, 'Off King Faisal Street, Downtown', 'متفرّع من شارع الملك فيصل، وسط البلد', 'Amman', 'عمّان',
   'food', array['hashem-restaurant-alley.jpg', 'hashem-restaurant-hummus.jpg', 'hashem-restaurant-falafel.jpg'], 0, 0,
   array['Serving downtown Amman since the 1950s', 'Open 24 hours a day', 'All the dishes are meat-free', 'The tables stand in an open-air alley'],
   array['يخدم وسط البلد في عمّان منذ خمسينيّات القرن الماضي', 'مفتوح على مدار الساعة', 'كل الأطباق خالية من اللحم', 'طاولاته في زقاق مكشوف'],
   '{"monday": {"isOpen": true, "openTime": "00:00", "closeTime": "24:00"}, "tuesday": {"isOpen": true, "openTime": "00:00", "closeTime": "24:00"}, "wednesday": {"isOpen": true, "openTime": "00:00", "closeTime": "24:00"}, "thursday": {"isOpen": true, "openTime": "00:00", "closeTime": "24:00"}, "friday": {"isOpen": true, "openTime": "00:00", "closeTime": "24:00"}, "saturday": {"isOpen": true, "openTime": "00:00", "closeTime": "24:00"}, "sunday": {"isOpen": true, "openTime": "00:00", "closeTime": "24:00"}}'::jsonb,
   0, false),
  ('0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a06'::uuid, 'souk-jara', 'Souk Jara', 'سوق جارا', 'Amman''s Friday Summer Market', 'سوق الجمعة الصيفيّ في عمّان',
   'Souk Jara is an open-air market held on summer Fridays in one of Amman''s oldest neighbourhoods, just off Rainbow Street. The people of Jabal Amman started it in 2005, and its name comes from their association, JARA, which also sounds like the Arabic word for a neighbour. Stalls line the narrow street with handmade jewellery, pottery, embroidery, rugs, soap, antiques and paintings, most of them sold by the people who made them. There is street food at every corner, and on many evenings music, films or a small show. Held only on Fridays from about 10:00 to 22:00, between mid-May and mid-September; it is closed for the rest of the year. Entry is free.',
   'سوق جارا سوقٌ في الهواء الطلق يُقام أيام الجمعة صيفًا في أحد أقدم أحياء عمّان، بجوار شارع الرينبو. أطلقه أهالي جبل عمّان عام 2005، واسمه من اسم جمعيّتهم «جارا»، وهو يذكّر أيضًا بكلمة «الجار». تصطفّ البسطات على جانبَي الشارع الضيّق بالحليّ اليدوية والفخّار والتطريز والبسط والصابون والتحف واللوحات، ويبيع معظمها من صنعوها بأيديهم. وعند كل زاويةٍ طعامٌ شعبيّ، وفي كثيرٍ من الأمسيات موسيقى أو أفلامٌ أو عرضٌ صغير. يُقام أيام الجمعة فقط من نحو 10:00 إلى 22:00، بين منتصف أيار ومنتصف أيلول، ويُغلق بقيّة السنة. الدخول مجانيّ.',
   31.9494, 35.9303, 'Fawzi Malouf Street, off Rainbow Street, Jabal Amman', 'شارع فوزي المعلوف، متفرّع من شارع الرينبو، جبل عمّان', 'Amman', 'عمّان',
   'shopping', array['souk-jara-sign.jpg', 'souk-jara-crafts.jpg', 'souk-jara-street.jpg'], 0, 0,
   array['Held on Fridays from mid-May to mid-September', 'Started in 2005 by the residents of Jabal Amman', 'Handmade crafts, antiques, art and street food', 'Just off Rainbow Street'],
   array['يُقام أيام الجمعة من منتصف أيار إلى منتصف أيلول', 'أطلقه سكّان جبل عمّان عام 2005', 'حرف يدوية وتحف وفنون وطعام شعبيّ', 'بجوار شارع الرينبو'],
   '{"monday": {"isOpen": false}, "tuesday": {"isOpen": false}, "wednesday": {"isOpen": false}, "thursday": {"isOpen": false}, "friday": {"isOpen": true, "openTime": "10:00", "closeTime": "22:00"}, "saturday": {"isOpen": false}, "sunday": {"isOpen": false}, "season": {"from": "05-15", "to": "09-15"}}'::jsonb,
   0, false)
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
   'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/petra-treasury-v2.usdz', 0.4),
  ('be83aac6-69fb-40ee-bd5c-83ab0d3cfad2', 'qusayr-amra', 'ef8ae5dd-5374-43b6-b242-c1975885bc26',
   'Qusayr Amra', 'قصير عمرة', 'The Painted Desert Castle', 'قصر الصحراء المزيَّن بالرسوم', 'remote',
   'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/qusayr-amra-v2.usdz', 0.4),
  ('a319426c-eff5-46e7-86a2-fc5f0712ab7c', 'qasr-kharana', '0d2e1e37-39cb-4b01-b327-4eff3351f2a1',
   'Qasr Kharana', 'قصر الخرانة', 'The Desert Fortress', 'حصن البادية', 'remote',
   'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/qasr-kharana-v2.usdz', 0.4),
  ('5b7e2c10-3a94-4c8f-8d21-9e4b6a7f1c01', 'jordan-museum-statue', '0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a01',
   '''Ain Ghazal Statue', 'تمثال عين غزال', 'Two heads, about 9,000 years old', 'رأسان وعمر يقارب 9,000 سنة', 'remote',
   'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/jordan-museum-statue.usdz', 0.4),
  ('5b7e2c10-3a94-4c8f-8d21-9e4b6a7f1c02', 'wadi-rum-um-frouth', '0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a02',
   'Um Frouth Rock Bridge', 'جسر أم فروث الصخري', 'A natural arch in Wadi Rum', 'قوس طبيعي في وادي رم', 'remote',
   'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/wadi-rum-um-frouth.usdz', 0.4),
  ('5b7e2c10-3a94-4c8f-8d21-9e4b6a7f1c03', 'king-abdullah-i-mosque', '0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a03',
   'King Abdullah I Mosque', 'مسجد الملك عبدالله الأول', 'The Blue Dome of Amman', 'قبّة عمّان الزرقاء', 'remote',
   'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/king-abdullah-i-mosque.usdz', 0.4),
  ('5b7e2c10-3a94-4c8f-8d21-9e4b6a7f1c04', 'royal-automobile-museum-car', '0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a04',
   'Royal Classic Car', 'سيارة ملكية كلاسيكية', 'An open car from the age of parades', 'سيارة مكشوفة من زمن المواكب', 'remote',
   'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/royal-automobile-museum-car.usdz', 0.4),
  ('5b7e2c10-3a94-4c8f-8d21-9e4b6a7f1c05', 'hashem-table', '0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a05',
   'A Table at Hashem', 'مائدة من مطعم هاشم', 'Falafel, hummus, bread and mint tea', 'فلافل وحمّص وخبز وشاي بالنعنع', 'remote',
   'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/hashem-table.usdz', 0.4),
  ('5b7e2c10-3a94-4c8f-8d21-9e4b6a7f1c06', 'souk-jara-stall', '0a4f1b52-7c1e-4d2b-9a35-6f1d0c5e7a06',
   'A Souk Jara Stall', 'بسطة من سوق جارا', 'Rugs, pottery and embroidery', 'بسط وفخّار وتطريز', 'remote',
   'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/souk-jara-stall.usdz', 0.4)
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
