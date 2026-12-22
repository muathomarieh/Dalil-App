//
//  Fixtures.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
@testable import Dalil

/// Rows exactly as PostgREST returns them for the migrations in `supabase/migrations`
/// (snake_case, timestamps with microseconds and `+00:00`).
enum Fixtures {

  static let userId = "8b1e6a52-0d0c-4a43-9a3f-1f6f0d6f2a10"
  static let projectURL = URL(string: "https://proj.supabase.co")!
  static var media: StorageMedia { StorageMedia(projectURL: projectURL) }

  static func profile(avatarPath: String? = "8b1e6a52-0d0c-4a43-9a3f-1f6f0d6f2a10/me.jpg") -> String {
    let avatar = avatarPath.map { "\"\($0)\"" } ?? "null"
    return """
    {
      "id": "\(userId)", "user_type": "Business", "display_name": "Sara", "bio": "Hi", "avatar_path": \(avatar),
      "current_xp": 420, "level": 4, "next_level_xp": 500, "current_title": "Curious Traveler",
      "stamps_collected": 2, "places_visited": 5,
      "created_at": "2026-11-03T10:15:00.123456+00:00", "updated_at": "2026-11-03T10:15:00+00:00"
    }
    """
  }

  static let settings = """
  { "notifications_enabled": true, "email_notifications": false, "push_notifications": true,
    "location_sharing": false, "language": "ar", "is_dark_theme": true }
  """

  static let daySchedule = #"{ "isOpen": true, "openTime": "09:00", "closeTime": "17:00" }"#

  static func place(id: String = "0f0e2c4e-6a71-4a55-8f0e-4d1a3e9b6c21", category: String = "historical",
                    createdAt: String = "2026-11-03T10:15:00.654321+00:00", images: [String] = ["petra-monastery-above", "petra-monastery.jpg"]) -> String {
    let imageList = images.map { "\"\($0)\"" }.joined(separator: ", ")
    return """
    {
      "id": "\(id)", "name": "Petra", "subtitle": "The Rose City", "description": "Carved city",
      "latitude": 30.3285, "longitude": 35.4444, "address": "Wadi Musa", "city": "Petra",
      "category": "\(category)", "images": [\(imageList)], "rating": 4.8, "review_count": 12000,
      "key_facts": ["UNESCO"],
      "opening_hours": { "monday": \(daySchedule), "tuesday": \(daySchedule), "wednesday": \(daySchedule),
                         "thursday": \(daySchedule), "friday": { "isOpen": false },
                         "saturday": \(daySchedule), "sunday": \(daySchedule) },
      "pricing": 50, "accessibility": false, "created_at": "\(createdAt)", "updated_at": "\(createdAt)"
    }
    """
  }

  /// `commentsCount`: `nil` leaves `comments_count` out, as a backend before 20261221000100 sends it.
  static func post(category: String = "food", trendingScore: Int? = nil, windowEnd: String? = nil,
                   commentsCount: Int? = nil) -> String {
    let score = trendingScore.map(String.init) ?? "null"
    let window = windowEnd.map { "\"\($0)\"" } ?? "null"
    let comments = commentsCount.map { "\"comments_count\": \($0)," } ?? ""
    return """
    {
      "id": "c5a0f6c2-8a3e-4c43-9a55-5a8e8f0e3b11", "author_id": "\(userId)", "author_display_name": "Sara",
      "author_avatar_path": null, "author_level": 4,
      "title": null, "text": "Best mansaf in Amman", "hashtags": ["food", "amman"], "category": "\(category)",
      "place_id": null, "place_name": null, "location": "Amman", "image_paths": ["\(userId)/m.jpg"],
      "likes_count": 7, "liked_by_me": true, \(comments)
      "created_at": "2026-11-01T08:00:00.5+00:00", "updated_at": "2026-11-01T08:00:00+00:00",
      "trending_score": \(score), "window_end": \(window)
    }
    """
  }

  static func product(id: String = "6f1c2b7e-0a8d-4e55-9a51-6f2d1c3b9a01", kind: String = "physical", category: String = "crafts",
                      appStoreProductId: String? = nil, createdAt: String = "2026-11-01T08:00:00.000001+00:00") -> String {
    let appStore = appStoreProductId.map { "\"\($0)\"" } ?? "null"
    return """
    {
      "id": "\(id)", "kind": "\(kind)", "category": "\(category)", "title": "Nabataean Sun Pendant",
      "description": "Sterling silver", "price_minor": 38500, "currency": "JOD",
      "image_urls": ["\(userId)/pendant.jpg", "StorePendant"], "stock": 7, "app_store_product_id": \(appStore),
      "place_id": null, "city": "Petra", "rating": 4.9, "review_count": 86, "is_active": true, "popularity": 421.40,
      "created_at": "\(createdAt)", "updated_at": "2026-11-01T08:00:00+00:00", "is_owned": false,
      "seller": { "id": "a1b2c3d4-0000-4000-8000-000000000001", "store_name": "Nabataean Silver House", "logo_url": null, "is_verified": true }
    }
    """
  }
}
