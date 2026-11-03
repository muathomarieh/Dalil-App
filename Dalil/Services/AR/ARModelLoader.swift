//
//  ARModelLoader.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation
import RealityKit

final class ARModelLoader: ARModelLoaderProtocol {

  // MARK: - Private Properties
  private let session: URLSession
  private let fileManager: FileManager

  private var cacheDirectory: URL {
    fileManager.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ARModels", isDirectory: true)
  }

  init(session: URLSession = .shared, fileManager: FileManager = .default) {
    self.session = session
    self.fileManager = fileManager
  }

  // MARK: - Load
  func loadModel(for experience: ARExperience) async throws -> ModelEntity {
    let model: Entity

    switch experience.modelSource {
    case .bundled(let fileName):
      model = try await Entity(named: fileName)
    case .remote(let url):
      model = try await Entity(contentsOf: try await cachedFile(for: url))
    case .placeholder:
      model = PlaceholderMonumentFactory.makeTreasury()
    }

    return normalized(model, toSize: experience.initialSize)
  }

  // MARK: - Helpers

  /// Wraps the model in a root entity that sits on the floor (bottom-center at origin),
  /// has the requested size, and a collision box so gestures and taps can hit it.
  private func normalized(_ model: Entity, toSize size: Float) -> ModelEntity {
    let root = ModelEntity()
    root.addChild(model)

    let bounds = model.visualBounds(relativeTo: root)
    let longestSide = max(bounds.extents.x, bounds.extents.y, bounds.extents.z)
    if longestSide > 0 {
      model.scale *= size / longestSide
    }

    let scaledBounds = model.visualBounds(relativeTo: root)
    model.position -= SIMD3(scaledBounds.center.x, scaledBounds.min.y, scaledBounds.center.z)

    let finalBounds = model.visualBounds(relativeTo: root)
    root.components.set(CollisionComponent(shapes: [
      .generateBox(size: finalBounds.extents).offsetBy(translation: finalBounds.center)
    ]))

    return root
  }

  private func cachedFile(for url: URL) async throws -> URL {
    let localURL = cacheDirectory.appendingPathComponent(url.lastPathComponent)
    if fileManager.fileExists(atPath: localURL.path) {
      return localURL
    }

    let (tempURL, _) = try await session.download(from: url)
    try fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    try fileManager.moveItem(at: tempURL, to: localURL)
    return localURL
  }
}
