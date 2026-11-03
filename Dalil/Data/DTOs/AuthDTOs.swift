//
//  AuthDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

// MARK: - Responses

/// `AuthResponse` — returned by every `/auth/*` endpoint except logout.
nonisolated struct AuthResponseDTO: Codable, Sendable {
  let accessToken: String
  let refreshToken: String
  /// Access-token lifetime in seconds
  let expiresIn: Int
  let user: UserDTO
}

// MARK: - Requests

nonisolated struct RegisterRequestDTO: Encodable, Sendable {
  let email: String
  let password: String
  let displayName: String
  let userType: String
}

nonisolated struct LoginRequestDTO: Encodable, Sendable {
  let email: String
  let password: String
}

nonisolated struct AppleSignInRequestDTO: Encodable, Sendable {
  let identityToken: String
  let displayName: String?
  let userType: String?
}

nonisolated struct GoogleSignInRequestDTO: Encodable, Sendable {
  let idToken: String
  let userType: String?
}

/// Body of `/auth/refresh` and `/auth/logout`.
nonisolated struct RefreshTokenRequestDTO: Encodable, Sendable {
  let refreshToken: String
}
