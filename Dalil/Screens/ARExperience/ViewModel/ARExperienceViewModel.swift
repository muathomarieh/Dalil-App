//
//  ARExperienceViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation
import RealityKit

@MainActor
@Observable
final class ARExperienceViewModel {

  // MARK: - Properties
  var experience: ARExperience?
  var model: ModelEntity?
  var isLoading = false
  var errorMessage: String?

  var placementState: ARPlacementState = .searchingSurface
  /// Incremented to ask the AR scene to remove the placed model
  private(set) var resetToken = 0

  let isARSupported: Bool

  var instructionText: String {
    guard isARSupported else {
      return String(localized: "AR isn't supported on this device. Drag to rotate, pinch to zoom.")
    }
    switch placementState {
    case .searchingSurface:
      return String(localized: "Move your phone slowly to find a flat surface")
    case .readyToPlace:
      return String(localized: "Tap on the surface to place the monument")
    case .placed:
      return String(localized: "Pinch to resize, twist to rotate, drag to move")
    }
  }

  // MARK: - Dependencies
  private let placeId: String
  private let experienceService: ARExperienceServiceProtocol
  private let modelLoader: ARModelLoaderProtocol

  // MARK: - Initialization
  init(placeId: String,
       experienceService: ARExperienceServiceProtocol,
       modelLoader: ARModelLoaderProtocol,
       capabilities: ARCapabilityProviding) {
    self.placeId = placeId
    self.experienceService = experienceService
    self.modelLoader = modelLoader
    self.isARSupported = capabilities.isWorldTrackingSupported
  }

  // MARK: - Load
  func load() async {
    guard model == nil else { return }

    isLoading = true
    errorMessage = nil

    do {
      let experience = try await experienceService.getExperience(placeId: placeId)
      self.experience = experience
      model = try await modelLoader.loadModel(for: experience)
      recordView(of: experience)
    } catch DataError.notFound {
      errorMessage = String(localized: "There's no AR experience for this place yet.")
    } catch {
      errorMessage = error.localizedDescription
    }

    isLoading = false
  }

  /// Unlocks "AR Explorer" on the server. Best effort: a failure never interrupts the experience.
  private func recordView(of experience: ARExperience) {
    let service = experienceService
    Task { _ = try? await service.recordView(experienceId: experience.id) }
  }

  // MARK: - Actions
  func resetPlacement() {
    resetToken += 1
    placementState = .readyToPlace
  }

  func sessionFailed() {
    errorMessage = String(localized: "The camera couldn't start. Make sure Dalil has camera access in Settings.")
  }
}
