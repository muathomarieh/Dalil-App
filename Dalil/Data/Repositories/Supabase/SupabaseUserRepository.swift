//
//  SupabaseUserRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase

/// API.md §2 over `profiles` + `user_settings` (RLS: owner only), the auth session (email) and the
/// `delete-account` Edge Function.
final class SupabaseUserRepository: UserRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient
  private let media: StorageMedia

  // MARK: - Init
  init(client: SupabaseClient, media: StorageMedia) {
    self.client = client
    self.media = media
  }

  // MARK: - UserRepositoryProtocol

  func me() async throws -> UserModel {
    try await withDataErrors {
      let session = try await client.auth.session
      let userId = session.user.id.uuidString.lowercased()
      async let profile: ProfileRowDTO = client.from("profiles")
        .select(ProfileRowDTO.columns).eq("id", value: userId).single().execute().value
      async let settings: UserSettingsRowDTO = client.from("user_settings")
        .select(UserSettingsRowDTO.columns).eq("user_id", value: userId).single().execute().value
      return try await profile.toDomain(email: session.user.email ?? "", settings: try await settings.toDomain(), media: media)
    }
  }

  func updateMe(_ update: UserProfileUpdate) async throws -> UserModel {
    try await withDataErrors {
      let userId = try await client.currentUserId()
      let profile = ProfileUpdateRowDTO(update, media: media)
      if !profile.isEmpty {
        try await client.from("profiles").update(profile, returning: .minimal).eq("id", value: userId).execute()
      }
      if let settings = update.settings {
        try await client.from("user_settings")
          .update(UserSettingsRowDTO(settings), returning: .minimal).eq("user_id", value: userId).execute()
      }
    }
    return try await me()
  }

  /// `POST /functions/v1/delete-account` (user JWT, no body → 204): removes the user's Storage
  /// files, then the auth user; profiles, posts, likes and Store data are settled by SQL cascades.
  func deleteMe() async throws {
    try await withDataErrors {
      try await client.functions.invoke("delete-account", options: FunctionInvokeOptions(method: .post))
    }
  }

  /// `profiles` is readable by signed-in users except `role` (column grants), so the full row is fine.
  func profile(id: String) async throws -> PublicProfile {
    try await withDataErrors {
      let row: ProfileRowDTO = try await client.from("profiles")
        .select(ProfileRowDTO.columns).eq("id", value: id).single().execute().value
      return try row.toPublicProfile(media: media)
    }
  }

  func summary(id: String) async throws -> UserSummary {
    try await withDataErrors {
      let row: UserSummaryRowDTO = try await client.from("profiles")
        .select(UserSummaryRowDTO.columns).eq("id", value: id).single().execute().value
      return row.toDomain(media: media)
    }
  }
}
