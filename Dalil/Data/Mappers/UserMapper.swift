//
//  UserMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// MARK: - Row → Domain

nonisolated extension ProfileRowDTO {
  /// The email lives in the auth session, not in `profiles`.
  func toDomain(email: String, settings: UserSettings, media: StorageMedia) throws -> UserModel {
    UserModel(
      id: id,
      email: email,
      userType: UserType(rawValue: userType) ?? .Traveler,
      displayName: displayName,
      bio: bio,
      avatarURL: media.displayURL(for: avatarPath, in: .avatars),
      stats: UserStats(
        level: level,
        currentXP: currentXp,
        nextLevelXP: nextLevelXp,
        currentTitle: currentTitle,
        stampsCollected: stampsCollected,
        placesVisited: placesVisited
      ),
      settings: settings,
      createdAt: try PostgresTimestamp.require(createdAt),
      updatedAt: try PostgresTimestamp.require(updatedAt)
    )
  }
}

nonisolated extension ProfileRowDTO {
  func toPublicProfile(media: StorageMedia) throws -> PublicProfile {
    PublicProfile(
      id: id,
      displayName: displayName,
      bio: bio,
      avatarURL: media.displayURL(for: avatarPath, in: .avatars),
      stats: UserStats(level: level, currentXP: currentXp, nextLevelXP: nextLevelXp, currentTitle: currentTitle,
                       stampsCollected: stampsCollected, placesVisited: placesVisited),
      createdAt: try PostgresTimestamp.require(createdAt)
    )
  }
}

nonisolated extension UserSettingsRowDTO {
  func toDomain() -> UserSettings {
    UserSettings(
      notificationsEnabled: notificationsEnabled,
      emailNotifications: emailNotifications,
      pushNotifications: pushNotifications,
      locationSharing: locationSharing,
      language: language,
      isDarkTheme: isDarkTheme
    )
  }

  /// `PATCH user_settings` sends every setting (the settings screen edits them as one value).
  init(_ settings: UserSettings) {
    self.init(
      notificationsEnabled: settings.notificationsEnabled,
      emailNotifications: settings.emailNotifications,
      pushNotifications: settings.pushNotifications,
      locationSharing: settings.locationSharing,
      language: settings.language,
      isDarkTheme: settings.isDarkTheme
    )
  }
}

nonisolated extension UserSummaryRowDTO {
  func toDomain(media: StorageMedia) -> UserSummary {
    UserSummary(id: id, displayName: displayName, avatarURL: media.displayURL(for: avatarPath, in: .avatars), level: level)
  }
}

// MARK: - Domain → Row

nonisolated extension ProfileUpdateRowDTO {
  /// The avatar is stored as its `avatars` path; `settings` go to `user_settings` separately.
  init(_ update: UserProfileUpdate, media: StorageMedia) {
    self.init(
      displayName: update.displayName,
      bio: update.bio,
      avatarPath: update.avatarURL.map { media.storedValue(for: $0, in: .avatars) }
    )
  }
}
