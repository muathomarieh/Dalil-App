//
//  CoreMLLandmarkRecognitionService.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import CoreML
import Foundation
import ImageIO
import Vision

/// Runs the bundled `LandmarkClassifier` Core ML model (built by `ml/landmark-recognition`) through Vision.
/// Everything happens on device; the model is loaded on first use and kept.
final class CoreMLLandmarkRecognitionService: LandmarkRecognitionServiceProtocol {

  // MARK: - Properties
  /// The model's place labels (its fourth label, `other`, means none of them).
  let supportedPlaceSlugs: Set<String> = ["petra", "qusayr-amra", "qasr-kharana"]

  // MARK: - Private Properties
  private let bundle: Bundle
  private var model: Task<LandmarkModel, Error>?

  // MARK: - Init
  init(bundle: Bundle = .main) {
    self.bundle = bundle
  }

  // MARK: - Recognize
  func recognize(imageData: Data) async throws -> LandmarkPrediction {
    let loading = model ?? Task { [bundle] in try await LandmarkModel.load(from: bundle) }
    model = loading
    let loaded: LandmarkModel
    do {
      loaded = try await loading.value
    } catch {
      model = nil  // try again next time
      throw error
    }
    return try await loaded.classify(imageData)
  }
}

// MARK: - Errors
nonisolated enum LandmarkRecognitionError: LocalizedError, Equatable {
  case modelUnavailable
  case unreadableImage

  var errorDescription: String? {
    switch self {
    case .modelUnavailable: String(localized: "Photo recognition isn't available right now.")
    case .unreadableImage: String(localized: "That photo couldn't be read. Try another one.")
    }
  }
}

// MARK: - Model
/// The loaded Vision request plus the "not sure" threshold the training pipeline stored in the model metadata.
private nonisolated struct LandmarkModel: Sendable {
  static let name = "LandmarkClassifier"
  static let otherLabel = "other"
  /// Used only if the model metadata has no threshold.
  static let fallbackThreshold = 0.7

  let request: CoreMLRequest
  let threshold: Double

  @concurrent
  static func load(from bundle: Bundle) async throws -> LandmarkModel {
    guard let url = bundle.url(forResource: name, withExtension: "mlmodelc") else {
      throw LandmarkRecognitionError.modelUnavailable
    }
    let configuration = MLModelConfiguration()
    configuration.computeUnits = .all
    let mlModel = try await MLModel.load(contentsOf: url, configuration: configuration)
    let metadata = mlModel.modelDescription.metadata[.creatorDefinedKey] as? [String: String]
    var request = CoreMLRequest(model: try CoreMLModelContainer(model: mlModel))
    request.cropAndScaleAction = .centerCrop  // the model was evaluated on centre crops
    return LandmarkModel(
      request: request,
      threshold: metadata?["confidenceThreshold"].flatMap(Double.init) ?? fallbackThreshold
    )
  }

  @concurrent
  func classify(_ imageData: Data) async throws -> LandmarkPrediction {
    guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
          CGImageSourceGetCount(source) > 0 else {
      throw LandmarkRecognitionError.unreadableImage
    }
    let handler = ImageRequestHandler(imageData, orientation: Self.orientation(of: source))
    let observations = try await handler.perform(request).compactMap { $0 as? ClassificationObservation }
    guard let top = observations.max(by: { $0.confidence < $1.confidence }) else {
      throw LandmarkRecognitionError.unreadableImage
    }
    return LandmarkPrediction(
      placeSlug: top.identifier == Self.otherLabel ? nil : top.identifier,
      confidence: Double(top.confidence),
      threshold: threshold
    )
  }

  private static func orientation(of source: CGImageSource) -> CGImagePropertyOrientation {
    let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    let raw = properties?[kCGImagePropertyOrientation] as? UInt32
    return raw.flatMap(CGImagePropertyOrientation.init(rawValue:)) ?? .up
  }
}
