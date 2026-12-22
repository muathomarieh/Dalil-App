//
//  UserModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation

/// The signed-in user's full profile (`User` in docs/API.md §2).
nonisolated struct UserModel: Identifiable, Hashable, Codable, Sendable {
  let id: String
  let email: String
  let userType: UserType
  var displayName: String
  var bio: String
  var avatarURL: String?
  var stats: UserStats
  var settings: UserSettings
  let createdAt: Date
  var updatedAt: Date

  /// The public projection of this user, as embedded in posts.
  var summary: UserSummary {
    UserSummary(id: id, displayName: displayName, avatarURL: avatarURL, level: stats.level)
  }
}

/// Public projection of any user (`UserSummary` in docs/API.md §2).
/// Another traveler's profile as everyone signed in may see it: no email, settings or role.
nonisolated struct PublicProfile: Identifiable, Hashable, Sendable {
  let id: String
  let displayName: String
  let bio: String
  let avatarURL: String?
  let stats: UserStats
  let createdAt: Date

  var summary: UserSummary {
    UserSummary(id: id, displayName: displayName, avatarURL: avatarURL, level: stats.level)
  }
}

nonisolated struct UserSummary: Identifiable, Hashable, Sendable {
  let id: String
  let displayName: String
  let avatarURL: String?
  let level: Int
}

nonisolated struct UserStats: Hashable, Codable, Sendable {
  var level: Int
  var currentXP: Int
  /// XP needed to reach `level + 1`, decided by the server (docs/API.md §2) — never computed in the app.
  var nextLevelXP: Int
  var currentTitle: String
  var stampsCollected: Int
  var placesVisited: Int

  /// 0...1 progress from `currentXP` towards `nextLevelXP`.
  var levelProgress: Double {
    guard nextLevelXP > 0 else { return 0 }
    return min(max(Double(currentXP) / Double(nextLevelXP), 0), 1)
  }

  static let newUser = UserStats(level: 1, currentXP: 0, nextLevelXP: 200, currentTitle: "Beginner Explorer", stampsCollected: 0, placesVisited: 0)
}

nonisolated struct UserSettings: Hashable, Codable, Sendable {
  var notificationsEnabled: Bool
  var emailNotifications: Bool
  var pushNotifications: Bool
  var locationSharing: Bool
  var language: String
  var isDarkTheme: Bool

  static let defaults = UserSettings(
    notificationsEnabled: true,
    emailNotifications: true,
    pushNotifications: true,
    locationSharing: true,
    language: "en",
    isDarkTheme: true
  )
}

/// Fields the user may change on their own profile (`PATCH /me`). `nil` leaves a field unchanged.
nonisolated struct UserProfileUpdate: Hashable, Sendable {
  var displayName: String?
  var bio: String?
  var avatarURL: String?
  var settings: UserSettings?
}

enum AuthTab: String, CaseIterable, Identifiable {
  case login = "Login"
  case register = "Register"
  var id: String { rawValue }

  var title: String {
    switch self {
    case .login: String(localized: "Login")
    case .register: String(localized: "Register")
    }
  }
}

nonisolated enum UserType: String, CaseIterable, Identifiable, Hashable, Codable, Sendable {
  case Traveler
  case Business
  var id: String { rawValue }
}
