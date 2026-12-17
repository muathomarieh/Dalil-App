//
//  ARExperienceScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import SwiftUI

struct ARExperienceScreen: View {

  // MARK: - Private Properties
  @State private var viewModel: ARExperienceViewModel
  @Environment(\.dismiss) private var dismiss

  // MARK: - Init
  init(viewModel: ARExperienceViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    @Bindable var viewModel = viewModel

    ZStack {
      Color.darkSlate.ignoresSafeArea()

      if let errorMessage = viewModel.errorMessage {
        ContentUnavailableView(
          "AR Unavailable",
          systemImage: "arkit",
          description: Text(errorMessage)
        )
      } else if let model = viewModel.model {
        Group {
          if viewModel.isARSupported {
            ARSceneView(
              model: model,
              resetToken: viewModel.resetToken,
              placementState: $viewModel.placementState,
              onSessionFailed: viewModel.sessionFailed
            )
          } else {
            ModelPreviewView(model: model)
          }
        }
        .ignoresSafeArea()
      } else {
        ProgressView("Preparing experience…")
          .tint(.orangePrime)
      }

      ARExperienceOverlay(
        title: viewModel.experience?.title ?? String(localized: "AR Experience"),
        subtitle: viewModel.experience?.subtitle ?? "",
        instruction: viewModel.errorMessage == nil ? viewModel.instructionText : nil,
        showsReset: viewModel.isARSupported && viewModel.placementState == .placed,
        onClose: { dismiss() },
        onReset: viewModel.resetPlacement
      )
    }
    .toolbar(.hidden, for: .navigationBar)
    // The camera view stays clear of the floating oryx.
    .hidesVoiceAgent()
    .task {
      await viewModel.load()
    }
  }
}

// MARK: - Previews
#Preview("AR Experience - Dark Mode") {
  ARExperienceScreen(viewModel: PreviewContainer.make().makeARExperienceViewModel(placeId: "petra"))
    .preferredColorScheme(.dark)
}

#Preview("AR Experience - Light Mode") {
  ARExperienceScreen(viewModel: PreviewContainer.make().makeARExperienceViewModel(placeId: "petra"))
    .preferredColorScheme(.light)
}
