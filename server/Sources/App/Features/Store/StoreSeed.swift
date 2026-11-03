import Fluent
import Vapor

/// Store seed content. Prices are JOD minor units (1 JOD = 1000). Images are iOS asset-catalog
/// names (`petra5`, `DeadSea`, …), like seeded places — the app resolves a non-URL image string as
/// a bundled asset. Ids are stable so the app and tests can reference them.
enum StoreSeed {
    // MARK: Digital (Dalil-owned, sold only via IAP) — reference content, seeded in every environment.

    struct DigitalItem {
        let id: String
        let appStoreProductID: String
        let category: ProductCategory
        let title: String
        let description: String
        let priceMinor: Int64
        let images: [String]
        let placeSlug: String?
        let city: String?
    }

    /// The canonical list of App Store product ids — `Dalil/Resources/Dalil.storekit`, the iOS in-memory
    /// `CommerceSampleData` and docs/API.md §7.5 mirror it. `priceMinor` is the display price; the
    /// charged price is whatever App Store Connect (or the `.storekit` file) sets.
    static let digitalItems: [DigitalItem] = [
        DigitalItem(
            id: "3eb95b0b-dedb-444b-847a-3325900134d0", appStoreProductID: "com.dalil.ar.petra.premium",
            category: .arTours, title: "Petra Premium AR Tour",
            description: "Unlock every AR reconstruction along the Siq and at Al-Khazneh, with narrated history.",
            priceMinor: 2_990, images: ["petra5", "gate_for_petra"], placeSlug: "petra", city: "Petra"
        ),
        DigitalItem(
            id: "c5f0a2e4-3b8d-4f61-9a7e-2d4c6b8e1f03", appStoreProductID: "com.dalil.ar.jerash.premium",
            category: .arTours, title: "Jerash Time Travel AR",
            description: "Chariots race in the Hippodrome and traders fill the Oval Plaza, overlaid on the ruins in front of you.",
            priceMinor: 2_490, images: ["gate_for_petra"], placeSlug: nil, city: "Jerash"
        ),
        DigitalItem(
            id: "f4d92de1-91be-4d80-800a-dc27a70a1987", appStoreProductID: "com.dalil.guide.amman.food",
            category: .guides, title: "Amman Food Guide",
            description: "40 hand-picked spots from Rainbow Street falafel to downtown knafeh, with offline maps.",
            priceMinor: 1_990, images: ["petra6"], placeSlug: nil, city: "Amman"
        ),
        DigitalItem(
            id: "9a3e7c51-6d2f-4b8a-8e15-7f0b3c9d2a64", appStoreProductID: "com.dalil.guide.wadirum.nightsky",
            category: .guides, title: "Wadi Rum Night Sky Guide",
            description: "Point your phone at the desert sky to name the stars the Bedouin have navigated by for centuries.",
            priceMinor: 1_490, images: ["Siq"], placeSlug: nil, city: "Wadi Rum"
        ),
        DigitalItem(
            id: "1ebaee36-7dfb-4227-be5e-5fa27cf9ab2a", appStoreProductID: "com.dalil.cosmetic.frame.golden",
            category: .cosmetics, title: "Golden Profile Frame",
            description: "A golden Nabataean frame for your Dalil profile picture.",
            priceMinor: 990, images: ["gate_for_petra"], placeSlug: nil, city: nil
        ),
        DigitalItem(
            id: "fa2d344f-72aa-4e7a-b1c7-58afbb19c77b", appStoreProductID: "com.dalil.pro.monthly",
            category: .subscription, title: "Dalil Pro (Monthly)",
            description: "Auto-renewing monthly subscription: all premium AR tours and city guides while subscribed.",
            priceMinor: 3_990, images: ["augmented-reality"], placeSlug: nil, city: nil
        ),
    ]

    // MARK: Marketplace demo data — dev only (skipped with `--skip-demo-users`).

    struct DemoSeller {
        let id: String
        let user: SeedData.DemoUser
        let storeName: String
        let bio: String
        let city: String
        let logo: String
        let cover: String
        let rating: Double
        let reviewCount: Int
        let isVerified: Bool
        let products: [DemoProduct]
    }

    struct DemoProduct {
        let id: String
        let kind: ProductKind
        let category: ProductCategory
        let title: String
        let description: String
        let priceMinor: Int64
        let images: [String]
        let stock: Int?
        let placeSlug: String?
        let city: String
        let rating: Double
        let reviewCount: Int
    }

    private static func demoBusiness(_ email: String, _ name: String) -> SeedData.DemoUser {
        SeedData.DemoUser(email: email, password: "DalilDemo123!", displayName: name, userType: .business)
    }

    static let sellers: [DemoSeller] = [
        DemoSeller(
            id: "db43f9ba-d2de-414a-9006-611fe001458a", user: SeedData.demoBusiness,
            storeName: "Wadi Musa Silver Workshop",
            bio: "Family silversmiths at the gate of Petra since 1987. Every piece is hand-made in Wadi Musa.",
            city: "Petra", logo: "petra6", cover: "petra5", rating: 4.8, reviewCount: 214, isVerified: true,
            products: [
                DemoProduct(id: "7260a1fe-2e7c-4546-8285-e6d75dbafe87", kind: .physical, category: .souvenirs,
                            title: "Nabataean Sun Pendant", description: "Sterling silver pendant inspired by Nabataean sun motifs, 2.5 cm.",
                            priceMinor: 35_000, images: ["petra6"], stock: 12, placeSlug: "petra", city: "Petra", rating: 4.9, reviewCount: 61),
                DemoProduct(id: "6d65d2a1-3f84-4faf-89da-a0a741ade3b1", kind: .physical, category: .crafts,
                            title: "Treasury Façade Ring", description: "Hand-engraved silver ring showing the façade of Al-Khazneh.",
                            priceMinor: 28_000, images: ["gate_for_petra"], stock: 8, placeSlug: "petra", city: "Petra", rating: 4.7, reviewCount: 38),
                DemoProduct(id: "f7d5590a-180d-4301-a617-58a52add43ea", kind: .physical, category: .crafts,
                            title: "Silver Filigree Earrings", description: "Delicate Bedouin-style filigree, sterling silver.",
                            priceMinor: 22_000, images: ["petra5"], stock: 15, placeSlug: nil, city: "Petra", rating: 4.6, reviewCount: 27),
                DemoProduct(id: "dd0c10fc-d1ba-4d2f-8aeb-253033bc254a", kind: .experience, category: .workshops,
                            title: "Silversmithing Workshop (2 h)", description: "Make your own silver charm with our master silversmith. Tea included.",
                            priceMinor: 45_000, images: ["petra6", "Siq"], stock: nil, placeSlug: "petra", city: "Petra", rating: 4.9, reviewCount: 88),
            ]
        ),
        DemoSeller(
            id: "5c042fc9-afeb-4953-b1e1-410c30e43187", user: demoBusiness("madaba@dalil.dev", "Madaba Mosaic Studio"),
            storeName: "Madaba Mosaic Studio",
            bio: "Mosaic artisans from the City of Mosaics, keeping the Byzantine craft alive stone by stone.",
            city: "Madaba", logo: "gate_for_petra", cover: "petra5", rating: 4.9, reviewCount: 180, isVerified: true,
            products: [
                DemoProduct(id: "551ce075-24f9-4a9f-997a-3ba3c050d3d8", kind: .physical, category: .crafts,
                            title: "Tree of Life Mosaic (30 cm)", description: "Hand-set natural stone mosaic, framed and ready to hang.",
                            priceMinor: 65_000, images: ["gate_for_petra"], stock: 5, placeSlug: nil, city: "Madaba", rating: 4.9, reviewCount: 44),
                DemoProduct(id: "82ded75a-8e11-4588-abaa-177fa84aae58", kind: .physical, category: .souvenirs,
                            title: "Madaba Map Coaster Set", description: "Four stone coasters featuring details of the 6th-century Madaba Map.",
                            priceMinor: 12_000, images: ["petra5"], stock: 40, placeSlug: nil, city: "Madaba", rating: 4.5, reviewCount: 73),
                DemoProduct(id: "a8a615eb-e0e6-4052-be4b-3370e265d8e0", kind: .experience, category: .workshops,
                            title: "Mosaic-Making Workshop", description: "Three hours in the studio — leave with your own 15 cm mosaic.",
                            priceMinor: 30_000, images: ["gate_for_petra", "petra6"], stock: nil, placeSlug: nil, city: "Madaba", rating: 4.8, reviewCount: 52),
            ]
        ),
        DemoSeller(
            id: "aed71560-686e-483b-9da6-7bcfd80c73b5", user: demoBusiness("deadsea@dalil.dev", "Dead Sea Cosmetics Co-op"),
            storeName: "Dead Sea Cosmetics Co-op",
            bio: "A women-led co-operative from Sweimeh making mineral skincare with Dead Sea mud and salt.",
            city: "Dead Sea", logo: "DeadSea", cover: "DeadSea", rating: 4.6, reviewCount: 320, isVerified: false,
            products: [
                DemoProduct(id: "e032cee8-7b17-4bdf-bada-ffa67dcc0206", kind: .physical, category: .cosmetics,
                            title: "Dead Sea Mud Mask (250 g)", description: "Pure black mineral mud, nothing added.",
                            priceMinor: 8_500, images: ["DeadSea"], stock: 100, placeSlug: "dead-sea", city: "Dead Sea", rating: 4.6, reviewCount: 140),
                DemoProduct(id: "8f69803e-c473-47f7-8275-eae0f665700f", kind: .physical, category: .cosmetics,
                            title: "Mineral Salt Scrub", description: "Dead Sea salt with olive oil and lavender, 300 g.",
                            priceMinor: 9_500, images: ["DeadSea"], stock: 80, placeSlug: "dead-sea", city: "Dead Sea", rating: 4.5, reviewCount: 96),
                DemoProduct(id: "5d9e1e75-67f5-483a-814d-6f419c7db5c3", kind: .physical, category: .souvenirs,
                            title: "Dead Sea Gift Box", description: "Mud mask, salt scrub and olive-oil soap in a hand-woven box.",
                            priceMinor: 24_000, images: ["DeadSea"], stock: 25, placeSlug: nil, city: "Dead Sea", rating: 4.7, reviewCount: 58),
                DemoProduct(id: "89c1090d-e56b-45ff-8017-230d37c0ab60", kind: .experience, category: .tours,
                            title: "Float & Mud Spa Morning", description: "Private beach access, guided mud ritual and a fresh-water shower.",
                            priceMinor: 40_000, images: ["DeadSea"], stock: nil, placeSlug: "dead-sea", city: "Dead Sea", rating: 4.4, reviewCount: 35),
            ]
        ),
        DemoSeller(
            id: "67466ebe-62e7-4589-9a5c-1b66c3b6836a", user: demoBusiness("wadirum@dalil.dev", "Wadi Rum Camp & Tours"),
            storeName: "Wadi Rum Camp & Tours",
            bio: "Zalabia Bedouin guides. Jeep tours, camel treks and nights under the desert stars.",
            city: "Wadi Rum", logo: "Siq", cover: "petra5", rating: 4.7, reviewCount: 410, isVerified: true,
            products: [
                DemoProduct(id: "059a76bc-a2e7-4d70-b03a-93a28f557860", kind: .experience, category: .tours,
                            title: "Full-Day Jeep Tour", description: "Lawrence's Spring, Khazali Canyon and the red dunes, lunch included.",
                            priceMinor: 85_000, images: ["Siq", "petra5"], stock: nil, placeSlug: nil, city: "Wadi Rum", rating: 4.8, reviewCount: 190),
                DemoProduct(id: "8f1540e2-5911-4234-9168-af8d599ee414", kind: .experience, category: .tours,
                            title: "Bedouin Camp Overnight", description: "Zarb dinner cooked in the sand, fire-side music and a desert tent.",
                            priceMinor: 120_000, images: ["petra5"], stock: nil, placeSlug: nil, city: "Wadi Rum", rating: 4.9, reviewCount: 155),
                DemoProduct(id: "aba74d90-7034-41d8-b677-fa6e99d1f48b", kind: .experience, category: .tours,
                            title: "Sunset Camel Trek", description: "Two hours by camel to the best sunset ridge in the valley.",
                            priceMinor: 35_000, images: ["Siq"], stock: nil, placeSlug: nil, city: "Wadi Rum", rating: 4.6, reviewCount: 77),
                DemoProduct(id: "2cb24a3a-821d-453c-b8fc-ba016dc1d440", kind: .physical, category: .souvenirs,
                            title: "Bedouin Coffee Set", description: "Brass dallah and four finjan cups, with cardamom coffee.",
                            priceMinor: 18_000, images: ["petra6"], stock: 20, placeSlug: nil, city: "Wadi Rum", rating: 4.5, reviewCount: 41),
                DemoProduct(id: "0b6a1ffa-df71-4c17-bdee-05db5707093e", kind: .experience, category: .tours,
                            title: "Petra by Night Guided Walk", description: "Candle-lit Siq walk to the Treasury with a Bedouin storyteller.",
                            priceMinor: 30_000, images: ["Siq", "gate_for_petra"], stock: nil, placeSlug: "petra", city: "Petra", rating: 4.7, reviewCount: 120),
            ]
        ),
    ]

    // MARK: - Seeding

    static func seedDigital(on db: any Database) async throws {
        for item in digitalItems {
            let existing = try await Product.query(on: db).filter(\.$appStoreProductID == item.appStoreProductID).first()
            let product = existing ?? Product()
            if existing == nil {
                product.id = UUID(uuidString: item.id)
                product.rating = 0
                product.reviewCount = 0
            }
            product.kind = .digital
            product.category = item.category
            product.sellerID = nil
            product.appStoreProductID = item.appStoreProductID
            product.title = item.title
            product.productDescription = item.description
            product.priceMinor = item.priceMinor
            product.currency = "JOD"
            product.imageURLs = item.images
            product.stock = nil
            product.placeID = try await placeID(item.placeSlug, on: db)
            product.city = item.city
            product.isActive = true
            try await product.save(on: db)
        }
    }

    static func seedMarketplace(on db: any Database, passwords: AsyncPasswordHasher) async throws {
        for seller in sellers {
            let user = try await SeedData.ensureUser(seller.user, on: db, passwords: passwords)
            let userID = try user.requireID()
            let existing = try await SellerProfile.query(on: db).filter(\.$user.$id == userID).first()
            let profile = existing ?? SellerProfile(
                userID: userID, storeName: seller.storeName, bio: seller.bio, logoURL: nil, coverURL: nil, city: seller.city
            )
            if existing == nil { profile.id = UUID(uuidString: seller.id) }
            profile.storeName = seller.storeName
            profile.bio = seller.bio
            profile.city = seller.city
            profile.logoURL = seller.logo
            profile.coverURL = seller.cover
            profile.rating = seller.rating
            profile.reviewCount = seller.reviewCount
            profile.isVerified = seller.isVerified
            try await profile.save(on: db)
            let sellerID = try profile.requireID()

            for item in seller.products {
                guard let id = UUID(uuidString: item.id) else { continue }
                let existing = try await Product.find(id, on: db)
                let product = existing ?? Product()
                if existing == nil {
                    product.id = id
                    // Stock is only set on first seed so demo orders are not undone by re-seeding.
                    product.stock = item.stock
                    product.isActive = true
                }
                product.kind = item.kind
                product.category = item.category
                product.sellerID = sellerID
                product.appStoreProductID = nil
                product.title = item.title
                product.productDescription = item.description
                product.priceMinor = item.priceMinor
                product.currency = "JOD"
                product.imageURLs = item.images
                product.placeID = try await placeID(item.placeSlug, on: db)
                product.city = item.city
                product.rating = item.rating
                product.reviewCount = item.reviewCount
                try await product.save(on: db)
            }
        }
    }

    private static func placeID(_ slug: String?, on db: any Database) async throws -> UUID? {
        guard let slug else { return nil }
        return try await Place.query(on: db).filter(\.$slug == slug).first()?.id
    }
}
