//
//  TokenStore.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Security
import Synchronization

/// Access + refresh token pair issued by `/auth/*`.
nonisolated struct AuthTokens: Codable, Hashable, Sendable {
  let accessToken: String
  let refreshToken: String
  /// When the access token expires (server `expiresIn` added to the receive time)
  let expiresAt: Date
}

/// Persists the session tokens. Implementations must be safe to call from any thread.
nonisolated protocol TokenStore: Sendable {
  func load() -> AuthTokens?
  func save(_ tokens: AuthTokens)
  func clear()
}

// MARK: - Keychain

/// Stores the tokens as one JSON item in the Keychain (this device only, after first unlock).
nonisolated final class KeychainTokenStore: TokenStore {

  // MARK: - Private Properties
  private let service: String
  private let account = "session"

  init(service: String = (Bundle.main.bundleIdentifier ?? "Dalil") + ".auth") {
    self.service = service
  }

  // MARK: - TokenStore
  func load() -> AuthTokens? {
    var query = baseQuery
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne

    var item: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
          let data = item as? Data else { return nil }
    return try? JSONDecoder().decode(AuthTokens.self, from: data)
  }

  func save(_ tokens: AuthTokens) {
    guard let data = try? JSONEncoder().encode(tokens) else { return }

    let attributes: [String: Any] = [
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    ]
    let status = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
    if status == errSecItemNotFound {
      SecItemAdd(baseQuery.merging(attributes) { $1 } as CFDictionary, nil)
    }
  }

  func clear() {
    SecItemDelete(baseQuery as CFDictionary)
  }

  // MARK: - Helpers
  private var baseQuery: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account
    ]
  }
}

// MARK: - In-Memory

/// Process-lifetime token store for tests and previews.
nonisolated final class InMemoryTokenStore: TokenStore {

  private let tokens: Mutex<AuthTokens?>

  init(tokens: AuthTokens? = nil) {
    self.tokens = Mutex(tokens)
  }

  func load() -> AuthTokens? { tokens.withLock { $0 } }
  func save(_ tokens: AuthTokens) { self.tokens.withLock { $0 = tokens } }
  func clear() { tokens.withLock { $0 = nil } }
}
