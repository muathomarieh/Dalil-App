//
//  UserDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

nonisolated struct UserDTO: Codable, Sendable {
  let id: String
  let email: String
  let userType: String
  let displayName: String
  let bio: String
  let avatarURL: String?
  let stats: UserStatsDTO
  let settings: UserSettingsDTO
  let createdAt: Date
  let updatedAt: Date
}

nonisolated struct UserStatsDTO: Codable, Sendable {
  let level: Int
  let currentXP: Int
  let nextLevelXP: Int
  let currentTitle: String
  let stampsCollected: Int
  let placesVisited: Int
}

nonisolated struct UserSettingsDTO: Codable, Sendable {
  let notificationsEnabled: Bool
  let emailNotifications: Bool
  let pushNotifications: Bool
  let locationSharing: Bool
  let language: String
  let isDarkTheme: Bool
}

nonisolated struct UserSummaryDTO: Codable, Sendable {
  let id: String
  let displayName: String
  let avatarURL: String?
  let level: Int
}

/// Body of `PATCH /me`; `nil` fields are omitted (left unchanged).
nonisolated struct UpdateMeRequestDTO: Encodable, Sendable {
  let displayName: String?
  let bio: String?
  let avatarURL: String?
  let settings: UserSettingsDTO?
}
