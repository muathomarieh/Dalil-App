//
//  Fixtures.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
@testable import Dalil

/// JSON exactly as docs/API.md describes it.
enum Fixtures {

  static func user(id: String = "8b1e6a52-0d0c-4a43-9a3f-1f6f0d6f2a10", createdAt: String = "2026-11-03T10:15:00Z") -> String {
    """
    {
      "id": "\(id)", "email": "sara@dalil.app", "userType": "Business", "displayName": "Sara", "bio": "Hi",
      "avatarURL": null,
      "stats": { "level": 4, "currentXP": 320, "nextLevelXP": 500, "currentTitle": "Curious Traveler", "stampsCollected": 2, "placesVisited": 5 },
      "settings": { "notificationsEnabled": true, "emailNotifications": false, "pushNotifications": true,
                    "locationSharing": false, "language": "ar", "isDarkTheme": true },
      "createdAt": "\(createdAt)", "updatedAt": "2026-11-03T10:15:00.123Z"
    }
    """
  }

  static func authResponse(access: String, refresh: String) -> String {
    """
    { "accessToken": "\(access)", "refreshToken": "\(refresh)", "expiresIn": 900, "user": \(user()) }
    """
  }

  static let daySchedule = #"{ "isOpen": true, "openTime": "09:00", "closeTime": "17:00" }"#

  static func place(id: String = "0f0e2c4e-6a71-4a55-8f0e-4d1a3e9b6c21", category: String = "historical", createdAt: String) -> String {
    """
    {
      "id": "\(id)", "name": "Petra", "subtitle": "The Rose City", "description": "Carved city",
      "location": { "latitude": 30.3285, "longitude": 35.4444, "address": "Wadi Musa", "city": "Petra" },
      "category": "\(category)", "images": ["https://cdn.dalil.app/petra.jpg"], "rating": 4.8, "reviewCount": 12000,
      "keyFacts": ["UNESCO"],
      "openingHours": { "monday": \(daySchedule), "tuesday": \(daySchedule), "wednesday": \(daySchedule),
                        "thursday": \(daySchedule), "friday": { "isOpen": false, "openTime": null, "closeTime": null },
                        "saturday": \(daySchedule), "sunday": \(daySchedule) },
      "pricing": 50, "accessibility": false, "createdAt": "\(createdAt)", "updatedAt": "\(createdAt)"
    }
    """
  }

  static func post(category: String = "food", likedByMe: Bool = true) -> String {
    """
    {
      "id": "c5a0f6c2-8a3e-4c43-9d55-5a8e8f0e3b11",
      "author": { "id": "8b1e6a52-0d0c-4a43-9a3f-1f6f0d6f2a10", "displayName": "Sara", "avatarURL": "https://cdn.dalil.app/a.jpg", "level": 4 },
      "title": null, "text": "Best mansaf in Amman", "hashtags": ["food", "amman"], "category": "\(category)",
      "placeId": null, "placeName": null, "location": "Amman", "imageURLs": ["https://cdn.dalil.app/m.jpg"],
      "likesCount": 7, "likedByMe": \(likedByMe), "createdAt": "2026-11-01T08:00:00.5Z", "updatedAt": "2026-11-01T08:00:00Z"
    }
    """
  }

  static func tokens(access: String = "access-1", refresh: String = "refresh-1") -> AuthTokens {
    AuthTokens(accessToken: access, refreshToken: refresh, expiresAt: Date().addingTimeInterval(900))
  }
}
