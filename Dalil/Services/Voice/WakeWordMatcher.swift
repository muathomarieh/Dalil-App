//
//  WakeWordMatcher.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import Foundation

/// Finds "يا دليل" / "Hey Dalil" in what the listener heard and returns the words that follow it.
///
/// A greeting word is required before the name, so the guide saying "Dalil" in its own reply (or a
/// sentence that merely mentions the app) doesn't wake it. English recognizers often misspell the
/// name, so the spellings they produce are accepted too, but not real words and names: "Hi Daniel" or
/// "أي دليل" ("any evidence") come up in everyday talk.
nonisolated enum WakeWordMatcher {

  // MARK: - Private Properties
  private static let greeting = "(?:يا|يَا|هاي|هلا|مرحبا|hey|hi|hay|hei|okay|ok|ya)"
  /// دليل with optional short vowels, written alone or joined to يا ("يادليل").
  private static let arabicName = "د[\\u064B-\\u0652]?ل[\\u064B-\\u0652]?ي[\\u064B-\\u0652]?ل"
  private static let latinName = "(?:dalil|daleel|dalel|dahlil|dahleel|delil|deleel|da lil)"
  private static let boundary = "[\\s,،.!?؟:;\"'«»]"

  private static let regex: NSRegularExpression = {
    let pattern = "(?:^|\(boundary))\(greeting)\(boundary)*\\s*(?:\(arabicName)|\(latinName))(?=$|\(boundary))"
    // The pattern is a constant, so a failure here is a programming error.
    return try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
  }()

  // MARK: - Methods
  /// The text after the last wake phrase in `text` (trimmed; empty if nothing follows yet), or `nil`
  /// when `text` has no wake phrase.
  static func command(afterWakeWordIn text: String) -> String? {
    let range = NSRange(text.startIndex..., in: text)
    guard let match = regex.matches(in: text, range: range).last,
          let end = Range(match.range, in: text)?.upperBound else { return nil }
    return String(text[end...]).trimmingCharacters(in: trimmed)
  }

  /// Spaces and the punctuation people put after a name ("Hey Dalil, …").
  static let trimmed = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",،.!?؟:;-—"))
}
