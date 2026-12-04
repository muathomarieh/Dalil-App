//
//  LandmarkPrediction.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation

/// What the on-device landmark model sees in a photo.
nonisolated struct LandmarkPrediction: Hashable, Sendable {
  /// Slug of the most likely place (`"petra"`, `"qusayr-amra"`, `"qasr-kharana"`), `nil` when the
  /// model's top answer is "none of them".
  let placeSlug: String?
  /// Calibrated probability of the top answer, 0...1.
  let confidence: Double
  /// Below this confidence the answer is a guess and the app says "not sure".
  let threshold: Double

  var isConfident: Bool { confidence >= threshold }
}
