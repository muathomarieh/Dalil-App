//
//  MapperTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Testing
@testable import Dalil

struct MapperTests {

  private let decoder = JSONCoding.makeDecoder()

  @Test func mapsUser() throws {
    let user = try decoder.decode(UserDTO.self, from: Data(Fixtures.user().utf8)).toDomain()

    #expect(user.userType == .Business)
    #expect(user.stats.level == 4)
    #expect(user.settings.language == "ar")
    #expect(user.settings.emailNotifications == false)
    #expect(user.summary == UserSummary(id: user.id, displayName: "Sara", avatarURL: nil, level: 4))
  }

  @Test func mapsPostWithAuthorSummary() throws {
    let post = try decoder.decode(PostDTO.self, from: Data(Fixtures.post().utf8)).toDomain()

    #expect(post.author.displayName == "Sara")
    #expect(post.author.level == 4)
    #expect(post.title == nil)
    #expect(post.text == "Best mansaf in Amman")
    #expect(post.hashtags == ["food", "amman"])
    #expect(post.category == .food)
    #expect(post.imageURLs.count == 1)
    #expect(post.likesCount == 7)
    #expect(post.likedByMe)
  }

  @Test func unknownEnumValuesFallBack() throws {
    let post = try decoder.decode(PostDTO.self, from: Data(Fixtures.post(category: "nightlife").utf8)).toDomain()
    let place = try decoder.decode(PlaceDTO.self, from: Data(Fixtures.place(category: "space", createdAt: "2026-11-03T10:15:00Z").utf8)).toDomain()

    #expect(post.category == .personal)
    #expect(place.category == .cultural)
  }

  @Test func mapsPlaceOpeningHours() throws {
    let place = try decoder.decode(PlaceDTO.self, from: Data(Fixtures.place(createdAt: "2026-11-03T10:15:00Z").utf8)).toDomain()

    #expect(place.openingHours.monday == DaySchedule(isOpen: true, openTime: "09:00", closeTime: "17:00"))
    #expect(place.openingHours.friday.isOpen == false)
    #expect(place.location.city == "Petra")
  }

  @Test(arguments: [
    (#"{ "type": "remote", "url": "https://cdn.dalil.app/k.usdz" }"#, ARModelSource.remote(url: URL(string: "https://cdn.dalil.app/k.usdz")!)),
    (#"{ "remote": { "url": "https://cdn.dalil.app/k.usdz" } }"#, ARModelSource.remote(url: URL(string: "https://cdn.dalil.app/k.usdz")!)),
    (#"{ "type": "bundled", "fileName": "Treasury" }"#, ARModelSource.bundled(fileName: "Treasury")),
    (#"{ "bundled": { "fileName": "Treasury" } }"#, ARModelSource.bundled(fileName: "Treasury")),
    (#"{ "placeholder": {} }"#, ARModelSource.placeholder),
    (#"{ "type": "hologram" }"#, ARModelSource.placeholder)
  ])
  func mapsARModelSource(json: String, expected: ARModelSource) throws {
    let source = try decoder.decode(ARModelSourceDTO.self, from: Data(json.utf8)).toDomain()
    #expect(source == expected)
  }

  @Test func profileUpdateOmitsNilFields() throws {
    var settings = UserSettings.defaults
    settings.isDarkTheme = false
    let dto = UpdateMeRequestDTO(UserProfileUpdate(settings: settings))

    let json = try #require(try JSONSerialization.jsonObject(with: JSONCoding.makeEncoder().encode(dto)) as? [String: Any])

    #expect(Set(json.keys) == ["settings"])
    #expect((json["settings"] as? [String: Any])?["isDarkTheme"] as? Bool == false)
  }

  @Test func createPostRequestUsesRawCategory() throws {
    let draft = PostDraft(title: nil, text: "Hi", hashtags: ["a"], category: .adventure, placeId: "p1", location: nil, imageURLs: ["u"])
    let dto = CreatePostRequestDTO(draft)

    #expect(dto.category == "adventure")
    #expect(dto.imageURLs == ["u"])
    #expect(dto.placeId == "p1")
  }

  @Test func authResponseComputesExpiry() throws {
    let dto = try decoder.decode(AuthResponseDTO.self, from: Data(Fixtures.authResponse(access: "a", refresh: "r").utf8))
    let now = Date(timeIntervalSince1970: 1_000)

    #expect(dto.tokens(receivedAt: now) == AuthTokens(accessToken: "a", refreshToken: "r", expiresAt: Date(timeIntervalSince1970: 1_900)))
  }
}
