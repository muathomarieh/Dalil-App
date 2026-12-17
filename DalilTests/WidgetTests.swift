//
//  WidgetTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 17/12/2026.
//

import Foundation
import Testing
@testable import Dalil

// The Home Screen widgets' shared pieces: the `dalil://` links they open and the snapshot the app
// saves for them. The widget extension compiles these same files.

struct DeepLinkTests {

  @Test func linksRoundTripThroughURLs() {
    let links: [DeepLink] = [.place(id: "7782cc42-6029-4891-99a4-ae9b14eebc34"), .place(id: "petra"), .emergency, .askGuide]
    for link in links {
      #expect(DeepLink(url: link.url) == link)
    }
    #expect(DeepLink.emergency.url.absoluteString == "dalil://emergency")
    #expect(DeepLink.place(id: "petra").url.absoluteString == "dalil://place/petra")
  }

  @Test func ignoresOtherSchemesAndUnknownLinks() {
    #expect(DeepLink(url: URL(string: "https://dalil.app/place/petra")!) == nil)
    #expect(DeepLink(url: URL(string: "com.googleusercontent.apps.123:/oauth")!) == nil)
    #expect(DeepLink(url: URL(string: "dalil://place")!) == nil)
    #expect(DeepLink(url: URL(string: "dalil://store")!) == nil)
    #expect(DeepLink(url: URL(string: "DALIL://Emergency")!) == .emergency)
  }
}

struct WidgetSnapshotTests {

  private let places = ["qusayr-amra", "petra", "qasr-kharana"].map {
    WidgetPlace(id: $0, name: $0, subtitle: "", city: "", imageFile: nil)
  }

  @Test func placeOfTheDayStaysAllDayAndChangesTheNext() throws {
    let snapshot = WidgetSnapshot(places: places, updatedAt: .now)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Asia/Amman"))
    let morning = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 0, minute: 5)))
    let evening = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 23, minute: 55)))
    let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: morning))

    let today = snapshot.placeOfTheDay(on: morning, calendar: calendar)
    #expect(today != nil)
    #expect(snapshot.placeOfTheDay(on: evening, calendar: calendar) == today)
    #expect(snapshot.placeOfTheDay(on: tomorrow, calendar: calendar) != today)
  }

  @Test func everyPlaceComesRoundAndOrderDoesNotMatter() throws {
    let calendar = Calendar(identifier: .gregorian)
    let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12)))
    let days = (0..<places.count).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    let shown = Set(days.compactMap { WidgetSnapshot(places: places, updatedAt: .now).placeOfTheDay(on: $0, calendar: calendar)?.id })
    #expect(shown == Set(places.map(\.id)))
    // The same place on the same day, however the app listed them.
    let reversed = WidgetSnapshot(places: places.reversed(), updatedAt: .now)
    #expect(reversed.placeOfTheDay(on: start, calendar: calendar) == WidgetSnapshot(places: places, updatedAt: .now).placeOfTheDay(on: start, calendar: calendar))
  }

  @Test func noPlacesNoPlaceOfTheDay() {
    #expect(WidgetSnapshot(places: [], updatedAt: .now).placeOfTheDay(on: .now) == nil)
  }

  @Test func snapshotSurvivesJSON() throws {
    let snapshot = WidgetSnapshot(places: places, updatedAt: Date(timeIntervalSince1970: 1_800_000_000))
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    #expect(try decoder.decode(WidgetSnapshot.self, from: encoder.encode(snapshot)) == snapshot)
  }
}
