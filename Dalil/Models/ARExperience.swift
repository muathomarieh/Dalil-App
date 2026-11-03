//
//  ARExperience.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation

nonisolated struct ARExperience: Identifiable, Hashable, Sendable {
  let id: String
  let placeId: String
  let title: String
  let subtitle: String
  let modelSource: ARModelSource
  /// Longest side of the model, in meters, when first placed on a surface
  let initialSize: Float
}

nonisolated enum ARModelSource: Hashable, Sendable {
  /// A .usdz / .reality file shipped in the app bundle (name without extension)
  case bundled(fileName: String)
  /// A .usdz file downloaded on demand and cached on disk
  case remote(url: URL)
  /// Generated in code until a real model exists
  case placeholder
}

enum ARPlacementState: Equatable {
  case searchingSurface
  case readyToPlace
  case placed
}
