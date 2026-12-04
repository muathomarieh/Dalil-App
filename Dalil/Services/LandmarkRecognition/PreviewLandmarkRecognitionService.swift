//
//  PreviewLandmarkRecognitionService.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation

/// Returns a fixed answer after a short delay, for `#Preview`s.
final class PreviewLandmarkRecognitionService: LandmarkRecognitionServiceProtocol {

  // MARK: - Properties
  let supportedPlaceSlugs: Set<String> = ["petra", "qusayr-amra", "qasr-kharana"]
  private let prediction: LandmarkPrediction

  // MARK: - Init
  init(prediction: LandmarkPrediction = LandmarkPrediction(placeSlug: "petra", confidence: 0.93, threshold: 0.7)) {
    self.prediction = prediction
  }

  // MARK: - Recognize
  func recognize(imageData: Data) async throws -> LandmarkPrediction {
    try await Task.sleep(for: .milliseconds(600))
    return prediction
  }
}
