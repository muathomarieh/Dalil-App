//
//  ARExperienceService.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation
import ARKit

// MARK: - AR Experience Service

final class ARExperienceService: ARExperienceServiceProtocol {

  private let repository: ARExperienceRepositoryProtocol

  init(repository: ARExperienceRepositoryProtocol) {
    self.repository = repository
  }

  func getExperience(placeId: String) async throws -> ARExperience {
    return try await repository.getByPlace(placeId: placeId)
  }

  func recordView(experienceId: String) async throws -> Bool {
    try await repository.recordView(experienceId: experienceId)
  }
}

// MARK: - AR Capability Provider

struct ARKitCapabilityProvider: ARCapabilityProviding {

  var isWorldTrackingSupported: Bool {
    ARWorldTrackingConfiguration.isSupported
  }
}
