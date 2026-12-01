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
  static let places: [Place] = [
    Place(
      id: "petra",
      name: "Petra",
      subtitle: "The Rose City",
      description: "An ancient Nabataean city carved into rose-coloured sandstone cliffs in southern Jordan.",
      location: GeoLocation(latitude: 30.3285, longitude: 35.4444, address: "Wadi Musa", city: "Petra"),
      category: .historical,
      images: ["petra5", "gate_for_petra", "petra6"],
      rating: 4.8,
      reviewCount: 12_000,
      keyFacts: ["Built in the 5th century BCE", "UNESCO World Heritage Site", "One of the New 7 Wonders"],
      openingHours: openDaily,
      pricing: 50,
      accessibility: false,
      createdAt: Date(),
      updatedAt: Date()
    ),
    Place(
      id: "siq",
      name: "The Siq",
      subtitle: "Gateway to Petra",
      description: "A narrow 1.2 km gorge that leads to Al-Khazneh, the Treasury.",
      location: GeoLocation(latitude: 30.3222, longitude: 35.4519, address: "Wadi Musa", city: "Petra"),
      category: .historical,
      images: ["siq"],
      rating: 4.7,
      reviewCount: 8_400,
      keyFacts: ["1.2 km long", "Walls up to 80 m high"],
      openingHours: openDaily,
      pricing: 0,
      accessibility: false,
      createdAt: Date(),
      updatedAt: Date()
    ),
    Place(
      id: "dead-sea",
      name: "Dead Sea",
      subtitle: "The Lowest Point on Earth",
      description: "A salt lake 430 m below sea level, famous for effortless floating.",
      location: GeoLocation(latitude: 31.5590, longitude: 35.4732, address: "Sweimeh", city: "Dead Sea"),
      category: .natural,
      images: ["DeadSea"],
      rating: 4.6,
      reviewCount: 9_100,
      keyFacts: ["430 m below sea level", "Nearly 10× saltier than the ocean"],
      openingHours: openDaily,
      pricing: 0,
      accessibility: true,
      createdAt: Date(),
      updatedAt: Date()
    ),
    Place(
      id: "qusayr-amra",
      name: "Qusayr Amra",
      subtitle: "The Painted Desert Castle",
      description: "An early 8th-century Umayyad bathhouse and hunting lodge in the eastern desert, famous for its frescoes of hunting scenes, musicians and a domed ceiling painted with the zodiac sky.",
      location: GeoLocation(latitude: 31.8019, longitude: 36.5867, address: "Highway 40, Eastern Desert", city: "Al-Azraq"),
      category: .historical,
      images: [],
      rating: 0,
      reviewCount: 0,
      keyFacts: ["Built in the early 8th century", "UNESCO World Heritage Site since 1985", "One of the earliest painted skies on a dome"],
      openingHours: desertCastleHours,
      pricing: 1,
      accessibility: false,
      createdAt: Date(),
      updatedAt: Date()
    ),
    Place(
      id: "qasr-kharana",
      name: "Qasr Kharana",
      subtitle: "The Desert Fortress",
      description: "A square two-storey Umayyad castle with round corner towers, standing alone in the desert east of Amman. Its exact purpose is still debated: fort, caravan stop or meeting place for Bedouin leaders.",
      location: GeoLocation(latitude: 31.7290, longitude: 36.4630, address: "Highway 40, Eastern Desert", city: "Al-Kharanah"),
      category: .historical,
      images: [],
      rating: 0,
      reviewCount: 0,
      keyFacts: ["Dated to before 710 CE by an inscription", "About 60 rooms over two floors", "35 m square with round corner towers"],
      openingHours: desertCastleHours,
      pricing: 1,
      accessibility: false,
      createdAt: Date(),
      updatedAt: Date()
    )
  ]

  // MARK: - AR Experiences
  static let arExperiences: [ARExperience] = [
    ARExperience(
      id: "petra-treasury",
      placeId: "petra",
      title: "Al-Khazneh",
      subtitle: "The Treasury of Petra",
      modelSource: .placeholder,
      initialSize: 0.35
    ),
    ARExperience(
      id: "qusayr-amra",
      placeId: "qusayr-amra",
      title: "Qusayr Amra",
      subtitle: "The Painted Desert Castle",
      modelSource: .remote(url: URL(string: "https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/qusayr-amra.usdz")!),
      initialSize: 0.4
    ),
    ARExperience(
      id: "qasr-kharana",
      placeId: "qasr-kharana",
      title: "Qasr Kharana",
      subtitle: "The Desert Fortress",
      modelSource: .remote(url: URL(string: "https://dmsfpwiwevgnjmhgmbxr.supabase.co/storage/v1/object/public/ar-models/qasr-kharana.usdz")!),
      initialSize: 0.4
    )
  ]

  // MARK: - Achievements
  static let achievements: [Achievement] = [
    Achievement(id: "first-steps", title: "First Steps", description: "Visit your first place", imageURL: "", rarity: .common, xpReward: 50),
    Achievement(id: "rose-city", title: "Rose City", description: "Explore Petra", imageURL: "", rarity: .rare, xpReward: 150),
    Achievement(id: "lowest-point", title: "Lowest Point", description: "Float in the Dead Sea", imageURL: "", rarity: .epic, xpReward: 300)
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
      id: "post-dead-sea",
      author: traveler.summary,
      title: nil,
      text: "You really do float. Bring water shoes!",
      hashtags: ["deadsea"],
      category: .adventure,
      placeId: "dead-sea",
      placeName: "Dead Sea",
      location: "Sweimeh",
      imageURLs: [],
      likesCount: 0,
      likedByMe: false,
      createdAt: Date(timeIntervalSinceNow: -86_400),
      updatedAt: Date(timeIntervalSinceNow: -86_400)
    )
  ]

  // MARK: - Store

  /// A store seeded with places, AR experiences, achievements and posts.
  /// - Parameter signedIn: also inserts `traveler` and signs them in (previews of profile screens).
  @MainActor
  static func makeStore(signedIn: Bool) -> InMemoryStore {
    let store = InMemoryStore(places: places, arExperiences: arExperiences, achievements: achievements)
    store.users[traveler.id] = traveler
    store.posts = posts
    store.earnedAchievementIds[traveler.id] = ["first-steps", "rose-city"]
    store.likes["post-treasury"] = [traveler.id]
    if signedIn {
      store.currentUserId = traveler.id
    }
    return store
  }

  // MARK: - Helpers
  private static let openDay = DaySchedule(isOpen: true, openTime: "06:00", closeTime: "18:00")
  private static let openDaily = OpeningHours(
    monday: openDay, tuesday: openDay, wednesday: openDay, thursday: openDay,
    friday: openDay, saturday: openDay, sunday: openDay
  )
  private static let castleDay = DaySchedule(isOpen: true, openTime: "08:00", closeTime: "17:00")
  private static let desertCastleHours = OpeningHours(
    monday: castleDay, tuesday: castleDay, wednesday: castleDay, thursday: castleDay,
    friday: castleDay, saturday: castleDay, sunday: castleDay
  )
}
