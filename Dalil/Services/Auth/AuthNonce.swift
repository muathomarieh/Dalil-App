//
//  AuthNonce.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import CryptoKit
import Foundation

/// One-time nonce for Sign in with Apple / Google. The provider request gets `hashed`
/// (hex SHA-256), the backend gets `raw` and checks that it hashes to the token's `nonce` claim,
/// so a stolen ID token can't be replayed.
nonisolated struct AuthNonce: Hashable, Sendable {

  // MARK: - Properties
  let raw: String

  /// Lowercase hex SHA-256 of `raw` — what Supabase Auth compares with the ID token's `nonce`.
  var hashed: String {
    SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
  }

  // MARK: - Init
  init(raw: String) {
    self.raw = raw
  }

  /// 32 random bytes from the system CSPRNG, base64url.
  static func make() -> AuthNonce {
    var generator = SystemRandomNumberGenerator()
    let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
    let raw = Data(bytes).base64EncodedString()
      .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    return AuthNonce(raw: raw)
  }
}
