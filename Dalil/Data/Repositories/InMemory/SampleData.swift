//
//  SampleData.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation

// TEMPORARY: seed content for the in-memory repositories, removed when Supabase is wired in.
enum SampleData {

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
      updatedAt: Date(),
      relatedAchievements: ""
    ),
    Place(
      id: "siq",
      name: "The Siq",
      subtitle: "Gateway to Petra",
      description: "A narrow 1.2 km gorge that leads to Al-Khazneh, the Treasury.",
      location: GeoLocation(latitude: 30.3222, longitude: 35.4519, address: "Wadi Musa", city: "Petra"),
      category: .historical,
      images: ["Siq"],
      rating: 4.7,
      reviewCount: 8_400,
      keyFacts: ["1.2 km long", "Walls up to 80 m high"],
      openingHours: openDaily,
      pricing: 0,
      accessibility: false,
      createdAt: Date(),
      updatedAt: Date(),
      relatedAchievements: ""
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
      updatedAt: Date(),
      relatedAchievements: ""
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
    )
  ]

  // MARK: - Helpers
  private static let openDay = DaySchedule(isOpen: true, openTime: "06:00", closeTime: "18:00")
  private static let openDaily = OpeningHours(
    monday: openDay, tuesday: openDay, wednesday: openDay, thursday: openDay,
    friday: openDay, saturday: openDay, sunday: openDay
  )
}
