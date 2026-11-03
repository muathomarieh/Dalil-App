//
//  ModelPreviewView.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import SwiftUI
import RealityKit

/// Non-AR 3D viewer used on devices (and the Simulator) without world tracking.
struct ModelPreviewView: View {

  // MARK: - Properties
  let model: ModelEntity

  // MARK: - Body
  var body: some View {
    RealityView { content in
      content.add(model)
    }
    .realityViewCameraControls(.orbit)
    .background(LinearGradient.backgroundGradient)
  }
}

// MARK: - Preview
#Preview {
  ModelPreviewView(model: ModelEntity())
}
