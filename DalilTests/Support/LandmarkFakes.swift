//
//  LandmarkFakes.swift
//  DalilTests
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation
@testable import Dalil

/// Returns queued results in order and records what it was asked.
@MainActor
final class FakeLandmarkRecognitionService: LandmarkRecognitionServiceProtocol {
  let supportedPlaceSlugs: Set<String> = ["petra", "qusayr-amra", "qasr-kharana"]
  var results: [Result<LandmarkPrediction, Error>]
  private(set) var recognizedImages: [Data] = []

  init(_ results: Result<LandmarkPrediction, Error>...) {
    self.results = results
  }

  func recognize(imageData: Data) async throws -> LandmarkPrediction {
    recognizedImages.append(imageData)
    return try results.removeFirst().get()
  }
}

extension LandmarkPrediction {
  static func of(_ slug: String?, _ confidence: Double, threshold: Double = 0.7) -> LandmarkPrediction {
    LandmarkPrediction(placeSlug: slug, confidence: confidence, threshold: threshold)
  }
}

extension Place {
  /// A copy of a sample place with another id and slug (e.g. a Supabase row whose id is a UUID).
  func with(id: String, slug: String?) -> Place {
    Place(id: id, name: name, subtitle: subtitle, description: description, location: location, category: category,
          images: images, rating: rating, reviewCount: reviewCount, keyFacts: keyFacts, openingHours: openingHours,
          pricing: pricing, accessibility: accessibility, createdAt: createdAt, updatedAt: updatedAt, slug: slug)
  }
}
