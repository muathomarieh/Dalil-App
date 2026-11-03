//
//  UserMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// MARK: - DTO → Domain

nonisolated extension UserDTO {
  func toDomain() -> UserModel {
    UserModel(
      id: id,
      email: email,
      userType: UserType(rawValue: userType) ?? .Traveler,
      displayName: displayName,
      bio: bio,
      avatarURL: avatarURL,
      stats: stats.toDomain(),
      settings: settings.toDomain(),
      createdAt: createdAt,
      updatedAt: updatedAt
    )
  }
}

nonisolated extension UserStatsDTO {
  func toDomain() -> UserStats {
    UserStats(level: level, currentXP: currentXP, nextLevelXP: nextLevelXP, currentTitle: currentTitle, stampsCollected: stampsCollected, placesVisited: placesVisited)
  }
}

nonisolated extension UserSettingsDTO {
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
}

nonisolated extension UserSummaryDTO {
  func toDomain() -> UserSummary {
    UserSummary(id: id, displayName: displayName, avatarURL: avatarURL, level: level)
  }
}

// MARK: - Domain → DTO

nonisolated extension UserSettingsDTO {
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

nonisolated extension UpdateMeRequestDTO {
  init(_ update: UserProfileUpdate) {
    self.init(
      displayName: update.displayName,
      bio: update.bio,
      avatarURL: update.avatarURL,
      settings: update.settings.map(UserSettingsDTO.init)
    )
  }
}

// MARK: - Auth

nonisolated extension AuthResponseDTO {
  /// Converts `expiresIn` (seconds) into an absolute expiry.
  func tokens(receivedAt date: Date) -> AuthTokens {
    AuthTokens(accessToken: accessToken, refreshToken: refreshToken, expiresAt: date.addingTimeInterval(TimeInterval(expiresIn)))
  }
}
