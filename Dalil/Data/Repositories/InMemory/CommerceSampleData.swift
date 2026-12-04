//
//  CommerceSampleData.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Seed content for the in-memory Store: Jordanian makers, local experiences and Dalil's digital items.
/// Images are asset names (`petra-monastery-above`, `petra-treasury-camels`…) or `art:<palette>:<symbol>` placeholders drawn by `StoreImage`.
nonisolated enum CommerceSampleData {

  // MARK: - Users

  /// Business user who owns "Nabataean Silver House" — signs in to the seller hub.
  static let businessUser = UserModel(
    id: "sample-business",
    email: "business@dalil.dev",
    userType: .Business,
    displayName: "Rami Nawafleh",
    bio: "Third-generation silversmith in Wadi Musa",
    avatarURL: nil,
    stats: UserStats(level: 5, currentXP: 420, nextLevelXP: 600, currentTitle: "Local Artisan", stampsCollected: 9, placesVisited: 14),
    settings: .defaults,
    createdAt: Date(timeIntervalSinceNow: -400 * day),
    updatedAt: Date()
  )

  static let businessPassword = SampleData.travelerPassword

  // MARK: - Sellers
  static let silverHouse = SellerProfile(
    id: "seller-silver-house", userId: businessUser.id, storeName: "Nabataean Silver House",
    bio: "Hand-hammered silver inspired by the carvings of Petra, made in our Wadi Musa workshop since 1987.",
    logoURL: "art:silver:seal.fill", coverURL: "petra-treasury-camels", city: "Petra",
    rating: 4.9, reviewCount: 212, isVerified: true, productCount: 0, createdAt: Date(timeIntervalSinceNow: -380 * day)
  )
  static let mosaicStudio = SellerProfile(
    id: "seller-madaba-mosaic", userId: "user-madaba-mosaic", storeName: "Madaba Mosaic Studio",
    bio: "Stone-by-stone mosaics in the tradition of the 6th-century Madaba Map, cut and set by hand.",
    logoURL: "art:mosaic:square.grid.3x3.fill", coverURL: "art:mosaic:square.grid.3x3.fill", city: "Madaba",
    rating: 4.8, reviewCount: 168, isVerified: true, productCount: 0, createdAt: Date(timeIntervalSinceNow: -300 * day)
  )
  static let deadSeaCoop = SellerProfile(
    id: "seller-dead-sea-coop", userId: "user-dead-sea-coop", storeName: "Ghor Women's Mineral Co-op",
    bio: "A women-run cooperative crafting mud, salt and olive-oil care products on the shores of the Dead Sea.",
    logoURL: "art:sea:drop.fill", coverURL: "art:sea:water.waves", city: "Dead Sea",
    rating: 4.7, reviewCount: 341, isVerified: true, productCount: 0, createdAt: Date(timeIntervalSinceNow: -260 * day)
  )
  static let rumCamp = SellerProfile(
    id: "seller-rum-stars", userId: "user-rum-stars", storeName: "Rum Stars Camp",
    bio: "Zalabia Bedouin hosts running jeep safaris, sunset dunes and nights under the clearest skies in Jordan.",
    logoURL: "art:night:moon.stars.fill", coverURL: "art:dune:sun.horizon.fill", city: "Wadi Rum",
    rating: 4.9, reviewCount: 527, isVerified: true, productCount: 0, createdAt: Date(timeIntervalSinceNow: -500 * day)
  )
  static let siqGuides = SellerProfile(
    id: "seller-siq-trails", userId: "user-siq-trails", storeName: "Siq Trails Guides",
    bio: "Licensed Petra guides born in the Bdoul community. Back trails, sunrise starts, real stories.",
    logoURL: "art:rose:figure.hiking", coverURL: "dalil-compass-mark", city: "Petra",
    rating: 4.8, reviewCount: 289, isVerified: true, productCount: 0, createdAt: Date(timeIntervalSinceNow: -420 * day)
  )
  static let ammanTaste = SellerProfile(
    id: "seller-amman-taste", userId: "user-amman-taste", storeName: "Amman Taste Walks",
    bio: "Falafel at dawn, knafeh at midnight. Small-group food walks through downtown Amman.",
    logoURL: "art:spice:fork.knife", coverURL: "art:spice:cup.and.saucer.fill", city: "Amman",
    rating: 4.6, reviewCount: 133, isVerified: false, productCount: 0, createdAt: Date(timeIntervalSinceNow: -120 * day)
  )
  static let loomCollective = SellerProfile(
    id: "seller-mukawir-loom", userId: "user-mukawir-loom", storeName: "Mukawir Loom Collective",
    bio: "Hand-spun, naturally dyed wool woven on ground looms by women in Mukawir.",
    logoURL: "art:loom:circle.hexagongrid.fill", coverURL: "art:loom:circle.hexagongrid.fill", city: "Madaba",
    rating: 4.8, reviewCount: 96, isVerified: true, productCount: 0, createdAt: Date(timeIntervalSinceNow: -200 * day)
  )

  static let sellers = [silverHouse, mosaicStudio, deadSeaCoop, rumCamp, siqGuides, ammanTaste, loomCollective]

  // MARK: - Products

  static let featuredProductIds = ["exp-rum-sunset", "phys-sun-pendant", "exp-petra-monastery", "phys-madaba-tile"]

  static let products: [Product] = [
    // Experiences
    product("exp-rum-sunset", .experience, .tours, "Sunset Jeep Safari & Stargazing",
            "Four hours across red dunes and sandstone arches with a Zalabia Bedouin driver. Watch the sun drop behind Jebel Umm al-Ishrin, share sage tea by the fire, then lie back for a guided tour of the night sky. Includes dinner cooked in a zarb sand oven.",
            55_000, ["art:dune:sun.horizon.fill", "art:night:moon.stars.fill"], rumCamp, stock: nil, city: "Wadi Rum", rating: 4.9, reviews: 412, age: 20),
    product("exp-rum-bubble", .experience, .tours, "Overnight Bubble Tent Under the Stars",
            "A private transparent dome deep in the protected area. Dinner, breakfast, and a 2-hour jeep tour included. Bring layers — desert nights get cold.",
            120_000, ["art:night:moon.stars.fill", "art:dune:sun.horizon.fill"], rumCamp, stock: nil, city: "Wadi Rum", rating: 4.8, reviews: 233, age: 34),
    product("exp-petra-monastery", .experience, .tours, "Little Petra & Monastery Back Trail",
            "Skip the crowds on the Siq. Start at Siq al-Barid, climb the ancient back trail, and reach Ad-Deir before the tour buses. Six hours with a Bdoul guide, lunch in a Bedouin cave.",
            48_000, ["petra-monastery-above", "petra-monastery-cave-frame", "petra-treasury-camels"], siqGuides, stock: nil, placeId: "petra", city: "Petra", rating: 4.9, reviews: 301, age: 12),
    product("exp-petra-night", .experience, .tours, "Petra by Night, Guided",
            "Walk the candle-lit Siq to the Treasury with a local storyteller, then listen to Bedouin music under the stars. Runs on the official Petra by Night evenings.",
            32_000, ["dalil-compass-mark", "petra-monastery-cave-frame"], siqGuides, stock: nil, placeId: "petra", city: "Petra", rating: 4.7, reviews: 188, age: 40),
    product("exp-silver-workshop", .experience, .workshops, "Silversmithing Workshop in Wadi Musa",
            "Spend an afternoon at the bench. Learn to saw, file and stamp Nabataean motifs, and leave with a pendant you made yourself. All tools provided; no experience needed.",
            35_000, ["petra-treasury-camels", "art:silver:hammer.fill"], silverHouse, stock: nil, placeId: "petra", city: "Petra", rating: 4.9, reviews: 77, age: 8),
    product("exp-mosaic-class", .experience, .workshops, "Mosaic-Making Masterclass",
            "Cut stone tesserae the traditional way and set a 20×20 cm panel of your own design. Includes mint tea and a visit to St. George's Church to see the Madaba Map.",
            30_000, ["art:mosaic:square.grid.3x3.fill"], mosaicStudio, stock: nil, city: "Madaba", rating: 4.8, reviews: 64, age: 26),
    product("exp-amman-food", .experience, .tours, "Downtown Amman Food Walk",
            "Ten tastings in three hours: Hashem's falafel, Habibah knafeh, fresh juice on Rainbow Street, and the best hummus you've never heard of. Small groups of 8.",
            28_000, ["art:spice:fork.knife", "art:spice:cup.and.saucer.fill"], ammanTaste, stock: nil, city: "Amman", rating: 4.6, reviews: 97, age: 15),
    product("exp-mansaf-class", .experience, .workshops, "Mansaf Home-Cooking Class",
            "Cook Jordan's national dish with Umm Khaled in her Jabal Amman kitchen — from soaking jameed to the final sprinkle of toasted pine nuts. Then eat it the traditional way.",
            40_000, ["art:spice:frying.pan.fill"], ammanTaste, stock: nil, city: "Amman", rating: 4.9, reviews: 51, age: 50),
    product("exp-dead-sea-ritual", .experience, .tours, "Dead Sea Float & Mud Ritual",
            "Float 430 m below sea level, then a guided mineral-mud ritual at our co-op's beach hut. Towels, fresh-water shower and a take-home salt scrub included.",
            25_000, ["art:sea:water.waves", "art:sea:drop.fill"], deadSeaCoop, stock: nil, city: "Dead Sea", rating: 4.7, reviews: 140, age: 22),

    // Souvenirs & crafts
    product("phys-sun-pendant", .physical, .crafts, "Nabataean Sun Pendant",
            "Sterling silver pendant hand-stamped with the sun disc carved above Petra's tombs. 2.5 cm, on an 18\" chain. Each piece is slightly different.",
            38_500, ["petra-treasury-camels", "art:silver:sun.max.fill"], silverHouse, stock: 7, city: "Petra", rating: 4.9, reviews: 86, age: 3),
    product("phys-treasury-cuff", .physical, .crafts, "Hand-hammered Treasury Cuff",
            "A wide sterling cuff with the columns of Al-Khazneh chased in relief. Adjustable; fits most wrists.",
            64_000, ["art:silver:seal.fill", "petra-treasury-camels"], silverHouse, stock: 3, city: "Petra", rating: 5.0, reviews: 21, age: 18),
    product("phys-filigree-earrings", .physical, .crafts, "Rose City Filigree Earrings",
            "Delicate silver filigree drops with a rose-sandstone bead. Hypoallergenic hooks.",
            24_750, ["art:silver:sparkle", "art:rose:sparkle"], silverHouse, stock: 12, city: "Petra", rating: 4.8, reviews: 44, age: 6),
    product("phys-madaba-tile", .physical, .crafts, "Madaba Map Mini Mosaic",
            "A 15×15 cm stone mosaic of Jerusalem from the Madaba Map, set by hand on a travertine base. Ships with wall fixings.",
            89_000, ["art:mosaic:square.grid.3x3.fill"], mosaicStudio, stock: 2, city: "Madaba", rating: 4.9, reviews: 38, age: 9),
    product("phys-bird-coasters", .physical, .crafts, "Byzantine Bird Coaster Set",
            "Four mosaic coasters with the birds of Mount Nebo's chapel floors. Cork-backed and sealed.",
            18_500, ["art:mosaic:bird.fill"], mosaicStudio, stock: 20, city: "Madaba", rating: 4.7, reviews: 59, age: 28),
    product("phys-mud-mask", .physical, .cosmetics, "Black Mineral Mud Mask, 250 g",
            "Pure Dead Sea mud enriched with olive oil from the Jordan Valley. Deep-cleansing, gentle enough for weekly use.",
            9_900, ["art:sea:water.waves", "art:sea:drop.fill"], deadSeaCoop, stock: 40, city: "Dead Sea", rating: 4.6, reviews: 210, age: 5),
    product("phys-bath-salts", .physical, .cosmetics, "Mineral Bath Salt Trio",
            "Lavender, rosemary and unscented Dead Sea salts in recycled glass jars, 3 × 200 g.",
            14_500, ["art:sea:sparkles"], deadSeaCoop, stock: 25, city: "Dead Sea", rating: 4.7, reviews: 132, age: 11),
    product("phys-cushion-cover", .physical, .apparel, "Hand-woven Bedouin Cushion Cover",
            "Naturally dyed wool in madder red and indigo, woven on a ground loom. 45×45 cm, zip closure.",
            32_000, ["art:loom:circle.hexagongrid.fill"], loomCollective, stock: 6, city: "Madaba", rating: 4.9, reviews: 27, age: 14),
    product("phys-sage-tea", .physical, .food, "Wadi Rum Sage & Za'atar Tin",
            "The camp's own blend of wild desert sage and za'atar. Brew it sweet, the Bedouin way. 120 g.",
            6_500, ["art:spice:leaf.fill"], rumCamp, stock: 0, city: "Wadi Rum", rating: 4.8, reviews: 305, age: 30),

    // Dalil digital (In-App Purchase only). Canonical App Store ids + JOD display prices = migration `20261120002000_reference_data.sql`.
    digital("dig-petra-ar", .arTours, "Petra Premium AR Tour", appStoreId: "com.dalil.ar.petra.premium",
            "Rebuild Petra around you. Eight life-size AR reconstructions — from Al-Khazneh's lost facade to the Great Temple's colonnade — with narration by a Nabataean historian and offline maps.",
            2_990, image: "art:aurora:arkit", placeId: "petra", rating: 4.9, reviews: 1_204, age: 2),
    digital("dig-jerash-ar", .arTours, "Jerash Time Travel AR", appStoreId: "com.dalil.ar.jerash.premium",
            "Watch chariots race in the Hippodrome and the Oval Plaza fill with traders, overlaid on the ruins in front of you.",
            2_490, image: "art:night:building.columns.fill", rating: 4.7, reviews: 388, age: 45),
    digital("dig-amman-food", .guides, "Amman Food Guide", appStoreId: "com.dalil.guide.amman.food",
            "62 hand-picked spots from street stalls to family kitchens, with dish-by-dish ordering tips in Arabic and English. Works offline.",
            1_990, image: "art:spice:book.pages.fill", rating: 4.8, reviews: 642, age: 60),
    digital("dig-rum-sky", .guides, "Wadi Rum Night Sky Guide", appStoreId: "com.dalil.guide.wadirum.nightsky",
            "Point your phone at the desert sky to name stars the Bedouin have navigated by for centuries.",
            1_490, image: "art:night:moon.stars.fill", rating: 4.6, reviews: 210, age: 75),
    digital("dig-golden-frame", .cosmetics, "Golden Profile Frame", appStoreId: "com.dalil.cosmetic.frame.golden",
            "A hand-illustrated gold frame for your Dalil profile, inspired by Nabataean capitals. Shows on your posts and in the community.",
            990, image: "art:gold:laurel.leading", rating: 4.5, reviews: 98, age: 90),
    digital("dig-dalil-pro", .subscription, "Dalil Pro", appStoreId: "com.dalil.pro.monthly",
            "Every premium AR tour and city guide, offline maps, and early access to new places. Billed monthly; cancel anytime in Settings.",
            3_990, image: "art:gold:crown.fill", rating: 4.8, reviews: 2_310, age: 1)
  ]

  // MARK: - Store

  /// Commerce state over `base`, seeded with sellers, listings, past orders and one owned guide.
  /// Also adds `businessUser` to `base.users`.
  @MainActor
  static func makeStore(base: InMemoryStore) -> InMemoryCommerceStore {
    base.users[businessUser.id] = businessUser
    let store = InMemoryCommerceStore(base: base, sellers: sellers, products: products)
    for seller in sellers {
      store.refreshProductCount(sellerId: seller.id)
    }
    seedOrders(into: store, buyer: SampleData.traveler)
    store.entitlements[SampleData.traveler.id] = [
      Entitlement(productId: "dig-amman-food", appStoreProductId: "com.dalil.guide.amman.food",
                  originalTransactionId: "2000000000000001", purchasedAt: Date(timeIntervalSinceNow: -12 * day), expiresAt: nil)
    ]
    return store
  }

  // MARK: - Helpers
  private static let day: TimeInterval = 86_400

  private static let travelerAddress = Address(
    fullName: "Muath Omarieh", phone: "+962 79 555 0142", line1: "18 Rainbow Street", line2: "Apt 3",
    city: "Amman", country: "JO", postalCode: "11181"
  )

  @MainActor
  private static func seedOrders(into store: InMemoryCommerceStore, buyer: UserModel) {
    let seeds: [(id: String, lines: [(String, Int)], status: OrderStatus, daysAgo: Double, tracking: String?)] = [
      ("4f1c2b7e-0a8d-4e55-9a51-6f2d1c3b9a01", [("phys-sun-pendant", 1), ("phys-filigree-earrings", 1)], .paid, 0.2, nil),
      ("9b7e3d10-55c2-4a1f-8e6b-2c4d9f0a7b12", [("phys-treasury-cuff", 1)], .shipped, 4, "JO-ARAMEX-482915"),
      ("c3a9e6f2-1d4b-4c8e-b7a0-5e2f8d1c6a23", [("exp-silver-workshop", 2), ("phys-mud-mask", 2)], .delivered, 21, "JO-ARAMEX-310774")
    ]
    for seed in seeds {
      let created = Date(timeIntervalSinceNow: -seed.daysAgo * day)
      let items = seed.lines.compactMap { productId, quantity -> OrderItem? in
        guard let product = products.first(where: { $0.id == productId }) else { return nil }
        return OrderItem(productId: product.id, title: product.title, imageURL: product.coverImage,
                         unitPriceMinor: product.priceMinor, quantity: quantity, sellerId: product.seller?.id)
      }
      let subtotal = items.reduce(0) { $0 + $1.unitPriceMinor * $1.quantity }
      let hasPhysical = seed.lines.contains { line in products.first { $0.id == line.0 }?.kind == .physical }
      let shippingSellers = Set(seed.lines.compactMap { line in products.first { $0.id == line.0 && $0.kind == .physical }?.seller?.id })
      let shipping = store.shippingFlatMinor * shippingSellers.count
      let order = Order(
        id: seed.id, items: items, subtotalMinor: subtotal, shippingMinor: shipping, totalMinor: subtotal + shipping,
        currency: "JOD", status: seed.status, shippingAddress: hasPhysical ? travelerAddress : nil,
        createdAt: created, updatedAt: created
      )
      store.orders.append(InMemoryCommerceStore.StoredOrder(buyerId: buyer.id, order: order))

      for (index, group) in Dictionary(grouping: items, by: { $0.sellerId ?? "" }).sorted(by: { $0.key < $1.key }).enumerated() {
        let groupHasPhysical = group.value.contains { item in products.first { $0.id == item.productId }?.kind == .physical }
        store.sellerOrders.append(SellerOrder(
          id: "\(seed.id.prefix(8))-s\(index)", orderId: seed.id, buyer: buyer.summary, items: group.value,
          subtotalMinor: group.value.reduce(0) { $0 + $1.unitPriceMinor * $1.quantity }, currency: "JOD",
          status: seed.status, shippingAddress: groupHasPhysical ? travelerAddress : nil,
          trackingNumber: groupHasPhysical ? seed.tracking : nil, createdAt: created, updatedAt: created
        ))
      }
    }
  }

  private static func product(
    _ id: String, _ kind: ProductKind, _ category: ProductCategory, _ title: String, _ description: String,
    _ priceMinor: Int, _ images: [String], _ seller: SellerProfile, stock: Int?, placeId: String? = nil,
    city: String, rating: Double, reviews: Int, age: Double
  ) -> Product {
    let created = Date(timeIntervalSinceNow: -age * day)
    return Product(
      id: id, kind: kind, category: category, title: title, description: description, priceMinor: priceMinor,
      currency: "JOD", imageURLs: images, seller: seller.summary, stock: stock, appStoreProductId: nil,
      placeId: placeId, city: city, rating: rating, reviewCount: reviews, isActive: true, isOwned: false,
      createdAt: created, updatedAt: created
    )
  }

  private static func digital(
    _ id: String, _ category: ProductCategory, _ title: String, appStoreId: String, _ description: String,
    _ priceMinor: Int, image: String, placeId: String? = nil, rating: Double, reviews: Int, age: Double
  ) -> Product {
    let created = Date(timeIntervalSinceNow: -age * day)
    return Product(
      id: id, kind: .digital, category: category, title: title, description: description, priceMinor: priceMinor,
      currency: "JOD", imageURLs: [image], seller: nil, stock: nil, appStoreProductId: appStoreId,
      placeId: placeId, city: nil, rating: rating, reviewCount: reviews, isActive: true, isOwned: false,
      createdAt: created, updatedAt: created
    )
  }
}
