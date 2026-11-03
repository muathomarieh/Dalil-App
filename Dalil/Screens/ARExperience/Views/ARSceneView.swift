//
//  ARSceneView.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import SwiftUI
import ARKit
import RealityKit

struct ARSceneView: UIViewRepresentable {

  // MARK: - Properties
  let model: ModelEntity
  let resetToken: Int
  @Binding var placementState: ARPlacementState
  var onSessionFailed: () -> Void

  // MARK: - UIViewRepresentable
  func makeCoordinator() -> Coordinator {
    Coordinator(model: model)
  }

  func makeUIView(context: Context) -> ARView {
    let arView = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
    context.coordinator.attach(to: arView)
    context.coordinator.update(from: self)
    return arView
  }

  func updateUIView(_ arView: ARView, context: Context) {
    context.coordinator.update(from: self)
  }

  static func dismantleUIView(_ arView: ARView, coordinator: Coordinator) {
    arView.session.pause()
  }

  // MARK: - Coordinator
  final class Coordinator: NSObject, ARSessionDelegate, ARCoachingOverlayViewDelegate {

    private let model: ModelEntity
    private weak var arView: ARView?
    private var anchor: AnchorEntity?
    private var lastResetToken = 0
    private var parent: ARSceneView?

    init(model: ModelEntity) {
      self.model = model
    }

    // MARK: - Setup
    func attach(to arView: ARView) {
      self.arView = arView

      let configuration = ARWorldTrackingConfiguration()
      configuration.planeDetection = [.horizontal]
      configuration.environmentTexturing = .automatic
      if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
        /// LiDAR devices: real-world objects can hide the model
        configuration.sceneReconstruction = .mesh
        arView.environment.sceneUnderstanding.options.insert(.occlusion)
      }
      arView.session.delegate = self
      arView.session.run(configuration)

      let coachingOverlay = ARCoachingOverlayView()
      coachingOverlay.session = arView.session
      coachingOverlay.goal = .horizontalPlane
      coachingOverlay.activatesAutomatically = true
      coachingOverlay.delegate = self
      coachingOverlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      coachingOverlay.frame = arView.bounds
      arView.addSubview(coachingOverlay)

      arView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(handleTap(_:))))
    }

    func update(from parent: ARSceneView) {
      self.parent = parent
      if parent.resetToken != lastResetToken {
        lastResetToken = parent.resetToken
        removeModel()
      }
    }

    // MARK: - Placement
    @objc private func handleTap(_ recognizer: UITapGestureRecognizer) {
      guard let arView else { return }
      let point = recognizer.location(in: arView)

      /// Taps on the placed model belong to its gestures
      if anchor != nil, arView.entity(at: point) != nil { return }

      guard let result = arView.raycast(from: point, allowing: .estimatedPlane, alignment: .horizontal).first else { return }

      if let anchor {
        anchor.setTransformMatrix(result.worldTransform, relativeTo: nil)
      } else {
        let newAnchor = AnchorEntity(world: result.worldTransform)
        newAnchor.addChild(model)
        arView.scene.addAnchor(newAnchor)
        arView.installGestures([.translation, .rotation, .scale], for: model)
        anchor = newAnchor
      }
      setPlacementState(.placed)
    }

    private func removeModel() {
      guard let anchor else { return }
      model.removeFromParent()
      arView?.scene.removeAnchor(anchor)
      self.anchor = nil
    }

    private func setPlacementState(_ state: ARPlacementState) {
      guard parent?.placementState != state else { return }
      parent?.placementState = state
    }

    // MARK: - ARCoachingOverlayViewDelegate
    func coachingOverlayViewWillActivate(_ coachingOverlayView: ARCoachingOverlayView) {
      if anchor == nil { setPlacementState(.searchingSurface) }
    }

    func coachingOverlayViewDidDeactivate(_ coachingOverlayView: ARCoachingOverlayView) {
      if anchor == nil { setPlacementState(.readyToPlace) }
    }

    // MARK: - ARSessionDelegate
    nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
      Task { @MainActor in
        self.parent?.onSessionFailed()
      }
    }
  }
}
