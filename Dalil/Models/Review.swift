//
//  Review.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation

/// A star rating with an optional short text; one per user and place. The place's `rating` and
/// `reviewCount` are derived from these on the server.
nonisolated struct Review: Identifiable, Hashable, Sendable {
  let id: String
  let placeId: String
  let author: UserSummary
  var rating: Int
  var text: String
  let createdAt: Date
  var updatedAt: Date
}

/// What the user writes or edits. Mirrors the server checks (`place_reviews`).
nonisolated struct ReviewDraft: Hashable, Sendable {
  var rating: Int
  var text: String

  static let ratingRange = 1...5
  static let maxTextLength = 500
}
