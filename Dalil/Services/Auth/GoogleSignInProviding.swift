//
//  GoogleSignInProviding.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Gets a Google ID token for `AuthServiceProtocol.signInWithGoogle(idToken:userType:)`.
/// Keeps ViewModels free of the Google SDK; `GoogleSignInClient` is the real implementation.
protocol GoogleSignInProviding: AnyObject {
  /// `false` when the build has no `GOOGLE_CLIENT_ID`: the button shows a disabled state.
  var isAvailable: Bool { get }
  /// Presents Google's sign-in sheet and returns the ID token (JWT) for our server.
  func signIn() async throws -> String
  /// Completes the OAuth redirect (`.onOpenURL`). Returns `true` if the URL was Google's.
  @discardableResult
  func handle(_ url: URL) -> Bool
}

nonisolated enum GoogleSignInError: LocalizedError, Equatable, Sendable {
  case notConfigured
  /// The user closed the sheet; not shown as an error.
  case cancelled
  case noPresenter
  case missingToken

  var errorDescription: String? {
    switch self {
    case .notConfigured: return "Google sign-in isn't set up for this build."
    case .cancelled: return nil
    case .noPresenter: return "Couldn't open Google sign-in. Please try again."
    case .missingToken: return "Google didn't return a sign-in token. Please try again."
    }
  }
}

/// Used by previews, tests and builds without a Google client id.
nonisolated final class UnavailableGoogleSignIn: GoogleSignInProviding {
  var isAvailable: Bool { false }
  func signIn() async throws -> String { throw GoogleSignInError.notConfigured }
  func handle(_ url: URL) -> Bool { false }
}
