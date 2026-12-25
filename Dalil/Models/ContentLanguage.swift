//
//  ContentLanguage.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation

/// Language of backend content (place texts, AR titles, narration). English is the base; Arabic
/// values are optional and fall back to English when missing.
nonisolated enum ContentLanguage: String, CaseIterable, Hashable, Sendable {
  case english = "en"
  case arabic = "ar"

  /// The app's language: the localization the app's UI is running in (`Bundle.main.preferredLocalizations`,
  /// which follows the per-app language setting, otherwise the device language). Anything that isn't
  /// Arabic reads English content, so place texts always match the UI language.
  static var current: ContentLanguage {
    ContentLanguage(identifier: Bundle.main.preferredLocalizations.first)
  }

  /// `"ar"`, `"ar-JO"`, `"ar_SA"` → `.arabic`; everything else (or `nil`) → `.english`.
  init(identifier: String?) {
    let code = identifier.map { Locale(identifier: $0).language.languageCode?.identifier ?? $0 }
    self = code == ContentLanguage.arabic.rawValue ? .arabic : .english
  }

  /// The language of something the user said or typed: Arabic letters mean Arabic, Latin letters English,
  /// neither the app's language.
  static func spoken(in text: String) -> ContentLanguage {
    if text.unicodeScalars.contains(where: { (0x0600...0x06FF).contains($0.value) }) { return .arabic }
    if text.unicodeScalars.contains(where: { CharacterSet.letters.contains($0) && $0.isASCII }) { return .english }
    return .current
  }

  /// The Arabic value when this is `.arabic` and it is present and not blank, otherwise `english`.
  func pick(_ english: String, arabic: String?) -> String {
    guard self == .arabic, let arabic, !arabic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return english }
    return arabic
  }

  /// Lists are taken whole: the Arabic list when non-empty, otherwise the English one.
  func pick(_ english: [String], arabic: [String]?) -> [String] {
    guard self == .arabic, let arabic, !arabic.isEmpty else { return english }
    return arabic
  }

  /// Same rule for optional values such as narration URLs: Arabic when present, else English.
  func pick<Value>(_ english: Value?, arabic: Value?) -> Value? {
    self == .arabic ? (arabic ?? english) : english
  }
}

nonisolated extension Locale {
  /// The app's language with the device's region, for dates and times. `Locale.current` follows the
  /// device region's language, so a US-region iPhone would write "40 minutes ago" in the Arabic UI.
  static var app: Locale {
    var components = Locale.Components(locale: .current)
    components.languageComponents = Locale.Language.Components(identifier: ContentLanguage.current.rawValue)
    components.region = Locale.current.region
    return Locale(components: components)
  }
}
