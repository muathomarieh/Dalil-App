import Fluent
import Vapor

/// `swift run App seed` — applies pending migrations, then idempotently upserts reference
/// content (translated from the iOS `SampleData` / profile placeholders) and two dev accounts.
struct SeedCommand: AsyncCommand {
    struct Signature: CommandSignature {
        @Flag(name: "skip-demo-users", help: "Only seed reference content (places, AR, achievements, digital products).")
        var skipDemoUsers: Bool

        init() {}
    }

    var help: String { "Seeds places, AR experiences, achievements, Dalil digital products and dev demo users / sellers." }

    func run(using context: CommandContext, signature: Signature) async throws {
        let app = context.application
        try await app.autoMigrate()
        try await SeedData.seed(on: app.db, includeDemoUsers: !signature.skipDemoUsers, passwords: app.password.async)
        context.console.success("Seed complete.")
    }
}

enum SeedData {
    struct DemoUser {
        let email: String
        let password: String
        let displayName: String
        let userType: UserType
    }

    /// Dev-only credentials, documented in README.md. Never run the seed with demo users in production.
    static let demoTraveler = DemoUser(
        email: "traveler@dalil.dev", password: "DalilDemo123!", displayName: "Demo Traveler", userType: .traveler
    )
    static let demoBusiness = DemoUser(
        email: "business@dalil.dev", password: "DalilDemo123!", displayName: "Demo Business", userType: .business
    )

    static func seed(on db: any Database, includeDemoUsers: Bool, passwords: AsyncPasswordHasher) async throws {
        try await db.transaction { db in
            for place in places() { try await upsert(place, on: db) }
            for experience in arExperiences() { try await upsert(experience, on: db) }
            for achievement in achievements() { try await upsert(achievement, on: db) }
            try await StoreSeed.seedDigital(on: db)
        }
        guard includeDemoUsers else { return }

        let traveler = try await ensureUser(demoTraveler, on: db, passwords: passwords)
        _ = try await ensureUser(demoBusiness, on: db, passwords: passwords)
        try await db.transaction { db in
            try await StoreSeed.seedMarketplace(on: db, passwords: passwords)
        }

        let travelerID = try traveler.requireID()
        for slug in ["petra", "dead-sea"] {
            if let achievement = try await Achievement.query(on: db).filter(\.$slug == slug).first() {
                try await UserAchievements.grant(try achievement.requireID(), to: travelerID, on: db)
            }
        }
        let hasPosts = try await Post.query(on: db).filter(\.$author.$id == travelerID).count() > 0
        if !hasPosts, let petra = try await Place.query(on: db).filter(\.$slug == "petra").first() {
            try await Post(
                authorID: travelerID,
                title: "Sunrise at the Treasury",
                text: "Walked the Siq before the crowds arrived — Al-Khazneh glowing pink at 6am is unreal.",
                hashtags: ["Petra", "Jordan"],
                category: .historical,
                placeID: try petra.requireID(),
                location: "Petra, Jordan",
                imageURLs: []
            ).create(on: db)
        }
    }

    // MARK: - Content (mirrors Dalil/Data/Repositories/InMemory/SampleData.swift)

    private static let openDaily = OpeningHours.daily(DaySchedule(isOpen: true, openTime: "06:00", closeTime: "18:00"))

    static func places() -> [Place] {
        [
            makePlace(
                id: "7782cc42-6029-4891-99a4-ae9b14eebc34", slug: "petra",
                name: "Petra", subtitle: "The Rose City",
                description: "An ancient Nabataean city carved into rose-coloured sandstone cliffs in southern Jordan.",
                latitude: 30.3285, longitude: 35.4444, address: "Wadi Musa", city: "Petra",
                category: .historical, images: ["petra5", "gate_for_petra", "petra6"],
                rating: 4.8, reviewCount: 12_000,
                keyFacts: ["Built in the 5th century BCE", "UNESCO World Heritage Site", "One of the New 7 Wonders"],
                pricing: 50, accessibility: false
            ),
            makePlace(
                id: "76211455-2af2-49f2-9746-a182d3b15831", slug: "siq",
                name: "The Siq", subtitle: "Gateway to Petra",
                description: "A narrow 1.2 km gorge that leads to Al-Khazneh, the Treasury.",
                latitude: 30.3222, longitude: 35.4519, address: "Wadi Musa", city: "Petra",
                category: .historical, images: ["Siq"],
                rating: 4.7, reviewCount: 8_400,
                keyFacts: ["1.2 km long", "Walls up to 80 m high"],
                pricing: 0, accessibility: false
            ),
            makePlace(
                id: "0e721471-a968-46b2-a4fc-07147a85dc40", slug: "dead-sea",
                name: "Dead Sea", subtitle: "The Lowest Point on Earth",
                description: "A salt lake 430 m below sea level, famous for effortless floating.",
                latitude: 31.5590, longitude: 35.4732, address: "Sweimeh", city: "Dead Sea",
                category: .natural, images: ["DeadSea"],
                rating: 4.6, reviewCount: 9_100,
                keyFacts: ["430 m below sea level", "Nearly 10× saltier than the ocean"],
                pricing: 0, accessibility: true
            ),
        ]
    }

    static func arExperiences() -> [ARExperience] {
        let treasury = ARExperience()
        treasury.id = UUID(uuidString: "68b12c1a-98d0-43bc-b3de-f81bf53c0cca")
        treasury.slug = "petra-treasury"
        treasury.$place.id = UUID(uuidString: "7782cc42-6029-4891-99a4-ae9b14eebc34") ?? UUID()
        treasury.title = "Al-Khazneh"
        treasury.subtitle = "The Treasury of Petra"
        treasury.modelKind = .placeholder
        treasury.modelReference = nil
        treasury.initialSize = 0.35
        return [treasury]
    }

    /// The iOS profile currently shows one placeholder achievement per attraction (common, 100 XP).
    static func achievements() -> [Achievement] {
        let attractions = [
            "Petra", "Dead Sea", "Jerash", "Wadi Rum", "Aqaba", "Amman Citadel",
            "Mount Nebo", "Madaba", "Dana Biosphere Reserve", "Ajloun Castle",
            "Umm Qais", "Kerak Castle",
        ]
        return attractions.map { name in
            let achievement = Achievement()
            achievement.slug = slugify(name)
            achievement.title = name
            achievement.achievementDescription = "Visit \(name)."
            achievement.imageURL = ""
            achievement.rarity = .common
            achievement.xpReward = 100
            return achievement
        }
    }

    // MARK: - Upserts (keyed by slug)

    private static func upsert(_ place: Place, on db: any Database) async throws {
        guard let existing = try await Place.query(on: db).filter(\.$slug == place.slug).first() else {
            try await place.create(on: db)
            return
        }
        existing.name = place.name
        existing.subtitle = place.subtitle
        existing.placeDescription = place.placeDescription
        existing.latitude = place.latitude
        existing.longitude = place.longitude
        existing.address = place.address
        existing.city = place.city
        existing.category = place.category
        existing.images = place.images
        existing.rating = place.rating
        existing.reviewCount = place.reviewCount
        existing.keyFacts = place.keyFacts
        existing.openingHours = place.openingHours
        existing.pricing = place.pricing
        existing.accessibility = place.accessibility
        try await existing.save(on: db)
    }

    private static func upsert(_ experience: ARExperience, on db: any Database) async throws {
        guard let existing = try await ARExperience.query(on: db).filter(\.$slug == experience.slug).first() else {
            try await experience.create(on: db)
            return
        }
        existing.$place.id = experience.$place.id
        existing.title = experience.title
        existing.subtitle = experience.subtitle
        existing.modelKind = experience.modelKind
        existing.modelReference = experience.modelReference
        existing.initialSize = experience.initialSize
        try await existing.save(on: db)
    }

    private static func upsert(_ achievement: Achievement, on db: any Database) async throws {
        guard let existing = try await Achievement.query(on: db).filter(\.$slug == achievement.slug).first() else {
            try await achievement.create(on: db)
            return
        }
        existing.title = achievement.title
        existing.achievementDescription = achievement.achievementDescription
        existing.imageURL = achievement.imageURL
        existing.rarity = achievement.rarity
        existing.xpReward = achievement.xpReward
        try await existing.save(on: db)
    }

    static func ensureUser(_ demo: DemoUser, on db: any Database, passwords: AsyncPasswordHasher) async throws -> User {
        if let existing = try await User.find(email: demo.email, on: db) { return existing }
        let user = User(
            email: demo.email,
            passwordHash: try await passwords.hash(demo.password),
            userType: demo.userType,
            displayName: demo.displayName
        )
        try await user.create(on: db)
        return user
    }

    // MARK: - Helpers

    private static func makePlace(
        id: String, slug: String, name: String, subtitle: String, description: String,
        latitude: Double, longitude: Double, address: String, city: String,
        category: PlaceCategory, images: [String], rating: Double, reviewCount: Int,
        keyFacts: [String], pricing: Int, accessibility: Bool
    ) -> Place {
        let place = Place()
        place.id = UUID(uuidString: id)
        place.slug = slug
        place.name = name
        place.subtitle = subtitle
        place.placeDescription = description
        place.latitude = latitude
        place.longitude = longitude
        place.address = address
        place.city = city
        place.category = category
        place.images = images
        place.rating = rating
        place.reviewCount = reviewCount
        place.keyFacts = keyFacts
        place.openingHours = openDaily
        place.pricing = pricing
        place.accessibility = accessibility
        return place
    }

    static func slugify(_ name: String) -> String {
        name.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
    }
}
