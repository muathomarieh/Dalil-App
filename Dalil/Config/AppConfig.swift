//
//  AppConfig.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Build-time configuration: xcconfig → Info.plist (`$(SUPABASE_URL)`, `$(SUPABASE_PUBLISHABLE_KEY)`,
/// `$(GOOGLE_CLIENT_ID)`) → here.
nonisolated struct AppConfig: Sendable, Equatable {

  // MARK: - Properties
  /// The Supabase project. `nil` (URL or key missing) → the app runs on in-memory data.
  let supabase: SupabaseConfig?
  /// Google OAuth iOS client id.
  let googleClientID: String?

  // MARK: - Init
  init(supabase: SupabaseConfig?, googleClientID: String? = nil) {
    self.supabase = supabase
    self.googleClientID = googleClientID
  }

  init(infoDictionary: [String: Any]) {
    let url = Self.value(for: "SUPABASE_URL", in: infoDictionary).flatMap(URL.init(string:))
    let key = Self.value(for: "SUPABASE_PUBLISHABLE_KEY", in: infoDictionary)
    if let url, url.scheme != nil, url.host() != nil, let key {
      self.supabase = SupabaseConfig(url: url, publishableKey: key)
    } else {
      self.supabase = nil
    }
    self.googleClientID = Self.value(for: "GOOGLE_CLIENT_ID", in: infoDictionary)
  }

  /// Configuration of the running app bundle.
  static var current: AppConfig {
    AppConfig(infoDictionary: Bundle.main.infoDictionary ?? [:])
  }

  /// No backend: everything in memory.
  static let offline = AppConfig(supabase: nil)

  // MARK: - Helpers

  /// Empty strings and unexpanded `$(VAR)` placeholders count as "not set".
  private static func value(for key: String, in info: [String: Any]) -> String? {
    guard let raw = (info[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
          !raw.isEmpty, !raw.hasPrefix("$(") else { return nil }
    return raw
  }
}

/// Where the Supabase project lives. The publishable (anon) key is public by design; Row Level
/// Security decides what it may do. The service_role key never ships in the app.
nonisolated struct SupabaseConfig: Sendable, Equatable {
  /// Project root, e.g. `https://<ref>.supabase.co` or `http://127.0.0.1:54321`.
  let url: URL
  let publishableKey: String
}
