//
//  AuthSession.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation

/// Backend-agnostic signed-in session, emitted by `AuthServiceProtocol.authStateChanges`.
/// Tokens never leave the data layer; the session only carries the user.
nonisolated struct AuthSession: Hashable, Sendable {
  let user: UserModel

  var userId: String { user.id }
}
