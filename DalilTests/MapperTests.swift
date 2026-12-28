//
//  MapperTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Testing
import UIKit
@testable import Dalil

/// Supabase rows → domain models, storage paths ⇄ URLs, and the opaque keyset cursors.
struct MapperTests {

  private let decoder = JSONCoding.makeDecoder()
  private let media = Fixtures.media

  private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try decoder.decode(T.self, from: Data(json.utf8))
  }

  // MARK: - Rows

  @Test func mapsProfileWithSettingsAndAvatarURL() throws {
    let settings = try decode(UserSettingsRowDTO.self, Fixtures.settings).toDomain()
    let user = try decode(ProfileRowDTO.self, Fixtures.profile()).toDomain(email: "sara@dalil.app", settings: settings, media: media)

    #expect(user.email == "sara@dalil.app")
    #expect(user.userType == .Business)
    #expect(user.stats == UserStats(level: 4, currentXP: 420, nextLevelXP: 500, currentTitle: "Curious Traveler", stampsCollected: 2, placesVisited: 5))
    #expect(user.settings.language == "ar")
    #expect(user.settings.emailNotifications == false)
    #expect(user.avatarURL == "https://proj.supabase.co/storage/v1/object/public/avatars/\(Fixtures.userId)/me.jpg")
    #expect(abs(user.createdAt.timeIntervalSince1970 - 1_793_700_900.123) < 0.001)
  }

  @Test func mapsPostWithAuthorSummaryAndImageURLs() throws {
    let post = try decode(PostRowDTO.self, Fixtures.post()).toDomain(media: media)

    #expect(post.author == UserSummary(id: Fixtures.userId, displayName: "Sara", avatarURL: nil, level: 4))
    #expect(post.title == nil)
    #expect(post.hashtags == ["food", "amman"])
    #expect(post.category == .food)
    #expect(post.imageURLs == ["https://proj.supabase.co/storage/v1/object/public/post-images/\(Fixtures.userId)/m.jpg"])
    #expect(post.likesCount == 7)
    #expect(post.likedByMe)
  }

  @Test func unknownEnumValuesFallBack() throws {
    let post = try decode(PostRowDTO.self, Fixtures.post(category: "nightlife")).toDomain(media: media)
    let place = try decode(PlaceRowDTO.self, Fixtures.place(category: "space")).toDomain(media: media)
    let product = try decode(ProductRowDTO.self, Fixtures.product(kind: "nft", category: "arTours", appStoreProductId: "com.dalil.x"))
      .toDomain(media: media)

    #expect(post.category == .personal)
    #expect(place.category == .cultural)
    #expect(product.kind == .digital, "an unknown kind with an App Store id never becomes cart-eligible")
  }

  @Test func mapsPlaceOpeningHoursAndImages() throws {
    let place = try decode(PlaceRowDTO.self, Fixtures.place()).toDomain(media: media)

    #expect(place.openingHours.monday == DaySchedule(isOpen: true, openTime: "09:00", closeTime: "17:00"))
    #expect(place.openingHours.friday == DaySchedule(isOpen: false, openTime: nil, closeTime: nil))
    #expect(place.location == GeoLocation(latitude: 30.3285, longitude: 35.4444, address: "Wadi Musa", city: "Petra"))
    #expect(place.images == ["petra-monastery-above", "https://proj.supabase.co/storage/v1/object/public/place-images/petra-monastery.jpg"])
  }

  @Test func mapsTheSeasonOfAPlace() throws {
    let json = Fixtures.place().replacingOccurrences(of: "\"opening_hours\": {", with: #""opening_hours": { "season": { "from": "05-15", "to": "09-15" },"#)
    let seasonal = try decode(PlaceRowDTO.self, json).toDomain(media: media)
    let allYear = try decode(PlaceRowDTO.self, Fixtures.place()).toDomain(media: media)

    #expect(seasonal.openingHours.season == OpeningSeason(from: "05-15", to: "09-15"))
    #expect(allYear.openingHours.season == nil)
  }

  @Test(arguments: [
    ("remote", "https://cdn.dalil.app/k.usdz", ARModelSource.remote(url: URL(string: "https://cdn.dalil.app/k.usdz")!)),
    ("remote", "not a url", ARModelSource.placeholder),
    ("bundled", "Treasury", ARModelSource.bundled(fileName: "Treasury")),
    ("placeholder", nil, ARModelSource.placeholder),
    ("hologram", "x", ARModelSource.placeholder)
  ] as [(String, String?, ARModelSource)])
  func mapsARModelSource(kind: String, reference: String?, expected: ARModelSource) {
    let row = ARExperienceRowDTO(id: "a", placeId: "p", title: "T", subtitle: "", modelKind: kind, modelReference: reference, initialSize: 2)
    #expect(row.toDomain().modelSource == expected)
  }

  @Test func mapsProductWithSellerAndOwnership() throws {
    let product = try decode(ProductRowDTO.self, Fixtures.product()).toDomain(media: media)

    #expect(product.priceMinor == 38_500)
    #expect(product.seller?.storeName == "Nabataean Silver House")
    #expect(product.imageURLs == ["https://proj.supabase.co/storage/v1/object/public/product-images/\(Fixtures.userId)/pendant.jpg", "StorePendant"])
    #expect(product.isOwned == false)
  }

  // MARK: - Writes

  @Test func profileUpdateOmitsNilFieldsAndStoresTheAvatarPath() throws {
    let url = "https://proj.supabase.co/storage/v1/object/public/avatars/\(Fixtures.userId)/new.jpg"
    let row = ProfileUpdateRowDTO(UserProfileUpdate(avatarURL: url), media: media)
    let json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(row)) as? [String: Any])

    #expect(Set(json.keys) == ["avatar_path"])
    #expect(json["avatar_path"] as? String == "\(Fixtures.userId)/new.jpg")
  }

  @Test func postInsertStoresUploadPathsAndRawCategory() {
    let url = "https://proj.supabase.co/storage/v1/object/public/post-images/\(Fixtures.userId)/a%20b.jpg"
    let draft = PostDraft(title: nil, text: "Hi", hashtags: ["a"], category: .adventure, placeId: "p1", location: nil, imageURLs: [url])
    let row = PostInsertRowDTO(draft, media: media)

    #expect(row.category == "adventure")
    #expect(row.imagePaths == ["\(Fixtures.userId)/a b.jpg"])
    #expect(row.placeId == "p1")
  }

  @Test(arguments: ["petra-monastery-above", "dalil-compass-mark", "https://cdn.example.com/x.jpg", "file:///tmp/x.png"])
  func nonPathValuesPassThrough(value: String) {
    #expect(media.displayURL(for: value, in: .placeImages) == value)
    #expect(media.storedValue(for: value, in: .placeImages) == value)
  }

  @Test func placeImagePathsBecomeBucketURLs() {
    let path = "qasr-kharana-exterior.jpg"
    #expect(StorageMedia.isStoragePath(path))
    let url = media.displayURL(for: path, in: .placeImages)
    #expect(url == "https://proj.supabase.co/storage/v1/object/public/place-images/qasr-kharana-exterior.jpg")
    #expect(media.storedValue(for: url, in: .placeImages) == path)
  }

  @Test @MainActor func samplePlacesShowBundledPhotos() {
    for place in SampleData.places {
      #expect(!place.images.isEmpty, "\(place.id) has no images")
      for image in place.images {
        #expect(UIImage(named: image) != nil, "'\(image)' is not a bundled asset")
      }
    }
  }

  @Test func storageRoundTripsPaths() {
    let path = "\(Fixtures.userId)/photo one.png"
    let url = media.displayURL(for: path, in: .postImages)
    #expect(url == "https://proj.supabase.co/storage/v1/object/public/post-images/\(Fixtures.userId)/photo%20one.png")
    #expect(media.storedValue(for: url, in: .postImages) == path)
    #expect(media.storedValue(for: url, in: .avatars) == url, "another bucket's URL is not ours to strip")
  }

  // MARK: - Cursors & Timestamps

  @Test func cursorRoundTripsKeepingMicroseconds() throws {
    let row = try decode(PlaceRowDTO.self, Fixtures.place(createdAt: "2026-11-03T10:15:00.654321+00:00"))
    let encoded = KeysetCursor.encode(row.cursor)

    #expect(!encoded.contains("=") && !encoded.contains("+") && !encoded.contains("/"), "URL-safe and opaque")
    let decoded = try #require(try KeysetCursor.decode(CreatedAtCursor.self, from: encoded))
    #expect(decoded == CreatedAtCursor(createdAt: "2026-11-03T10:15:00.654321Z", id: row.id))
  }

  @Test func emptyCursorIsFirstPageAndGarbageIsAValidationError() throws {
    #expect(try KeysetCursor.decode(CreatedAtCursor.self, from: nil) == nil)
    #expect(try KeysetCursor.decode(CreatedAtCursor.self, from: "") == nil)
    #expect(throws: DataError.self) { try KeysetCursor.decode(CreatedAtCursor.self, from: "not-a-cursor!") }
  }

  @Test func trendingCursorCarriesScoreAndWindow() throws {
    let row = try decode(PostRowDTO.self, Fixtures.post(trendingScore: 12, windowEnd: "2026-11-08T08:00:00.000002+00:00"))

    let trending = row.cursor(sort: .trending)
    #expect(trending.score == 12)
    #expect(trending.windowEnd == "2026-11-08T08:00:00.000002Z")
    let newest = row.cursor(sort: .newest)
    #expect(newest.score == nil && newest.windowEnd == nil, "newest cursors must not carry trending keys (SQL rejects them)")
  }

  @Test func keysetPageAsksForOneMoreRowThanItShows() throws {
    #expect(KeysetPage.fetchLimit(20) == 21)
    #expect(KeysetPage.fetchLimit(500) == 50)
    let rows = Array(1...21)
    let page = try KeysetPage.make(rows: rows, limit: 20, cursor: { CreatedAtCursor(createdAt: "t\($0)", id: "\($0)") }) { $0 }
    #expect(page.items == Array(1...20))
    #expect(try KeysetCursor.decode(CreatedAtCursor.self, from: page.nextCursor)?.id == "20")
    let last = try KeysetPage.make(rows: Array(1...5), limit: 20, cursor: { CreatedAtCursor(createdAt: "t", id: "\($0)") }) { $0 }
    #expect(last.nextCursor == nil)
  }

  @Test(arguments: [
    ("2026-11-03T10:15:00+00:00", 1_793_700_900.0),
    ("2026-11-03T10:15:00Z", 1_793_700_900.0),
    ("2026-11-03T10:15:00.5+00:00", 1_793_700_900.5),
    ("2026-11-03T10:15:00.123456+00:00", 1_793_700_900.123),
    ("2026-11-03T13:15:00.123456+03:00", 1_793_700_900.123)
  ])
  func parsesPostgresTimestamps(raw: String, expected: Double) throws {
    let date = try PostgresTimestamp.require(raw)
    #expect(abs(date.timeIntervalSince1970 - expected) < 0.001)
  }

  @Test func productKeysetUsesTheSortColumnAndQuotesValues() throws {
    let row = try decode(ProductRowDTO.self, Fixtures.product())

    #expect(row.cursor(sort: .priceAsc).value == "38500")
    #expect(row.cursor(sort: .rating).value == "421.4")
    let newest = row.cursor(sort: .newest)
    #expect(ProductSearch.keysetFilter(sort: .newest, after: newest)
            == #"created_at.lt."2026-11-01T08:00:00.000001Z",and(created_at.eq."2026-11-01T08:00:00.000001Z",id.lt.\#(row.id))"#)
    #expect(ProductSearch.keysetFilter(sort: .priceAsc, after: row.cursor(sort: .priceAsc)).hasPrefix(#"price_minor.gt."38500""#))
  }

  @Test(arguments: [("silver", "silver:*"), ("#Pet ros!", "pet:* & ros:*"), ("  ", nil), ("بترا", "بترا:*")] as [(String, String?)])
  func buildsPrefixSearch(text: String, expected: String?) {
    #expect(ProductSearch.prefixQuery(text) == expected)
  }
}

// MARK: - Content language

struct ContentLanguageTests {

  private let decoder = JSONCoding.makeDecoder()

  private func place(_ extra: String) throws -> PlaceRowDTO {
    let base = Fixtures.place()
    let json = base.replacingOccurrences(of: #""pricing": 50,"#, with: #""pricing": 50, \#(extra)"#)
    return try decoder.decode(PlaceRowDTO.self, from: Data(json.utf8))
  }

  @Test(arguments: [("ar", ContentLanguage.arabic), ("ar-JO", .arabic), ("ar_SA", .arabic),
                    ("en-GB", .english), ("fr", .english), (nil, .english)] as [(String?, ContentLanguage)])
  func resolvesLanguageIdentifiers(identifier: String?, expected: ContentLanguage) {
    #expect(ContentLanguage(identifier: identifier) == expected)
  }

  @Test func arabicColumnsAreUsedForArabic() throws {
    let row = try place(#"""
      "name_ar": "البتراء", "subtitle_ar": "المدينة الوردية", "description_ar": "مدينة منحوتة",
      "address_ar": "وادي موسى", "city_ar": "البتراء", "key_facts_ar": ["اليونسكو"],
      "narration_url_en": "https://cdn.dalil.app/petra.en.mp3", "narration_url_ar": "https://cdn.dalil.app/petra.ar.mp3",
    """#)

    let arabic = try row.toDomain(media: Fixtures.media, language: .arabic)
    #expect(arabic.name == "البتراء")
    #expect(arabic.subtitle == "المدينة الوردية")
    #expect(arabic.description == "مدينة منحوتة")
    #expect(arabic.location.address == "وادي موسى")
    #expect(arabic.location.city == "البتراء")
    #expect(arabic.keyFacts == ["اليونسكو"])
    #expect(arabic.narrationURL == URL(string: "https://cdn.dalil.app/petra.ar.mp3"))

    let english = try row.toDomain(media: Fixtures.media, language: .english)
    #expect(english.name == "Petra")
    #expect(english.keyFacts == ["UNESCO"])
    #expect(english.narrationURL == URL(string: "https://cdn.dalil.app/petra.en.mp3"))
  }

  @Test func missingArabicFallsBackToEnglish() throws {
    let row = try place(#""name_ar": "  ", "key_facts_ar": [], "narration_url_en": "https://cdn.dalil.app/petra.en.mp3", "narration_url_ar": null,"#)
    let place = try row.toDomain(media: Fixtures.media, language: .arabic)
    #expect(place.name == "Petra", "blank Arabic counts as missing")
    #expect(place.subtitle == "The Rose City")
    #expect(place.keyFacts == ["UNESCO"])
    #expect(place.narrationURL == URL(string: "https://cdn.dalil.app/petra.en.mp3"), "English narration as fallback")

    let silent = try decoder.decode(PlaceRowDTO.self, from: Data(Fixtures.place().utf8)).toDomain(media: Fixtures.media, language: .arabic)
    #expect(silent.narrationURL == nil)
  }

  @Test func narrationMustBeAnAbsoluteURL() throws {
    let row = try place(#""narration_url_en": "petra/narration.en.mp3","#)
    #expect(try row.toDomain(media: Fixtures.media, language: .english).narrationURL == nil)
  }

  @Test func arExperienceTitlesAreLocalized() {
    let row = ARExperienceRowDTO(id: "a", placeId: "p", title: "Al-Khazneh", subtitle: "The Treasury", modelKind: "placeholder",
                                 modelReference: nil, initialSize: 1, titleAr: "الخزنة", subtitleAr: nil)
    #expect(row.toDomain(language: .arabic).title == "الخزنة")
    #expect(row.toDomain(language: .arabic).subtitle == "The Treasury")
    #expect(row.toDomain(language: .english).title == "Al-Khazneh")
  }

  @Test func sampleDataHasArabicForEveryPlace() {
    let english = SampleData.makePlaces(language: .english)
    let arabic = SampleData.makePlaces(language: .arabic)
    #expect(english.map(\.id) == [
      "petra", "qusayr-amra", "qasr-kharana", "jordan-museum", "wadi-rum", "king-abdullah-i-mosque",
      "royal-automobile-museum", "hashem-restaurant", "souk-jara"
    ])
    for (en, ar) in zip(english, arabic) {
      #expect(en.name != ar.name && en.description != ar.description && en.keyFacts.count == ar.keyFacts.count)
    }
  }
}
