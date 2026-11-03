//
//  ARExperience.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation

struct ARExperience: Identifiable, Codable, Hashable {
  var id: String?
  let placeId: String
  let title: String
  let subtitle: String
  let modelSource: ARModelSource
  /// Longest side of the model, in meters, when first placed on a surface
  let initialSize: Float

  var viewID: String {
    id ?? UUID().uuidString
  }
}

enum ARModelSource: Codable, Hashable {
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
