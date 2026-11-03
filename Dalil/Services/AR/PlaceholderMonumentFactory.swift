//
//  PlaceholderMonumentFactory.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import UIKit
import RealityKit

// TEMPORARY: a simple Treasury-style facade built from primitives, used until real .usdz models exist.
// Units are arbitrary; ARModelLoader rescales the result.
enum PlaceholderMonumentFactory {

  // MARK: - Materials
  private static let sandstone = SimpleMaterial(color: UIColor(red: 0.80, green: 0.52, blue: 0.42, alpha: 1), roughness: 0.85, isMetallic: false)
  private static let darkSandstone = SimpleMaterial(color: UIColor(red: 0.45, green: 0.25, blue: 0.20, alpha: 1), roughness: 0.9, isMetallic: false)

  // MARK: - Build
  static func makeTreasury() -> Entity {
    let root = Entity()
    root.name = "PlaceholderTreasury"

    /// Back wall carved into the cliff
    root.addChild(box(size: [1.0, 1.32, 0.08], at: [0, 0.66, -0.12]))

    /// Lower level
    root.addChild(box(size: [1.0, 0.04, 0.40], at: [0, 0.02, 0]))
    for x: Float in [-0.40, -0.24, -0.08, 0.08, 0.24, 0.40] {
      root.addChild(column(radius: 0.03, height: 0.50, at: [x, 0.29, 0.12]))
    }
    root.addChild(box(size: [0.16, 0.30, 0.01], at: [0, 0.19, -0.075], material: darkSandstone))
    root.addChild(box(size: [1.0, 0.08, 0.32], at: [0, 0.58, 0]))

    /// Pediment
    root.addChild(box(size: [0.56, 0.03, 0.30], at: [-0.25, 0.68, 0], rotationZ: 0.32))
    root.addChild(box(size: [0.56, 0.03, 0.30], at: [0.25, 0.68, 0], rotationZ: -0.32))

    /// Upper level
    root.addChild(box(size: [1.0, 0.04, 0.28], at: [0, 0.80, 0]))
    root.addChild(column(radius: 0.13, height: 0.32, at: [0, 0.98, 0]))
    for side: Float in [-1, 1] {
      root.addChild(column(radius: 0.022, height: 0.32, at: [side * 0.38, 0.98, 0.06]))
      root.addChild(column(radius: 0.022, height: 0.32, at: [side * 0.28, 0.98, 0.06]))
      root.addChild(box(size: [0.24, 0.05, 0.20], at: [side * 0.33, 1.165, 0]))
    }

    /// Tholos roof and urn
    let roof = ModelEntity(mesh: .generateCone(height: 0.12, radius: 0.15), materials: [sandstone])
    roof.position = [0, 1.20, 0]
    root.addChild(roof)

    let urn = ModelEntity(mesh: .generateSphere(radius: 0.035), materials: [sandstone])
    root.addChild(urn)
    urn.position = [0, 1.29, 0]

    return root
  }

  // MARK: - Helpers
  private static func box(size: SIMD3<Float>, at position: SIMD3<Float>, rotationZ: Float = 0, material: SimpleMaterial = sandstone) -> ModelEntity {
    let entity = ModelEntity(mesh: .generateBox(size: size), materials: [material])
    entity.position = position
    entity.orientation = simd_quatf(angle: rotationZ, axis: [0, 0, 1])
    return entity
  }

  private static func column(radius: Float, height: Float, at position: SIMD3<Float>) -> ModelEntity {
    let entity = ModelEntity(mesh: .generateCylinder(height: height, radius: radius), materials: [sandstone])
    entity.position = position
    return entity
  }
}
