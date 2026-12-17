//
//  SpeechChunker.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import Foundation

/// Cuts a streamed reply into sentence-sized pieces for the voice, so speaking can start after the
/// first sentence instead of after the whole reply. The first piece may be short (quick start); later
/// ones are grouped up to `minLength` so there are fewer requests and fewer pauses.
nonisolated struct SpeechChunker {

  // MARK: - Properties
  var firstMinLength = 20
  var minLength = 80
  var maxLength = 400

  // MARK: - Private Properties
  private var buffer = ""
  private var emittedAny = false

  private static let sentenceEnds: Set<Character> = [".", "!", "?", "؟", "؛", "…", "\n"]

  // MARK: - Methods
  /// Adds streamed text and returns the pieces that are ready to speak.
  mutating func append(_ text: String) -> [String] {
    buffer += text
    var pieces: [String] = []
    while let cut = nextCut() {
      let piece = Self.cleaned(String(buffer[..<cut]))
      buffer = String(buffer[cut...])
      if !piece.isEmpty {
        pieces.append(piece)
        emittedAny = true
      }
    }
    return pieces
  }

  /// The rest of the reply once no more text is coming.
  mutating func flush() -> String? {
    let piece = Self.cleaned(buffer)
    buffer = ""
    return piece.isEmpty ? nil : piece
  }

  // MARK: - Private Methods
  /// Where to cut: after the first sentence end that makes the piece long enough, or at the last
  /// space when the text runs past `maxLength` with no sentence end.
  private func nextCut() -> String.Index? {
    let minimum = emittedAny ? minLength : firstMinLength
    var index = buffer.startIndex
    var count = 0
    var lastSpace: String.Index?
    while index < buffer.endIndex {
      let character = buffer[index]
      let next = buffer.index(after: index)
      count += 1
      if character == " " || character == "," || character == "،" { lastSpace = next }
      // A sentence end counts once a space follows it, so "3.5" and a "." still streaming don't cut.
      let endsSentence = Self.sentenceEnds.contains(character)
        && (character == "\n" || (next < buffer.endIndex && buffer[next].isWhitespace))
      if count >= minimum && endsSentence { return next }
      if count >= maxLength { return lastSpace ?? next }
      index = next
    }
    return nil
  }

  /// Removes what shouldn't be read aloud: Markdown marks, link targets and bare URLs.
  static func cleaned(_ text: String) -> String {
    var text = text
    // [label](url) -> label
    text = text.replacingOccurrences(of: "\\[([^\\]]+)\\]\\([^)]*\\)", with: "$1", options: .regularExpression)
    text = text.replacingOccurrences(of: "https?://\\S+", with: "", options: .regularExpression)
    text = text.replacingOccurrences(of: "[*_#`>|~]+", with: "", options: .regularExpression)
    text = text.replacingOccurrences(of: "(?m)^\\s*[-•]\\s+", with: "", options: .regularExpression)
    text = text.replacingOccurrences(of: "[ \\t]{2,}", with: " ", options: .regularExpression)
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}
