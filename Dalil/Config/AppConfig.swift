//
//  AppConfig.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Build-time configuration: xcconfig → Info.plist (`$(API_BASE_URL)`, `$(GOOGLE_CLIENT_ID)`) → here.
nonisolated struct AppConfig: Sendable, Equatable {

  // MARK: - Properties
  /// Server root without `/v1`, e.g. `http://localhost:8080`. `nil` → the app runs on in-memory data.
  let apiBaseURL: URL?
  /// Google OAuth iOS client id (Phase 3 sign-in).
  let googleClientID: String?

  // MARK: - Init
  init(apiBaseURL: URL?, googleClientID: String? = nil) {
    self.apiBaseURL = apiBaseURL
    self.googleClientID = googleClientID
  }

  init(infoDictionary: [String: Any]) {
    let baseURL = Self.value(for: "API_BASE_URL", in: infoDictionary).flatMap(URL.init(string:))
    self.apiBaseURL = baseURL?.scheme != nil && baseURL?.host() != nil ? baseURL : nil
    self.googleClientID = Self.value(for: "GOOGLE_CLIENT_ID", in: infoDictionary)
  }

  /// Configuration of the running app bundle.
  static var current: AppConfig {
    AppConfig(infoDictionary: Bundle.main.infoDictionary ?? [:])
  }

  /// No server: everything in memory.
  static let offline = AppConfig(apiBaseURL: nil)

  // MARK: - Helpers

  /// Empty strings and unexpanded `$(VAR)` placeholders count as "not set".
  private static func value(for key: String, in info: [String: Any]) -> String? {
    guard let raw = (info[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
          !raw.isEmpty, !raw.hasPrefix("$(") else { return nil }
    return raw
  }
}
