//
//  PhotoChallengeScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import PhotosUI
import SwiftUI

/// Take or pick a photo; the on-device model says whether it shows this place. Presented as a sheet.
struct PhotoChallengeScreen: View {

  // MARK: - Private Properties
  @Environment(AppContainer.self) private var container
  @Environment(\.dismiss) private var dismiss
  @State private var viewModel: PhotoChallengeViewModel
  @State private var preview: UIImage?
  @State private var pickerItem: PhotosPickerItem?
  @State private var isCameraPresented = false
  @State private var shareViewModel: AddPostViewModel?
  @State private var isSharePresented = false

  // MARK: - Init
  init(viewModel: PhotoChallengeViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: Spacing.lg) {
          header
          photoFrame
          resultCard
          actions
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.vertical, Spacing.md)
      }
      .background(Color.appBackground.ignoresSafeArea())
      .navigationTitle("Photo Challenge")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close", systemImage: "xmark") { dismiss() }
        }
      }
    }
    .onChange(of: pickerItem) { _, item in
      guard let item else { return }
      Task { await loadPicked(item) }
    }
    .fullScreenCover(isPresented: $isCameraPresented) {
      CameraPicker { image in
        Task { await submit(await ImageEncoder.jpegUpload(from: image)) }
      }
      .ignoresSafeArea()
    }
    .sheet(isPresented: $isSharePresented) {
      if let shareViewModel {
        AddPostScreen(viewModel: shareViewModel, thumbnails: preview.map { [$0] } ?? [])
      }
    }
  }

  // MARK: - Header
  private var header: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      Text(viewModel.place.name)
        .font(.screenTitle)
        .accessibilityAddTraits(.isHeader)
      if viewModel.isRecognitionAvailable {
        Text("Take a photo of \(viewModel.place.name), or pick one from your library. Dalil checks it right on your phone.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
      } else {
        Text("Capture the beauty of this place and share it with the community!")
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
    }
  }

  // MARK: - Photo
  private var photoFrame: some View {
    Color.subtleFill
      .frame(height: 280)
      .overlay {
        if let preview {
          Image(uiImage: preview)
            .resizable()
            .scaledToFill()
        } else {
          VStack(spacing: Spacing.xs) {
            Image(systemName: "camera.viewfinder")
              .font(.system(size: 44))
            Text("No photo yet")
              .font(.subheadline)
          }
          .foregroundStyle(.secondary)
        }
      }
      .overlay {
        if viewModel.isRecognizing {
          ZStack {
            Color.black.opacity(0.35)
            ProgressView("Checking your photo…")
              .tint(.white)
              .foregroundStyle(.white)
          }
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: Radius.lg))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(preview == nil ? Text("No photo yet") : Text("Your photo"))
  }

  // MARK: - Result
  @ViewBuilder
  private var resultCard: some View {
    switch viewModel.phase {
    case .ready, .recognizing:
      EmptyView()
    case .matched(let confidence):
      ResultCard(
        icon: "checkmark.seal.fill", tint: .green,
        title: Text("This is \(viewModel.place.name)!"),
        message: Text("Challenge complete. Confidence \(confidence, format: .percent.precision(.fractionLength(0))).")
      )
    case .mismatch:
      ResultCard(
        icon: "xmark.circle.fill", tint: .orange,
        title: Text("This doesn't look like \(viewModel.place.name)"),
        message: Text("Make sure the place is in the frame and try again.")
      )
    case .unsure:
      ResultCard(
        icon: "questionmark.circle.fill", tint: .yellow,
        title: Text("Not sure"),
        message: Text("Try another angle, with more of \(viewModel.place.name) in the photo.")
      )
    case .failed(let message):
      ResultCard(
        icon: "exclamationmark.triangle.fill", tint: .red,
        title: Text("Something went wrong"),
        message: Text(message)
      )
    }
  }

  // MARK: - Actions
  private var actions: some View {
    VStack(spacing: Spacing.sm) {
      if viewModel.canShare {
        Button {
          let addPost = container.makeAddPostViewModel()
          viewModel.prepareShare(addPost)
          shareViewModel = addPost
          isSharePresented = true
        } label: {
          Label("Share to Community", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(RoundedGradientButtonStyle())
      }

      HStack(spacing: Spacing.sm) {
        if CameraPicker.isAvailable {
          Button {
            isCameraPresented = true
          } label: {
            Label(viewModel.photo == nil ? "Take Photo" : "Retake", systemImage: "camera")
              .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget)
          }
          .buttonStyle(.bordered)
        }

        PhotosPicker(selection: $pickerItem, matching: .images) {
          Label("Choose Photo", systemImage: "photo.on.rectangle")
            .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget)
        }
        .buttonStyle(.bordered)
      }
      .tint(Color.accentBrand)
      .disabled(viewModel.isRecognizing)
    }
  }

  // MARK: - Helpers
  private func loadPicked(_ item: PhotosPickerItem) async {
    pickerItem = nil
    guard let data = try? await item.loadTransferable(type: Data.self) else {
      await submit(nil)
      return
    }
    await submit(await ImageEncoder.jpegUpload(from: data))
  }

  private func submit(_ encoded: (upload: ImageUpload, preview: UIImage)?) async {
    guard let encoded else {
      viewModel.reset()
      preview = nil
      return
    }
    withAnimation { preview = encoded.preview }
    await viewModel.submit(encoded.upload)
  }
}

// MARK: - Result Card
private struct ResultCard: View {
  let icon: String
  let tint: Color
  let title: Text
  let message: Text

  var body: some View {
    HStack(alignment: .top, spacing: Spacing.sm) {
      Image(systemName: icon)
        .font(.title2)
        .foregroundStyle(tint)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        title
          .font(.cardTitle)
        message
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
      Spacer(minLength: 0)
    }
    .padding(Spacing.md)
    .glassMorphism(cornerRadius: Radius.md)
    .accessibilityElement(children: .combine)
  }
}

// MARK: - Previews
#Preview {
  Text("Details")
    .sheet(isPresented: .constant(true)) {
      PhotoChallengeScreen(viewModel: PhotoChallengeViewModel(
        place: SampleData.places[0],
        recognitionService: PreviewLandmarkRecognitionService()
      ))
    }
    .previewEnvironment()
}
