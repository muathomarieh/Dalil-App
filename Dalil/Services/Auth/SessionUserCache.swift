//
//  SessionUserCache.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Synchronization

/// The last `/me` of the signed-in user, kept so an offline launch can show the account instead of
/// looking signed out. Written on every successful sign-in / restore, cleared on sign-out, account
/// deletion and a rejected session. Holds no tokens (those stay in the Keychain).
protocol SessionUserCache: Sendable {
  func load() -> UserModel?
  func save(_ user: UserModel)
  func clear()
}

/// JSON file in Application Support (`Dalil/session-user.json`), excluded from backups and protected
/// until first unlock, like the Keychain tokens.
nonisolated final class FileSessionUserCache: SessionUserCache {

  // MARK: - Private Properties
  private let fileURL: URL

  // MARK: - Init
  init(directory: URL? = nil) {
    let base = directory
      ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appending(path: "Dalil", directoryHint: .isDirectory)
      ?? FileManager.default.temporaryDirectory
    self.fileURL = base.appending(path: "session-user.json")
  }

  // MARK: - SessionUserCache
  func load() -> UserModel? {
    guard let data = try? Data(contentsOf: fileURL) else { return nil }
    return try? JSONDecoder().decode(UserModel.self, from: data)
  }

  func save(_ user: UserModel) {
    guard let data = try? JSONEncoder().encode(user) else { return }
    let directory = fileURL.deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    var url = fileURL
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? url.setResourceValues(values)
  }

  func clear() {
    try? FileManager.default.removeItem(at: fileURL)
  }
}

/// Process-local cache for tests, previews and integration runs.
nonisolated final class InMemorySessionUserCache: SessionUserCache {

  // MARK: - Private Properties
  private let user: Mutex<UserModel?>

  // MARK: - Init
  init(user: UserModel? = nil) {
    self.user = Mutex(user)
  }

  // MARK: - SessionUserCache
  func load() -> UserModel? { user.withLock { $0 } }
  func save(_ user: UserModel) { self.user.withLock { $0 = user } }
  func clear() { user.withLock { $0 = nil } }
}
