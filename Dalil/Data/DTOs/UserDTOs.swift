//
//  UserDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// Rows of `public.profiles` / `public.user_settings` (snake_case, `supabase/migrations/*profiles*`).
// `profiles.role` is not granted to clients: always select explicit columns, never `*`.

nonisolated struct ProfileRowDTO: Codable, Sendable {
  static let columns = "id,user_type,display_name,bio,avatar_path,current_xp,level,next_level_xp,current_title,stamps_collected,places_visited,created_at,updated_at"

  let id: String
  let userType: String
  let displayName: String
  let bio: String
  /// Path in bucket `avatars` (`<uid>/<file>`), never a URL.
  let avatarPath: String?
  let currentXp: Int
  let level: Int
  let nextLevelXp: Int
  let currentTitle: String
  let stampsCollected: Int
  let placesVisited: Int
  let createdAt: String
  let updatedAt: String

  enum CodingKeys: String, CodingKey {
    case id, bio, level
    case userType = "user_type"
    case displayName = "display_name"
    case avatarPath = "avatar_path"
    case currentXp = "current_xp"
    case nextLevelXp = "next_level_xp"
    case currentTitle = "current_title"
    case stampsCollected = "stamps_collected"
    case placesVisited = "places_visited"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
  }
}

nonisolated struct UserSettingsRowDTO: Codable, Sendable {
  static let columns = "notifications_enabled,email_notifications,push_notifications,location_sharing,language,is_dark_theme"

  let notificationsEnabled: Bool
  let emailNotifications: Bool
  let pushNotifications: Bool
  let locationSharing: Bool
  let language: String
  let isDarkTheme: Bool

  enum CodingKeys: String, CodingKey {
    case language
    case notificationsEnabled = "notifications_enabled"
    case emailNotifications = "email_notifications"
    case pushNotifications = "push_notifications"
    case locationSharing = "location_sharing"
    case isDarkTheme = "is_dark_theme"
  }
}

/// `UserSummary` columns — the only ones `anon` may read.
nonisolated struct UserSummaryRowDTO: Codable, Sendable {
  static let columns = "id,display_name,avatar_path,level"

  let id: String
  let displayName: String
  let avatarPath: String?
  let level: Int

  enum CodingKeys: String, CodingKey {
    case id, level
    case displayName = "display_name"
    case avatarPath = "avatar_path"
  }
}

/// `PATCH profiles`: the only user-writable columns. `nil` fields are omitted (unchanged).
nonisolated struct ProfileUpdateRowDTO: Encodable, Sendable {
  let displayName: String?
  let bio: String?
  let avatarPath: String?

  var isEmpty: Bool { displayName == nil && bio == nil && avatarPath == nil }

  enum CodingKeys: String, CodingKey {
    case bio
    case displayName = "display_name"
    case avatarPath = "avatar_path"
  }
}

/// Body of `rpc/set_user_type` (Apple / Google first sign-in).
nonisolated struct SetUserTypeParamsDTO: Encodable, Sendable {
  let pUserType: String

  enum CodingKeys: String, CodingKey {
    case pUserType = "p_user_type"
  }
}
