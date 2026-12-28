-- Content load for the LIVE project (2026-12-28): six new places, one for every category except
-- historical (which has Petra, Qusayr Amra and Qasr Kharana).
--
-- Run it together with the release of app build 17: the credits of these photos are inside the app.
-- Run as the postgres / service role (SQL editor). Idempotent: safe to re-run.
--
-- Upload first: art/place-images/<slug>/*.jpg to `place-images`, art/models/<slug>/ar/*.usdz to
-- `ar-models` and the narration MP3s to `place-audio/<slug>/narration.<lang>.mp3`. The script stops
-- when a photo or model is missing; a missing MP3 only leaves out the Listen button.
--
-- Same rows as supabase/seeds/01_core.sql: keep the two in sync. Facts and sources: content/SOURCES.md.
-- opening_hours may hold a `season` ("MM-dd" from / to); outside it the app shows the place as closed.
-- Afterwards run tools/rag/ingest.py, so Ask Dalil knows the places.

begin;

do $$
declare
  missing text;
begin
  select string_agg(f.bucket || '/' || f.name, ', ') into missing
  from (select 'place-images' as bucket, unnest(array['jordan-museum-twin-statue.jpg', 'jordan-museum-courtyard.jpg', 'jordan-museum-standing-statue.jpg', 'wadi-rum-desert.jpg', 'wadi-rum-um-frouth-bridge.jpg', 'wadi-rum-camels.jpg', 'king-abdullah-i-mosque-exterior.jpg', 'king-abdullah-i-mosque-dome.jpg', 'king-abdullah-i-mosque-mihrab.jpg', 'royal-automobile-museum-classic.jpg', 'royal-automobile-museum-black-car.jpg', 'royal-automobile-museum-motorcycle.jpg', 'hashem-restaurant-alley.jpg', 'hashem-restaurant-hummus.jpg', 'hashem-restaurant-falafel.jpg', 'souk-jara-sign.jpg', 'souk-jara-crafts.jpg', 'souk-jara-street.jpg']) as name
        union all
        select 'ar-models', unnest(array['jordan-museum-statue.usdz', 'wadi-rum-um-frouth.usdz', 'king-abdullah-i-mosque.usdz', 'royal-automobile-museum-car.usdz', 'hashem-table.usdz', 'souk-jara-stall.usdz'])) f
  where not exists (select 1 from storage.objects o where o.bucket_id = f.bucket and o.name = f.name);
  if missing is not null then
    raise exception 'six_new_places: upload these files first: %', missing;
  end if;
end
$$;

-- 1. Places ------------------------------------------------------------------------------------
insert into public.places (id, slug, name, name_ar, subtitle, subtitle_ar, description, description_ar,
                           latitude, longitude, address, address_ar, city, city_ar, category, images,
                           rating, review_count, key_facts, key_facts_ar, opening_hours, pricing, accessibility)
values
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

-- 2. AR experiences ----------------------------------------------------------------------------
insert into public.ar_experiences (id, slug, place_id, title, title_ar, subtitle, subtitle_ar,
                                   model_kind, model_reference, initial_size)
values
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

-- 3. Narration URLs (only for files present in the place-audio bucket) -------------------------
update public.places pl
set narration_url_en = case when exists (select 1 from storage.objects o
                                         where o.bucket_id = 'place-audio' and o.name = pl.slug || '/narration.en.mp3')
                            then 'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/place-audio/'
                                 || pl.slug || '/narration.en.mp3' end,
    narration_url_ar = case when exists (select 1 from storage.objects o
                                         where o.bucket_id = 'place-audio' and o.name = pl.slug || '/narration.ar.mp3')
                            then 'https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/place-audio/'
                                 || pl.slug || '/narration.ar.mp3' end
where pl.slug in ('jordan-museum', 'wadi-rum', 'king-abdullah-i-mosque', 'royal-automobile-museum', 'hashem-restaurant', 'souk-jara');

commit;
