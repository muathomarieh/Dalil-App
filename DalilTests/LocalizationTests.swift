//
//  LocalizationTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation
import Testing
@testable import Dalil

/// Guards the String Catalog: every UI string has an Arabic translation and nothing is left stale or empty.
struct LocalizationTests {

  // MARK: - Catalog

  private struct Catalog: Decodable {
    let sourceLanguage: String
    let strings: [String: Entry]
  }

  private struct Entry: Decodable {
    let extractionState: String?
    let shouldTranslate: Bool?
    let localizations: [String: Localization]?
  }

  private struct Localization: Decodable {
    let stringUnit: StringUnit?
    let variations: [String: [String: Localization]]?

    /// Every value of this localization (one for a plain string, one per variation otherwise).
    var values: [StringUnit] {
      (stringUnit.map { [$0] } ?? []) + (variations?.values.flatMap { $0.values.flatMap(\.values) } ?? [])
    }
  }

  private struct StringUnit: Decodable {
    let state: String
    let value: String
  }

  /// `name` is `Localizable`, `InfoPlist` (the iPhone app) or `Watch/InfoPlist` (the watch app).
  private static func load(_ name: String) throws -> Catalog {
    let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let url = name.hasPrefix("Watch/")
      ? root.appending(path: "DalilWatch/Resources/\(name.dropFirst(6)).xcstrings")
      : root.appending(path: "Dalil/Resources/\(name).xcstrings")
    return try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
  }

  // MARK: - Tests

  @Test(arguments: ["Localizable", "InfoPlist", "Watch/InfoPlist"])
  func everyKeyHasAnArabicTranslation(catalog name: String) throws {
    let catalog = try Self.load(name)
    #expect(catalog.sourceLanguage == "en")
    #expect(!catalog.strings.isEmpty)

    for (key, entry) in catalog.strings where entry.shouldTranslate != false {
      #expect(!key.isEmpty, "Empty key in \(name)")
      #expect(entry.extractionState != "stale", "Stale key: \(key)")
      let arabic = entry.localizations?["ar"]
      #expect(arabic != nil, "No Arabic for: \(key)")
      let values = arabic?.values ?? []
      #expect(!values.isEmpty, "No Arabic value for: \(key)")
      for unit in values {
        #expect(unit.state == "translated", "Arabic not translated: \(key)")
        #expect(!unit.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty Arabic for: \(key)")
      }
    }
  }

  @Test func arabicKeepsTheFormatArguments() throws {
    let pattern = /%(?:\d+\$)?(lld|ld|d|@|f|lf)/
    func arguments(_ text: String) -> [String] { text.matches(of: pattern).map { String($0.output.1) }.sorted() }

    for (key, entry) in try Self.load("Localizable").strings {
      guard let arabic = entry.localizations?["ar"] else { continue }
      if let unit = arabic.stringUnit {
        #expect(arguments(unit.value) == arguments(key), "Format arguments differ for: \(key)")
      }
      // Plural variants may drop the number ("one review"), but never add or change arguments.
      for unit in arabic.variations?.values.flatMap({ $0.values.compactMap(\.stringUnit) }) ?? [] {
        #expect(Set(arguments(unit.value)).isSubset(of: Set(arguments(key))), "Format arguments differ for: \(key)")
      }
    }
  }

  @Test func appShipsArabic() {
    #expect(Bundle.main.localizations.contains("ar"))
    #expect(ContentLanguage(identifier: Bundle.main.preferredLocalizations.first) == ContentLanguage.current)
  }
}
