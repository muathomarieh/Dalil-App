//
//  UserService.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation

/// Profile reads and edits for the signed-in user. XP, levels and titles are computed by the server.
final class UserService: UserServiceProtocol {

  // MARK: - Dependencies
  private let repository: UserRepositoryProtocol
  private let uploads: UploadRepositoryProtocol

  // MARK: - Init
  init(repository: UserRepositoryProtocol, uploads: UploadRepositoryProtocol) {
    self.repository = repository
    self.uploads = uploads
  }

  // MARK: - Read
  func getCurrentUser() async throws -> UserModel {
    try await repository.me()
  }

  func getUserSummary(id: String) async throws -> UserSummary {
    try await repository.summary(id: id)
  }

  func getProfile(id: String) async throws -> PublicProfile {
    try await repository.profile(id: id)
  }

  // MARK: - Update
  func updateProfile(displayName: String?, bio: String?) async throws -> UserModel {
    let displayName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
    if displayName?.isEmpty == true {
      throw DataError.validation(reason: String(localized: "Display name can't be empty."))
    }
    return try await repository.updateMe(UserProfileUpdate(displayName: displayName, bio: bio))
  }

  func updateSettings(_ settings: UserSettings) async throws -> UserModel {
    try await repository.updateMe(UserProfileUpdate(settings: settings))
  }

  func updateAvatar(_ image: ImageUpload) async throws -> UserModel {
    let url = try await uploads.upload(image, kind: .avatar)
    return try await repository.updateMe(UserProfileUpdate(avatarURL: url))
  }
}
