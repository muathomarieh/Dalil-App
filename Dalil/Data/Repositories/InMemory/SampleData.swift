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
  /// The three places of `supabase/seeds/01_core.sql`, with texts in the app's language like the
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
}
