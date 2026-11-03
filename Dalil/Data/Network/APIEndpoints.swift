//
//  APIEndpoints.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// One namespace per section of docs/API.md. Paths are relative to `/v1`.
// §7 Store endpoints go in a `StoreEndpoints` namespace (new file) when commerce lands.

// MARK: - §1 Auth
nonisolated enum AuthEndpoints {
  static func register(_ body: RegisterRequestDTO) -> Endpoint<AuthResponseDTO> {
    Endpoint(.post, "/auth/register", body: body)
  }
  static func login(_ body: LoginRequestDTO) -> Endpoint<AuthResponseDTO> {
    Endpoint(.post, "/auth/login", body: body)
  }
  static func apple(_ body: AppleSignInRequestDTO) -> Endpoint<AuthResponseDTO> {
    Endpoint(.post, "/auth/apple", body: body)
  }
  static func google(_ body: GoogleSignInRequestDTO) -> Endpoint<AuthResponseDTO> {
    Endpoint(.post, "/auth/google", body: body)
  }
  static func refresh(refreshToken: String) -> Endpoint<AuthResponseDTO> {
    Endpoint(.post, "/auth/refresh", body: RefreshTokenRequestDTO(refreshToken: refreshToken))
  }
  static func logout(refreshToken: String) -> Endpoint<EmptyResponse> {
    Endpoint(.post, "/auth/logout", body: RefreshTokenRequestDTO(refreshToken: refreshToken))
  }
}

// MARK: - §2 Users
nonisolated enum UserEndpoints {
  static let me = Endpoint<UserDTO>(.get, "/me", auth: .required)
  static func updateMe(_ body: UpdateMeRequestDTO) -> Endpoint<UserDTO> {
    Endpoint(.patch, "/me", body: body, auth: .required)
  }
  static let deleteMe = Endpoint<EmptyResponse>(.delete, "/me", auth: .required)
  static func user(id: String) -> Endpoint<UserSummaryDTO> {
    Endpoint(.get, "/users/\(id)", auth: .required)
  }
  static let myAchievements = Endpoint<[AchievementDTO]>(.get, "/me/achievements", auth: .required)
}

// MARK: - §3 Places & AR
nonisolated enum PlaceEndpoints {
  static func list(category: String?, query: String?, cursor: String?, limit: Int) -> Endpoint<PageDTO<PlaceDTO>> {
    Endpoint(.get, "/places", query: .make([("category", category), ("q", query)]) + .page(cursor: cursor, limit: limit))
  }
  static func trending(limit: Int) -> Endpoint<[PlaceDTO]> {
    Endpoint(.get, "/places/trending", query: .make([("limit", String(limit))]))
  }
  static func place(id: String) -> Endpoint<PlaceDTO> {
    Endpoint(.get, "/places/\(id)")
  }
  static func arExperience(placeId: String) -> Endpoint<ARExperienceDTO> {
    Endpoint(.get, "/places/\(placeId)/ar-experience")
  }
}

// MARK: - §4 Posts
nonisolated enum PostEndpoints {
  /// `sort` is omitted for the default (`newest`).
  static func list(
    category: String?, placeId: String?, authorId: String?, query: String? = nil, sort: String? = nil,
    cursor: String?, limit: Int
  ) -> Endpoint<PageDTO<PostDTO>> {
    Endpoint(
      .get, "/posts",
      query: .make([
        ("category", category), ("placeId", placeId), ("authorId", authorId), ("q", query), ("sort", sort)
      ]) + .page(cursor: cursor, limit: limit),
      auth: .optional
    )
  }
  static func post(id: String) -> Endpoint<PostDTO> {
    Endpoint(.get, "/posts/\(id)", auth: .optional)
  }
  static func create(_ body: CreatePostRequestDTO) -> Endpoint<PostDTO> {
    Endpoint(.post, "/posts", body: body, auth: .required)
  }
  static func update(id: String, _ body: UpdatePostRequestDTO) -> Endpoint<PostDTO> {
    Endpoint(.patch, "/posts/\(id)", body: body, auth: .required)
  }
  static func delete(id: String) -> Endpoint<EmptyResponse> {
    Endpoint(.delete, "/posts/\(id)", auth: .required)
  }
  static func like(id: String) -> Endpoint<LikeResponseDTO> {
    Endpoint(.put, "/posts/\(id)/like", auth: .required)
  }
  static func unlike(id: String) -> Endpoint<LikeResponseDTO> {
    Endpoint(.delete, "/posts/\(id)/like", auth: .required)
  }
}

// MARK: - §5 Achievements
nonisolated enum AchievementEndpoints {
  static let all = Endpoint<[AchievementDTO]>(.get, "/achievements")
}

// MARK: - §6 Uploads
nonisolated enum UploadEndpoints {
  static func create(_ body: CreateUploadRequestDTO) -> Endpoint<UploadTicketDTO> {
    Endpoint(.post, "/uploads", body: body, auth: .required)
  }
}
