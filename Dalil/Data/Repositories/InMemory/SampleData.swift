//
//  SampleData.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation

/// Seed content for the in-memory repositories (previews, tests, offline fallback).
nonisolated enum SampleData {

  // MARK: - Places
  /// The nine places of `supabase/seeds/01_core.sql`, with texts in the app's language like the
  /// Supabase mapper. No narration URLs: nothing is uploaded to `place-audio` yet. Images are bundled
  /// assets (Supabase uses `place-images` paths, `art/place-images/`), so offline mode shows photos.
  static let places: [Place] = makePlaces(language: .current)

  static func makePlaces(language: ContentLanguage) -> [Place] {
    [
      Place(
        id: "petra",
        name: language.pick("Petra", arabic: "البتراء"),
        subtitle: language.pick("The Rose City", arabic: "المدينة الوردية"),
        description: language.pick(
          "Petra was the capital of the Nabataeans, Arab traders who carved temples, tombs and a theatre into the rose-coloured sandstone of southern Jordan and tamed scarce rainwater with dams, channels and cisterns. The way in follows the Siq, a narrow gorge about 1.2 km long that ends at the facade of Al-Khazneh, the Treasury. Beyond it lie the Street of Facades, the theatre, the Royal Tombs and the Colonnaded Street, and a long climb of rock-cut steps leads up to Ad-Deir, the Monastery. The site opens 06:00–18:00 in summer (2 March – 1 October) and 06:30–17:00 in winter. A one-day ticket costs 50 JD for foreign visitors who stay at least one night in Jordan (90 JD for same-day visitors); the Jordan Pass includes entry.",
          arabic: "كانت البتراء عاصمةَ الأنباط، وهم عربٌ تجّار نحتوا المعابد والمقابر والمسرح في الحجر الرملي الورديّ جنوبَ الأردن، وروَّضوا مياه الأمطار الشحيحة بالسدود والقنوات والصهاريج. يبدأ الطريق إليها عبر السيق، وهو شقٌّ صخريٌّ ضيّق يمتدّ نحو 1.2 كم وينتهي أمام واجهة الخزنة. وبعدها يمرّ الزائر بشارع الواجهات والمسرح والمقابر الملكية والشارع المعمَّد، ثم يصعد درجاتٍ منحوتةً في الصخر حتى يبلغ الدير. يُفتح الموقع من 06:00 إلى 18:00 صيفًا (من 2 آذار إلى 1 تشرين الأول)، ومن 06:30 إلى 17:00 شتاءً. تبلغ تذكرة اليوم الواحد للزوار الأجانب 50 دينارًا لمن يبيت ليلةً واحدةً على الأقل في الأردن (و90 دينارًا لزوار اليوم الواحد)، وتشمل بطاقة الأردن (Jordan Pass) رسوم الدخول."
        ),
        location: GeoLocation(
          latitude: 30.3286,
          longitude: 35.4419,
          address: language.pick("Wadi Musa, Ma'an Governorate", arabic: "وادي موسى، محافظة معان"),
          city: language.pick("Petra", arabic: "البتراء")
        ),
        category: .historical,
        images: ["petra-monastery-above", "petra-monastery-cave-frame", "petra-treasury-camels"],
        rating: 4.5,
        reviewCount: 2,
        keyFacts: language.pick(
          ["Capital of the Nabataeans, annexed by Rome in 106 CE", "UNESCO World Heritage Site since 1985", "Named one of the New 7 Wonders of the World in 2007", "Al-Khazneh's facade is about 37 m high and 24 m wide", "Reached through the Siq, a gorge about 1.2 km long"],
          arabic: ["عاصمة الأنباط، ضمّتها روما سنة 106 للميلاد", "موقع تراث عالمي لدى اليونسكو منذ عام 1985", "اختيرت إحدى عجائب الدنيا السبع الجديدة عام 2007", "يبلغ ارتفاع واجهة الخزنة نحو 37 مترًا وعرضها نحو 24 مترًا", "يُدخل إليها عبر السيق، وهو شقّ صخري طوله نحو 1.2 كم"]
        ),
        openingHours: petraWinterHours,
        pricing: 50,
        accessibility: false,
        createdAt: Date(),
        updatedAt: Date()
      ),
      Place(
        id: "qusayr-amra",
        name: language.pick("Qusayr Amra", arabic: "قصير عمرة"),
        subtitle: language.pick("The Painted Desert Castle", arabic: "قصر الصحراء المزيَّن بالرسوم"),
        description: language.pick(
          "A small Umayyad bathhouse and audience hall in the eastern desert, built between about 723 and 743 CE, most likely by the prince al-Walid ibn Yazid before he became Caliph al-Walid II. Behind its plain limestone walls are rare early Islamic wall paintings: hunting scenes, musicians, dancers and craftsmen, the Six Kings panel of the rulers of the time, and, in the hot room of the bath, a dome painted with the constellations of the night sky. UNESCO listed it in 1985. Open daily 08:00–17:00 (often shorter in winter); entry is 3 JD for foreign visitors and is included in the Jordan Pass.",
          arabic: "حمّامٌ أمويٌّ صغير وقاعةُ استقبال في البادية الشرقية، بُني بين نحو عامَي 723 و743 للميلاد، والأرجح أنّ بانيه هو الأمير الوليد بن يزيد قبل أن يصبح الخليفة الوليد الثاني. وخلف جدرانه الحجرية البسيطة رسومٌ جداريةٌ نادرة من فجر الفن الإسلامي: مشاهد صيد وموسيقيون وراقصات وحِرفيّون، ولوحة الملوك الستة التي تصوّر حكّام ذلك العصر، وقبّةٌ في الغرفة الساخنة من الحمّام رُسمت عليها كوكبات السماء ليلًا. أدرجته اليونسكو على قائمة التراث العالمي عام 1985. يُفتح يوميًا من 08:00 إلى 17:00 (وكثيرًا ما يُغلق أبكر في الشتاء)، ورسم الدخول 3 دنانير للزوار الأجانب، ويشمله Jordan Pass."
        ),
        location: GeoLocation(
          latitude: 31.8017,
          longitude: 36.5873,
          address: language.pick("Highway 40, 21 km south-west of Al-Azraq", arabic: "الطريق 40، على بُعد 21 كم جنوب غرب الأزرق"),
          city: language.pick("Al-Azraq", arabic: "الأزرق")
        ),
        category: .historical,
        images: ["qusayr-amra-exterior", "qusayr-amra-dome-zodiac"],
        rating: 0,
        reviewCount: 0,
        keyFacts: language.pick(
          ["Built between about 723 and 743 CE", "UNESCO World Heritage Site since 1985", "Its dome shows about 35 constellations of the night sky", "About 85 km east of Amman"],
          arabic: ["بُني بين نحو عامَي 723 و743 للميلاد", "موقع تراث عالمي لدى اليونسكو منذ عام 1985", "تُظهر قبّته نحو 35 كوكبةً من نجوم السماء", "يبعد نحو 85 كم شرق عمّان"]
        ),
        openingHours: desertCastleHours,
        pricing: 3,
        accessibility: false,
        createdAt: Date(),
        updatedAt: Date()
      ),
      Place(
        id: "qasr-kharana",
        name: language.pick("Qasr Kharana", arabic: "قصر الخرانة"),
        subtitle: language.pick("The Desert Fortress", arabic: "حصن البادية"),
        description: language.pick(
          "A square, two-storey Umayyad building about 35 m on each side, standing alone on a rise above Wadi al-Kharana east of Amman. About 60 rooms open onto a central courtyard with a rainwater basin, and an inscription in an upper room is dated November 710 CE (92 AH). With its rounded corner buttresses and slit windows it looks like a fort, but the slits are too narrow for defence; most scholars now see it as a meeting place between the Umayyads and local Bedouin leaders. Open daily 08:00–17:00 (often shorter in winter); entry is 3 JD for foreign visitors and is included in the Jordan Pass.",
          arabic: "بناءٌ أمويٌّ مربّع من طابقين، طول كل ضلع من أضلاعه نحو 35 مترًا، يقف وحيدًا على مرتفعٍ يطلّ على وادي الخرّانة شرقَ عمّان. تنفتح نحو 60 غرفةً على فناءٍ أوسط فيه حوضٌ لجمع مياه الأمطار، وفي إحدى غرف الطابق العلوي نقشٌ مؤرَّخ بشهر تشرين الثاني سنة 710 للميلاد (92 للهجرة). يبدو بدعاماته الركنية المستديرة وفتحاته الضيقة حصنًا عسكريًا، لكن الفتحات أضيق من أن تصلح للدفاع، ويرى معظم الباحثين اليوم أنه كان مكانًا للقاء الأمويين بزعماء القبائل البدوية. يُفتح يوميًا من 08:00 إلى 17:00 (وكثيرًا ما يُغلق أبكر في الشتاء)، ورسم الدخول 3 دنانير للزوار الأجانب، ويشمله Jordan Pass."
        ),
        location: GeoLocation(
          latitude: 31.7289,
          longitude: 36.4628,
          address: language.pick("Highway 40, about 60 km east of Amman", arabic: "الطريق 40، على بُعد نحو 60 كم شرق عمّان"),
          city: language.pick("Amman Governorate", arabic: "محافظة العاصمة")
        ),
        category: .historical,
        images: ["qasr-kharana-exterior", "qasr-kharana-courtyard"],
        rating: 4,
        reviewCount: 1,
        keyFacts: language.pick(
          ["Inscription dated November 710 CE (92 AH)", "About 60 rooms on two floors around a courtyard", "Roughly 35 m square with rounded corner buttresses", "About 60 km east of Amman"],
          arabic: ["نقش مؤرَّخ بتشرين الثاني 710 للميلاد (92 للهجرة)", "نحو 60 غرفة في طابقين حول فناء أوسط", "مربّع طول ضلعه نحو 35 مترًا، بدعامات ركنية مستديرة", "يبعد نحو 60 كم شرق عمّان"]
        ),
        openingHours: desertCastleHours,
        pricing: 3,
        accessibility: false,
        createdAt: Date(),
        updatedAt: Date()
      ),
      Place(
        id: "jordan-museum",
        name: language.pick("The Jordan Museum", arabic: "متحف الأردن"),
        subtitle: language.pick("Home of the 'Ain Ghazal Statues", arabic: "بيت تماثيل عين غزال"),
        description: language.pick(
          "Jordan's national museum stands in Ras al-Ain, the valley where the city of Amman began. Its galleries follow the people of this land over more than a million years, from the first stone tools to the present day, and visitors are invited to touch, smell and try things as well as look. Its treasures are the plaster statues of 'Ain Ghazal, a village that stood in today's eastern Amman. Made about 9,000 years ago, they are among the oldest large statues of people ever found, and some have two heads on one body. Nearby lies the Copper Scroll, a Dead Sea Scroll written on metal instead of leather. Open Saturday to Thursday 09:00–17:00 and Friday 15:00–18:00, closed on Tuesday; entry is 5 JD for foreign visitors and 1 JD for Jordanians and residents.",
          arabic: "يقع المتحف الوطنيّ الأردنيّ في رأس العين، الوادي الذي بدأت منه مدينة عمّان. وتتتبّع قاعاته حياة الإنسان على هذه الأرض عبر أكثر من مليون سنة، من أولى الأدوات الحجرية إلى يومنا هذا، ويُدعى الزوّار فيه إلى اللمس والشمّ والتجربة، لا إلى المشاهدة وحدها. وأثمن ما فيه تماثيل عين غزال الجصّيّة، نسبةً إلى قريةٍ قامت في ما يُعرف اليوم بشرق عمّان. صُنعت قبل نحو 9,000 سنة، وهي من أقدم التماثيل الكبيرة للإنسان التي عُثر عليها، ولبعضها رأسان على جسدٍ واحد. وبالقرب منها مخطوطة النحاس، وهي من مخطوطات البحر الميت لكنها كُتبت على المعدن بدل الجلد. يُفتح من السبت إلى الخميس من 09:00 إلى 17:00، والجمعة من 15:00 إلى 18:00، ويُغلق يوم الثلاثاء، ورسم الدخول 5 دنانير للزوار الأجانب ودينار واحد للأردنيين والمقيمين."
        ),
        location: GeoLocation(
          latitude: 31.9456,
          longitude: 35.9271,
          address: language.pick("Ali Ben Abi Taleb Street, Ras al-Ain, next to City Hall", arabic: "شارع علي بن أبي طالب، رأس العين، بجانب أمانة عمّان"),
          city: language.pick("Amman", arabic: "عمّان")
        ),
        category: .cultural,
        images: ["jordan-museum-twin-statue"],
        rating: 0,
        reviewCount: 0,
        keyFacts: language.pick(
          ["The 'Ain Ghazal statues are about 9,000 years old", "Shows the Copper Scroll, one of the Dead Sea Scrolls", "The collection covers more than a million years", "Opened in 2014 in Ras al-Ain, Amman"],
          arabic: ["يبلغ عمر تماثيل عين غزال نحو 9,000 سنة", "يعرض مخطوطة النحاس، وهي من مخطوطات البحر الميت", "تغطّي مقتنياته أكثر من مليون سنة", "افتُتح عام 2014 في رأس العين بعمّان"]
        ),
        openingHours: week(open("09:00", "17:00"), tuesday: closed, friday: open("15:00", "18:00")),
        pricing: 5,
        accessibility: true,
        createdAt: Date(),
        updatedAt: Date()
      ),
      Place(
        id: "wadi-rum",
        name: language.pick("Wadi Rum", arabic: "وادي رم"),
        subtitle: language.pick("The Valley of the Moon", arabic: "وادي القمر"),
        description: language.pick(
          "Wadi Rum is a protected desert of red sand and sandstone mountains in southern Jordan, about 60 km east of Aqaba. Wind and rain have cut its rock into cliffs, canyons and natural bridges such as Um Frouth, and Jordan's highest mountain, Jabal Umm ad Dami, rises on its southern edge. People have lived here for about 12,000 years and left thousands of drawings and inscriptions on the rocks, including those in Khaz'ali Canyon. UNESCO lists the area for both its nature and its culture. Local Bedouin families guide visitors by jeep or camel and host them in desert camps under very dark, starry skies. The visitor centre is open from about 08:00 to 16:00 in winter and 08:00 to 18:00 in summer; entry is 5 JD for foreign visitors and is included in the Jordan Pass. Tours and camps are paid separately.",
          arabic: "وادي رم صحراء محميّة من الرمال الحمراء وجبال الحجر الرمليّ جنوبَ الأردن، على بُعد نحو 60 كم شرق العقبة. نحتت الرياح والأمطار صخوره جروفًا وأوديةً ضيّقة وجسورًا طبيعية مثل جسر أم فروث، وعند طرفه الجنوبيّ يرتفع جبل أم الدامي، أعلى جبال الأردن. سكن الإنسان هذه الأرض منذ نحو 12,000 سنة، وترك على صخورها آلاف الرسوم والنقوش، ومنها نقوش وادي خزعلي. وقد أدرجتها اليونسكو على قائمة التراث العالميّ لطبيعتها ولثقافتها معًا. ويرافق أهلها من البدو الزوّار بسيارات الدفع الرباعيّ أو على ظهور الجمال، ويستضيفونهم في مخيّماتٍ صحراوية تحت سماءٍ حالكة مليئة بالنجوم. يُفتح مركز الزوار من نحو 08:00 إلى 16:00 شتاءً ومن 08:00 إلى 18:00 صيفًا، ورسم الدخول 5 دنانير للزوار الأجانب، ويشمله Jordan Pass. أما الجولات والمخيّمات فتُدفع على حدة."
        ),
        location: GeoLocation(
          latitude: 29.6392,
          longitude: 35.4344,
          address: language.pick("Wadi Rum Visitor Centre, about 60 km east of Aqaba", arabic: "مركز زوار وادي رم، على بُعد نحو 60 كم شرق العقبة"),
          city: language.pick("Aqaba Governorate", arabic: "محافظة العقبة")
        ),
        category: .natural,
        images: ["wadi-rum-desert"],
        rating: 0,
        reviewCount: 0,
        keyFacts: language.pick(
          ["UNESCO World Heritage Site since 2011, for nature and culture", "The protected area covers about 720 km²", "Jabal Umm ad Dami is Jordan's highest mountain, at over 1,840 m", "Um Frouth rock bridge stands about 15 m high"],
          arabic: ["موقع تراث عالمي لدى اليونسكو منذ عام 2011 لطبيعته وثقافته", "تبلغ مساحة المحمية نحو 720 كم²", "جبل أم الدامي أعلى جبال الأردن، ويزيد ارتفاعه على 1,840 مترًا", "يبلغ ارتفاع جسر أم فروث الصخري نحو 15 مترًا"]
        ),
        openingHours: week(open("08:00", "16:00")),
        pricing: 5,
        accessibility: false,
        createdAt: Date(),
        updatedAt: Date()
      ),
      Place(
        id: "king-abdullah-i-mosque",
        name: language.pick("King Abdullah I Mosque", arabic: "مسجد الملك عبدالله الأول"),
        subtitle: language.pick("The Blue Dome of Amman", arabic: "قبّة عمّان الزرقاء"),
        description: language.pick(
          "With its wide blue mosaic dome, the King Abdullah I Mosque is one of the best-known landmarks of modern Amman. King Hussein had it built between 1982 and 1989 in memory of his grandfather, King Abdullah I, the founder of Jordan. The dome is about 35 m across and covers the whole prayer hall without a single pillar in the middle, so thousands of people can pray together under one sky-blue ceiling. The mosque welcomes visitors of every faith outside prayer times, and a small Islamic museum stands beside it. Visitors are usually welcome Saturday to Thursday from about 08:00 to 16:00, except at prayer times; Friday is for worshippers. Non-Muslim visitors pay about 2 JD. Dress modestly: women are lent a robe if they need one.",
          arabic: "بقبّته الواسعة المكسوّة بالفسيفساء الزرقاء، يُعدّ مسجد الملك عبدالله الأول من أشهر معالم عمّان الحديثة. أمر ببنائه الملك الحسين بين عامَي 1982 و1989 تخليدًا لذكرى جدّه الملك عبدالله الأول، مؤسّس الأردن. يبلغ قطر القبّة نحو 35 مترًا، وتغطّي قاعة الصلاة كلّها دون عمودٍ واحد في وسطها، فيصلّي الآلاف معًا تحت سقفٍ واحد بلون السماء. ويرحّب المسجد بالزوّار من كل الأديان خارج أوقات الصلاة، وبجانبه متحفٌ إسلاميّ صغير. يُستقبل الزوّار عادةً من السبت إلى الخميس من نحو 08:00 إلى 16:00 ما عدا أوقات الصلاة، أما الجمعة فللمصلّين. ويدفع الزوّار من غير المسلمين نحو دينارين. يُرجى ارتداء لباسٍ محتشم، وتُعار النساء عباءةً عند الحاجة."
        ),
        location: GeoLocation(
          latitude: 31.9612,
          longitude: 35.9129,
          address: language.pick("Suleiman al-Nabulsi Street, Al-Abdali", arabic: "شارع سليمان النابلسي، العبدلي"),
          city: language.pick("Amman", arabic: "عمّان")
        ),
        category: .religious,
        images: ["king-abdullah-i-mosque-exterior"],
        rating: 0,
        reviewCount: 0,
        keyFacts: language.pick(
          ["Built between 1982 and 1989 in memory of King Abdullah I", "Its blue mosaic dome is about 35 m across", "The prayer hall has no pillars in the middle", "Open to visitors of every faith outside prayer times"],
          arabic: ["بُني بين عامَي 1982 و1989 تخليدًا لذكرى الملك عبدالله الأول", "يبلغ قطر قبّته الفسيفسائية الزرقاء نحو 35 مترًا", "لا أعمدة في وسط قاعة الصلاة", "يستقبل الزوّار من كل الأديان خارج أوقات الصلاة"]
        ),
        openingHours: week(open("08:00", "16:00"), friday: closed),
        pricing: 2,
        accessibility: false,
        createdAt: Date(),
        updatedAt: Date()
      ),
      Place(
        id: "royal-automobile-museum",
        name: language.pick("Royal Automobile Museum", arabic: "متحف السيارات الملكي"),
        subtitle: language.pick("King Hussein's Cars and Motorcycles", arabic: "سيارات الملك الحسين ودرّاجاته"),
        description: language.pick(
          "King Hussein loved cars, and this museum in King Hussein Park keeps the ones he drove, raced and rode in on state occasions. King Abdullah II opened it in 2003 in his father's memory, and it was the first public car museum in the Arab region. The halls lead through Jordan's modern history on wheels, from early models of 1916 to parade cars, sports cars and motorcycles, each beside photos of the people who used it. A visitor from further away is here too: the Mars rover driven in the film The Martian, which was shot in Wadi Rum. Open Saturday to Thursday 10:00–19:00 and Friday 11:00–19:00, closed on Tuesday; entry is about 5 JD for foreign visitors and 3 JD for residents, and is not included in the Jordan Pass.",
          arabic: "كان الملك الحسين محبًّا للسيارات، ويحفظ هذا المتحف في حدائق الحسين ما قاده منها وسابق به وركبه في المناسبات الرسمية. افتتحه الملك عبدالله الثاني عام 2003 تخليدًا لذكرى والده، وكان أول متحفٍ عامّ للسيارات في المنطقة العربية. تروي القاعات تاريخ الأردن الحديث على عجلات، من سياراتٍ قديمة تعود إلى عام 1916 إلى سيارات المواكب والسيارات الرياضية والدرّاجات النارية، وإلى جانب كلٍّ منها صورٌ لمن استعملوها. وفيه أيضًا زائرٌ من مكانٍ أبعد: عربة المريخ التي ظهرت في فيلم «المريخي» الذي صُوّر في وادي رم. يُفتح من السبت إلى الخميس من 10:00 إلى 19:00، والجمعة من 11:00 إلى 19:00، ويُغلق يوم الثلاثاء، ورسم الدخول نحو 5 دنانير للزوار الأجانب و3 دنانير للمقيمين، ولا يشمله Jordan Pass."
        ),
        location: GeoLocation(
          latitude: 31.9831,
          longitude: 35.8263,
          address: language.pick("King Hussein Park, Dabouq", arabic: "حدائق الحسين، دابوق"),
          city: language.pick("Amman", arabic: "عمّان")
        ),
        category: .entertainment,
        images: ["royal-automobile-museum-classic"],
        rating: 0,
        reviewCount: 0,
        keyFacts: language.pick(
          ["Opened in 2003 by King Abdullah II", "First public car museum in the Arab region", "About 80 cars and motorcycles, the oldest from 1916", "Shows the rover from the film The Martian"],
          arabic: ["افتتحه الملك عبدالله الثاني عام 2003", "أول متحف عام للسيارات في المنطقة العربية", "نحو 80 سيارة ودرّاجة نارية، أقدمها من عام 1916", "يعرض عربة المريخ من فيلم «المريخي»"]
        ),
        openingHours: week(open("10:00", "19:00"), tuesday: closed, friday: open("11:00", "19:00")),
        pricing: 5,
        accessibility: true,
        createdAt: Date(),
        updatedAt: Date()
      ),
      Place(
        id: "hashem-restaurant",
        name: language.pick("Hashem Restaurant", arabic: "مطعم هاشم"),
        subtitle: language.pick("Falafel and Hummus in the Heart of Amman", arabic: "فلافل وحمّص في قلب عمّان"),
        description: language.pick(
          "Hashem has been feeding downtown Amman since the 1950s. Its plastic tables fill a narrow open-air alley off King Faisal Street, and they are shared by market workers, students, families and visitors at any hour of the day or night. The food is simple and meat-free: crisp falafel straight from the oil, smooth hummus, warm fava beans called ful, and fatteh, with fresh bread, raw onion, tomato and mint. A small glass of sweet tea ends the meal. There is little ceremony here: sit where you find a chair, and the plates soon arrive. Open 24 hours a day, every day. There is no entry fee; you pay only for what you order, and it is one of the cheapest good meals in the city.",
          arabic: "يُطعم مطعم هاشم وسط البلد في عمّان منذ خمسينيّات القرن الماضي. تملأ طاولاته البسيطة زقاقًا ضيّقًا مكشوفًا متفرّعًا من شارع الملك فيصل، ويتقاسمها عمّال السوق والطلاب والعائلات والزوّار في أي ساعةٍ من ليلٍ أو نهار. والطعام فيه بسيطٌ وخالٍ من اللحم: فلافل مقرمشة من الزيت مباشرةً، وحمّصٌ ناعم، وفولٌ ساخن، وفتّة، ومعها خبزٌ طازج وبصل وبندورة ونعنع. ثم تأتي كأس شايٍ صغيرة محلّاة لتختم الوجبة. لا تكلّف هنا: اجلسوا حيث تجدون كرسيًّا، وسرعان ما تصل الصحون. مفتوحٌ على مدار الساعة كل أيام الأسبوع. لا رسم للدخول، تدفعون ثمن ما تطلبونه فقط، وهي من أرخص الوجبات الطيّبة في المدينة."
        ),
        location: GeoLocation(
          latitude: 31.9523,
          longitude: 35.9319,
          address: language.pick("Off King Faisal Street, Downtown", arabic: "متفرّع من شارع الملك فيصل، وسط البلد"),
          city: language.pick("Amman", arabic: "عمّان")
        ),
        category: .food,
        images: ["hashem-restaurant-alley"],
        rating: 0,
        reviewCount: 0,
        keyFacts: language.pick(
          ["Serving downtown Amman since the 1950s", "Open 24 hours a day", "All the dishes are meat-free", "The tables stand in an open-air alley"],
          arabic: ["يخدم وسط البلد في عمّان منذ خمسينيّات القرن الماضي", "مفتوح على مدار الساعة", "كل الأطباق خالية من اللحم", "طاولاته في زقاق مكشوف"]
        ),
        openingHours: week(open("00:00", "24:00")),
        pricing: 0,
        accessibility: false,
        createdAt: Date(),
        updatedAt: Date()
      ),
      Place(
        id: "souk-jara",
        name: language.pick("Souk Jara", arabic: "سوق جارا"),
        subtitle: language.pick("Amman's Friday Summer Market", arabic: "سوق الجمعة الصيفيّ في عمّان"),
        description: language.pick(
          "Souk Jara is an open-air market held on summer Fridays in one of Amman's oldest neighbourhoods, just off Rainbow Street. The people of Jabal Amman started it in 2005, and its name comes from their association, JARA, which also sounds like the Arabic word for a neighbour. Stalls line the narrow street with handmade jewellery, pottery, embroidery, rugs, soap, antiques and paintings, most of them sold by the people who made them. There is street food at every corner, and on many evenings music, films or a small show. Held only on Fridays from about 10:00 to 22:00, between mid-May and mid-September; it is closed for the rest of the year. Entry is free.",
          arabic: "سوق جارا سوقٌ في الهواء الطلق يُقام أيام الجمعة صيفًا في أحد أقدم أحياء عمّان، بجوار شارع الرينبو. أطلقه أهالي جبل عمّان عام 2005، واسمه من اسم جمعيّتهم «جارا»، وهو يذكّر أيضًا بكلمة «الجار». تصطفّ البسطات على جانبَي الشارع الضيّق بالحليّ اليدوية والفخّار والتطريز والبسط والصابون والتحف واللوحات، ويبيع معظمها من صنعوها بأيديهم. وعند كل زاويةٍ طعامٌ شعبيّ، وفي كثيرٍ من الأمسيات موسيقى أو أفلامٌ أو عرضٌ صغير. يُقام أيام الجمعة فقط من نحو 10:00 إلى 22:00، بين منتصف أيار ومنتصف أيلول، ويُغلق بقيّة السنة. الدخول مجانيّ."
        ),
        location: GeoLocation(
          latitude: 31.9494,
          longitude: 35.9303,
          address: language.pick("Fawzi Malouf Street, off Rainbow Street, Jabal Amman", arabic: "شارع فوزي المعلوف، متفرّع من شارع الرينبو، جبل عمّان"),
          city: language.pick("Amman", arabic: "عمّان")
        ),
        category: .shopping,
        images: ["souk-jara-sign"],
        rating: 0,
        reviewCount: 0,
        keyFacts: language.pick(
          ["Held on Fridays from mid-May to mid-September", "Started in 2005 by the residents of Jabal Amman", "Handmade crafts, antiques, art and street food", "Just off Rainbow Street"],
          arabic: ["يُقام أيام الجمعة من منتصف أيار إلى منتصف أيلول", "أطلقه سكّان جبل عمّان عام 2005", "حرف يدوية وتحف وفنون وطعام شعبيّ", "بجوار شارع الرينبو"]
        ),
        openingHours: week(closed, friday: open("10:00", "22:00"), season: OpeningSeason(from: "05-15", to: "09-15")),
        pricing: 0,
        accessibility: false,
        createdAt: Date(),
        updatedAt: Date()
      )
    ]
  }

  // MARK: - AR Experiences
  static let arExperiences: [ARExperience] = makeARExperiences(language: .current)

  static func makeARExperiences(language: ContentLanguage) -> [ARExperience] {
    [
      ARExperience(
        id: "petra-treasury",
        placeId: "petra",
        title: language.pick("Al-Khazneh", arabic: "الخزنة"),
        subtitle: language.pick("The Treasury of Petra", arabic: "خزنة البتراء"),
        modelSource: .remote(url: URL(string: "https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/petra-treasury-v2.usdz")!),
        initialSize: 0.4
      ),
      ARExperience(
        id: "qusayr-amra",
        placeId: "qusayr-amra",
        title: language.pick("Qusayr Amra", arabic: "قصير عمرة"),
        subtitle: language.pick("The Painted Desert Castle", arabic: "قصر الصحراء المزيَّن بالرسوم"),
        modelSource: .remote(url: URL(string: "https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/qusayr-amra-v2.usdz")!),
        initialSize: 0.4
      ),
      ARExperience(
        id: "qasr-kharana",
        placeId: "qasr-kharana",
        title: language.pick("Qasr Kharana", arabic: "قصر الخرانة"),
        subtitle: language.pick("The Desert Fortress", arabic: "حصن البادية"),
        modelSource: .remote(url: URL(string: "https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/qasr-kharana-v2.usdz")!),
        initialSize: 0.4
      ),
      ARExperience(
        id: "jordan-museum-statue",
        placeId: "jordan-museum",
        title: language.pick("'Ain Ghazal Statue", arabic: "تمثال عين غزال"),
        subtitle: language.pick("Two heads, about 9,000 years old", arabic: "رأسان وعمر يقارب 9,000 سنة"),
        modelSource: .remote(url: URL(string: "https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/jordan-museum-statue.usdz")!),
        initialSize: 0.4
      ),
      ARExperience(
        id: "wadi-rum-um-frouth",
        placeId: "wadi-rum",
        title: language.pick("Um Frouth Rock Bridge", arabic: "جسر أم فروث الصخري"),
        subtitle: language.pick("A natural arch in Wadi Rum", arabic: "قوس طبيعي في وادي رم"),
        modelSource: .remote(url: URL(string: "https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/wadi-rum-um-frouth.usdz")!),
        initialSize: 0.4
      ),
      ARExperience(
        id: "king-abdullah-i-mosque",
        placeId: "king-abdullah-i-mosque",
        title: language.pick("King Abdullah I Mosque", arabic: "مسجد الملك عبدالله الأول"),
        subtitle: language.pick("The Blue Dome of Amman", arabic: "قبّة عمّان الزرقاء"),
        modelSource: .remote(url: URL(string: "https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/king-abdullah-i-mosque.usdz")!),
        initialSize: 0.4
      ),
      ARExperience(
        id: "royal-automobile-museum-car",
        placeId: "royal-automobile-museum",
        title: language.pick("Royal Classic Car", arabic: "سيارة ملكية كلاسيكية"),
        subtitle: language.pick("An open car from the age of parades", arabic: "سيارة مكشوفة من زمن المواكب"),
        modelSource: .remote(url: URL(string: "https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/royal-automobile-museum-car.usdz")!),
        initialSize: 0.4
      ),
      ARExperience(
        id: "hashem-table",
        placeId: "hashem-restaurant",
        title: language.pick("A Table at Hashem", arabic: "مائدة من مطعم هاشم"),
        subtitle: language.pick("Falafel, hummus, bread and mint tea", arabic: "فلافل وحمّص وخبز وشاي بالنعنع"),
        modelSource: .remote(url: URL(string: "https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/hashem-table.usdz")!),
        initialSize: 0.4
      ),
      ARExperience(
        id: "souk-jara-stall",
        placeId: "souk-jara",
        title: language.pick("A Souk Jara Stall", arabic: "بسطة من سوق جارا"),
        subtitle: language.pick("Rugs, pottery and embroidery", arabic: "بسط وفخّار وتطريز"),
        modelSource: .remote(url: URL(string: "https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/souk-jara-stall.usdz")!),
        initialSize: 0.4
      )
    ]
  }

  // MARK: - Achievements
  /// Ids are the catalog slugs, so the in-memory grants match the triggers of
  /// `supabase/migrations/20261204000100_more_achievements.sql`.
  static let achievements: [Achievement] = [
    Achievement(id: "first-steps", title: "First Steps", description: "Visit your first place", imageURL: "", rarity: .common, xpReward: 50),
    Achievement(id: "rose-city", title: "Rose City", description: "Explore Petra", imageURL: "", rarity: .rare, xpReward: 150),
    Achievement(id: "desert-castles", title: "Desert Castles", description: "Visit Qusayr Amra and Qasr Kharana", imageURL: "", rarity: .common, xpReward: 100),
    Achievement(id: "photo-challenge-petra", title: "Petra Photo Challenge", description: "Complete the Photo Challenge at Petra.", imageURL: "", rarity: .common, xpReward: 50),
    Achievement(id: "photo-challenge-qusayr-amra", title: "Qusayr Amra Photo Challenge", description: "Complete the Photo Challenge at Qusayr Amra.", imageURL: "", rarity: .common, xpReward: 50),
    Achievement(id: "photo-challenge-qasr-kharana", title: "Qasr Kharana Photo Challenge", description: "Complete the Photo Challenge at Qasr Kharana.", imageURL: "", rarity: .common, xpReward: 50),
    Achievement(id: "photo-challenge-all", title: "Through the Lens", description: "Complete the Photo Challenge at Petra, Qusayr Amra and Qasr Kharana.", imageURL: "", rarity: .rare, xpReward: 150),
    Achievement(id: "first-review", title: "First Review", description: "Rate and review a place.", imageURL: "", rarity: .common, xpReward: 50),
    Achievement(id: "review-all-places", title: "Seasoned Critic", description: "Review Petra, Qusayr Amra and Qasr Kharana.", imageURL: "", rarity: .rare, xpReward: 150),
    Achievement(id: "first-ar", title: "AR Explorer", description: "Open an AR experience.", imageURL: "", rarity: .common, xpReward: 50),
    Achievement(id: "first-question", title: "Curious Mind", description: "Ask the Dalil guide your first question.", imageURL: "", rarity: .common, xpReward: 50),
    Achievement(id: "level-5", title: "Seasoned Explorer", description: "Reach level 5.", imageURL: "", rarity: .epic, xpReward: 100)
  ]

  // MARK: - Users
  static let traveler = UserModel(
    id: "sample-traveler",
    email: "traveler@dalil.dev",
    userType: .Traveler,
    displayName: "Muath Omarieh",
    bio: "Chasing sunsets across Jordan",
    avatarURL: nil,
    stats: UserStats(level: 3, currentXP: 240, nextLevelXP: 400, currentTitle: "Beginner Explorer", stampsCollected: 4, placesVisited: 6),
    settings: .defaults,
    createdAt: Date(),
    updatedAt: Date()
  )

  /// Password for `traveler` in the in-memory auth service — the same demo credentials as the
  /// local Supabase seed (`supabase/seeds/01_core.sql`), so one login works against both.
  static let travelerPassword = "DalilDemo123!"

  /// Other travelers whose reviews fill the in-memory places.
  static let reviewers: [UserModel] = [
    UserModel(
      id: "sample-reviewer-lina", email: "lina@dalil.dev", userType: .Traveler, displayName: "Lina Haddad", bio: "",
      avatarURL: nil, stats: UserStats(level: 4, currentXP: 450, nextLevelXP: 500, currentTitle: "Explorer", stampsCollected: 0, placesVisited: 3),
      settings: .defaults, createdAt: Date(), updatedAt: Date()
    ),
    UserModel(
      id: "sample-reviewer-omar", email: "omar@dalil.dev", userType: .Traveler, displayName: "Omar Khalil", bio: "",
      avatarURL: nil, stats: .newUser, settings: .defaults, createdAt: Date(), updatedAt: Date()
    )
  ]

  // MARK: - Reviews
  /// Petra (5 + 4) / 2 = 4.5 and Qasr Kharana 4 / 1: the ratings on `places` above. The traveler has none.
  static let reviews: [Review] = [
    Review(
      id: "review-petra-lina", placeId: "petra", author: reviewers[0].summary, rating: 5,
      text: "Go early and walk the Siq slowly. The Treasury appearing at the end of it is worth the whole trip.",
      createdAt: Date(timeIntervalSinceNow: -2 * 86_400), updatedAt: Date(timeIntervalSinceNow: -2 * 86_400)
    ),
    Review(
      id: "review-petra-omar", placeId: "petra", author: reviewers[1].summary, rating: 4,
      text: "Stunning, but bring good shoes and lots of water for the Monastery climb.",
      createdAt: Date(timeIntervalSinceNow: -5 * 86_400), updatedAt: Date(timeIntervalSinceNow: -5 * 86_400)
    ),
    Review(
      id: "review-kharana-lina", placeId: "qasr-kharana", author: reviewers[0].summary, rating: 4,
      text: "", createdAt: Date(timeIntervalSinceNow: -9 * 86_400), updatedAt: Date(timeIntervalSinceNow: -9 * 86_400)
    )
  ]

  // MARK: - Posts
  static let posts: [Post] = [
    Post(
      id: "post-treasury",
      author: traveler.summary,
      title: "Al-Khazneh at dawn",
      text: "Walked the Siq before sunrise and had the Treasury almost to myself.",
      hashtags: ["petra", "sunrise"],
      category: .historical,
      placeId: "petra",
      placeName: "Petra",
      location: "Wadi Musa",
      imageURLs: [],
      likesCount: 0,
      likedByMe: false,
      createdAt: Date(timeIntervalSinceNow: -3_600),
      updatedAt: Date(timeIntervalSinceNow: -3_600)
    ),
    Post(
      id: "post-kharana",
      author: traveler.summary,
      title: nil,
      text: "Qasr Kharana at golden hour, and not another soul in the desert. Bring water!",
      hashtags: ["desertcastles"],
      category: .adventure,
      placeId: "qasr-kharana",
      placeName: "Qasr Kharana",
      location: "Eastern Desert",
      imageURLs: [],
      likesCount: 0,
      likedByMe: false,
      createdAt: Date(timeIntervalSinceNow: -86_400),
      updatedAt: Date(timeIntervalSinceNow: -86_400)
    )
  ]

  // MARK: - Comments
  /// Two comments on the traveler's Treasury post: one from another traveler, one reply from the author.
  static let comments: [PostComment] = [
    PostComment(
      id: "comment-treasury-lina", postId: "post-treasury", author: reviewers[0].summary,
      text: "What time did you start the walk? I want to try this next week.",
      createdAt: Date(timeIntervalSinceNow: -2_400)
    ),
    PostComment(
      id: "comment-treasury-reply", postId: "post-treasury", author: traveler.summary,
      text: "About 5:45, right when the gate opened. Worth every minute!",
      createdAt: Date(timeIntervalSinceNow: -1_800)
    )
  ]

  // MARK: - Store

  /// A store seeded with places, AR experiences, achievements, reviews and posts.
  /// - Parameter signedIn: also inserts `traveler` and signs them in (previews of profile screens).
  @MainActor
  static func makeStore(signedIn: Bool) -> InMemoryStore {
    let store = InMemoryStore(places: places, arExperiences: arExperiences, achievements: achievements)
    store.users[traveler.id] = traveler
    for reviewer in reviewers {
      store.users[reviewer.id] = reviewer
    }
    store.posts = posts
    store.reviews = reviews
    store.comments = comments
    store.earnedAchievementIds[traveler.id] = ["first-steps", "rose-city"]
    store.likes["post-treasury"] = [traveler.id]
    if signedIn {
      store.currentUserId = traveler.id
    }
    return store
  }

  // MARK: - Helpers
  /// Winter season (2 Oct – 1 Mar); summer is 06:00–18:00, stated in the description.
  private static let petraWinterDay = DaySchedule(isOpen: true, openTime: "06:30", closeTime: "17:00")
  private static let petraWinterHours = OpeningHours(
    monday: petraWinterDay, tuesday: petraWinterDay, wednesday: petraWinterDay, thursday: petraWinterDay,
    friday: petraWinterDay, saturday: petraWinterDay, sunday: petraWinterDay
  )
  private static let castleDay = DaySchedule(isOpen: true, openTime: "08:00", closeTime: "17:00")
  private static let desertCastleHours = OpeningHours(
    monday: castleDay, tuesday: castleDay, wednesday: castleDay, thursday: castleDay,
    friday: castleDay, saturday: castleDay, sunday: castleDay
  )

  private static let closed = DaySchedule(isOpen: false, openTime: nil, closeTime: nil)

  private static func open(_ from: String, _ to: String) -> DaySchedule {
    DaySchedule(isOpen: true, openTime: from, closeTime: to)
  }

  /// The same hours every day, except the days given.
  private static func week(
    _ day: DaySchedule, tuesday: DaySchedule? = nil, friday: DaySchedule? = nil, season: OpeningSeason? = nil
  ) -> OpeningHours {
    OpeningHours(
      monday: day, tuesday: tuesday ?? day, wednesday: day, thursday: day,
      friday: friday ?? day, saturday: day, sunday: day, season: season
    )
  }
}
