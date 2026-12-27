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
/// name ("Hey Daliel", "Hey, Dalo"), so the spellings they produce are accepted too, but not everyday
/// words and names: "Hi Daniel", "Hey Dalia" or "أي دليل" ("any evidence") come up in normal talk.
nonisolated enum WakeWordMatcher {

  // MARK: - Private Properties
  private static let greeting = "(?:يا|هاي|هلا|مرحبا|hey|hi|hay|hei|okay|ok|ya)"
  /// دليل, written alone or joined to يا ("يادليل").
  private static let arabicName = "دا?ليل"
  /// Dalil, Daleel, Daliel, Dallil, Dahlil, Delil…; run into the next word (Dalilian); cut short (Dalo, Dali).
  private static let latinName = "(?:da+l+ee?l|dahl[ie]+l|dal+[ie]+l|del+[ie]+l|dalil(?:ian|in)|da lil|dal+[ou]r?|dalio?)"
  /// Names that are only this name after "hey": what an iPhone made of "Hey Dalil".
  private static let looseName = "(?:dal+[ie]+d|delhi|dalol|daloo|dolo|the lilian)"
  /// More of them, from "Hey" in the user's own voice. Too close to real names and words for "hi".
  private static let loosestName = "(?:dil+|dale|delete(?! (?:it|the|this|that|my))|delilah|nahe+l|nelil)"
  /// "Yeah, Dalil" is how English hears "يا دليل", but "yeah" is said a lot, so the name must be right.
  /// "Dalilian" is the name run into "شو".
  private static let exactName = "(?:dal+(?:i|ee)l(?:ian)?|the lilian)"
  private static let boundary = "[\\s,،.!?؟:;\"'«»-]"
  /// Short vowels, the Arabic stretching line, and the invisible direction marks Apple's Arabic recognizer
  /// puts in front of the first words it hears.
  private static let ignored = "[\\u064B-\\u0652\\u0640\\u200B-\\u200F\\u202A-\\u202E\\u2066-\\u2069\\uFEFF]"

  private static let regex: NSRegularExpression = {
    let phrase = "\(greeting)\(boundary)*(?:\(arabicName)|\(latinName))|(?:hey|hi)\(boundary)*\(looseName)|hey\(boundary)*\(loosestName)|(?:yeah|yah)\(boundary)*\(exactName)"
    let pattern = "(?:^|\(boundary))(?:\(phrase))(?=$|\(boundary))"
    // The pattern is a constant, so a failure here is a programming error.
    return try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
  }()

  // MARK: - Methods
  /// The text after the last wake phrase in `text` (trimmed; empty if nothing follows yet), or `nil`
  /// when `text` has no wake phrase.
  static func command(afterWakeWordIn text: String) -> String? {
    let text = text.replacingOccurrences(of: ignored, with: "", options: .regularExpression)
    let range = NSRange(text.startIndex..., in: text)
    guard let match = regex.matches(in: text, range: range).last,
          let end = Range(match.range, in: text)?.upperBound else { return nil }
    return String(text[end...]).trimmingCharacters(in: trimmed)
  }

  /// Spaces and the punctuation people put after a name ("Hey Dalil, …").
  static let trimmed = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",،.!?؟:;-—"))
}
