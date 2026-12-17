//
//  WatchLink.swift
//  Dalil
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation

/// What the iPhone app and the Apple Watch app tell each other over WatchConnectivity
/// (docs/AI_PLAN.md §12). The watch has no sign-in screen: the phone hands it a one-time token
/// (`watch-session` Edge Function) and the watch turns it into its own session.
nonisolated enum WatchLinkMessage: Equatable, Sendable {
  /// Watch → iPhone: the watch is signed in as `userId`, or signed out (`nil`) and needs a token.
  case watchStatus(userId: String?)
  /// iPhone → watch: sign in as `userId` with this one-time token.
  case signIn(WatchSignInToken)
  /// iPhone → watch: the phone signed out, so the watch signs out too.
  case signOut
  /// iPhone → watch: the phone can't hand over a session right now; `reason` is shown on the watch.
  case unavailable(reason: String)

  private enum Key {
    static let kind = "kind"
    static let userId = "userId"
    static let tokenHash = "tokenHash"
    static let reason = "reason"
  }

  // MARK: - Init
  /// Reads a WatchConnectivity message, user info or application context; `nil` for anything else.
  init?(dictionary: [String: Any]) {
    switch dictionary[Key.kind] as? String {
    case "watchStatus":
      let userId = dictionary[Key.userId] as? String
      self = .watchStatus(userId: userId?.isEmpty == false ? userId : nil)
    case "signIn":
      guard let tokenHash = dictionary[Key.tokenHash] as? String, !tokenHash.isEmpty,
            let userId = dictionary[Key.userId] as? String, !userId.isEmpty else { return nil }
      self = .signIn(WatchSignInToken(tokenHash: tokenHash, userId: userId))
    case "signOut":
      self = .signOut
    case "unavailable":
      self = .unavailable(reason: dictionary[Key.reason] as? String ?? "")
    default:
      return nil
    }
  }

  // MARK: - Properties
  /// Property-list values only, as WatchConnectivity requires.
  var dictionary: [String: Any] {
    switch self {
    case .watchStatus(let userId):
      return [Key.kind: "watchStatus", Key.userId: userId ?? ""]
    case .signIn(let token):
      return [Key.kind: "signIn", Key.tokenHash: token.tokenHash, Key.userId: token.userId]
    case .signOut:
      return [Key.kind: "signOut"]
    case .unavailable(let reason):
      return [Key.kind: "unavailable", Key.reason: reason]
    }
  }
}

/// A one-time sign-in for the watch: the hashed magic-link token of the phone's user, valid for a
/// short time and only once. Verifying it gives the watch its own session and refresh token.
nonisolated struct WatchSignInToken: Hashable, Sendable {
  let tokenHash: String
  /// Lowercased, like every id in the app.
  let userId: String
}

/// What the iPhone does when it hears from the watch or its own session changes.
nonisolated enum WatchLinkDecision: Equatable, Sendable {
  case sendSignIn
  case sendSignOut
  case nothing

  /// - Parameters:
  ///   - phoneUserId: who is signed in on the phone (`nil` = signed out).
  ///   - watchUserId: who the watch says it is signed in as (`nil` = signed out or unknown).
  static func decide(phoneUserId: String?, watchUserId: String?) -> WatchLinkDecision {
    switch (phoneUserId, watchUserId) {
    case (nil, nil): .nothing
    case (nil, _?): .sendSignOut
    case (let phone?, let watch): phone == watch ? .nothing : .sendSignIn
    }
  }
}
