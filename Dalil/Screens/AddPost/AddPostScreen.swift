//
//  AddPostScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 18/02/2026.
//

import SwiftUI
import PhotosUI

struct AddPostScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appVM
  @Environment(\.dismiss) private var dismiss
  @FocusState private var focusedField: Field?
  @State private var viewModel: AddPostViewModel

  @State private var pickerItems: [PhotosPickerItem] = []
  /// Decoded previews, index-aligned with `viewModel.images`.
  @State private var thumbnails: [UIImage] = []
  @State private var locationDraft = ""
  @State private var isLocationAlertPresented = false
  @State private var isDiscardDialogPresented = false

  private enum Field {
    case title, body
  }

  // MARK: - Init
  init(viewModel: AddPostViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    @Bindable var viewModel = viewModel

    VStack(spacing: 0) {
      topBar

      Divider()

      ScrollView {
        HStack(alignment: .top, spacing: Spacing.sm) {
          ProfileImage(imageUrl: appVM.user?.avatarURL, diameter: Layout.minTapTarget)
            .accessibilityHidden(true)

          VStack(alignment: .leading, spacing: 10) {
            authorHeader
            composer

            if !viewModel.hashtags.isEmpty {
              HashtagsRow(hashtags: viewModel.hashtags)
            }

            if !thumbnails.isEmpty {
              imagesGrid
            }

            if !viewModel.location.isEmpty {
              locationChip
            }
          }
        }
        .padding(Spacing.md)
      }
      .scrollDismissesKeyboard(.interactively)
    }
    .background(Color.appBackground.ignoresSafeArea())
    .toolbar(.hidden, for: .navigationBar)
    .safeAreaInset(edge: .bottom) {
      bottomToolbar
    }
    .disabled(viewModel.isSubmitting)
    .interactiveDismissDisabled(viewModel.hasDraft)
    .onAppear {
      focusedField = .body
    }
    .onChange(of: pickerItems) { _, items in
      guard !items.isEmpty else { return }
      Task { await addPhotos(from: items) }
    }
    .alert("Add Location", isPresented: $isLocationAlertPresented) {
      TextField("Where are you?", text: $locationDraft)
      Button("Cancel", role: .cancel) {}
      Button("Add") {
        withAnimation {
          viewModel.location = locationDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        }
      }
    }
    .alert("Couldn't Post", isPresented: Binding(
      get: { viewModel.errorMessage != nil },
      set: { if !$0 { viewModel.errorMessage = nil } }
    )) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(viewModel.errorMessage ?? "")
    }
    .confirmationDialog("Discard this post?", isPresented: $isDiscardDialogPresented, titleVisibility: .visible) {
      Button("Discard", role: .destructive) { dismiss() }
      Button("Keep Editing", role: .cancel) {}
    }
  }

  // MARK: - Top Bar
  private var topBar: some View {
    HStack {
      Button("Cancel") {
        if viewModel.hasDraft {
          isDiscardDialogPresented = true
        } else {
          dismiss()
        }
      }
      .foregroundStyle(Color.primary)
      .frame(minHeight: Layout.minTapTarget)

      Spacer()

      Text("New Post")
        .font(.headline)
        .accessibilityAddTraits(.isHeader)

      Spacer()

      Button {
        Task {
          if await viewModel.submit() { dismiss() }
        }
      } label: {
        Group {
          if viewModel.isSubmitting {
            ProgressView().tint(.white)
          } else {
            Text("Post")
          }
        }
        .font(.subheadline.bold())
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.vertical, Spacing.xs)
        .background(LinearGradient.coral)
        .clipShape(Capsule())
        .opacity(viewModel.canPost || viewModel.isSubmitting ? 1 : 0.4)
        .frame(minHeight: Layout.minTapTarget)
      }
      .disabled(!viewModel.canPost)
      .accessibilityLabel(viewModel.isSubmitting ? "Posting" : "Post")
    }
    .padding(.horizontal, Spacing.md)
    .padding(.vertical, Spacing.xxs)
  }

  // MARK: - Author Header
  private var authorHeader: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(appVM.user?.displayName ?? "Traveler")
        .font(.subheadline.bold())

      /// Category selector, like Facebook's "Public" chip
      Menu {
        Picker("Category", selection: $viewModel.category) {
          ForEach(CommunityCategories.allCases) { category in
            Label(category.rawValue.capitalized, systemImage: category.icon)
              .tag(category)
          }
        }
      } label: {
        HStack(spacing: Spacing.xxs) {
          Image(systemName: viewModel.category.icon)
          Text(viewModel.category.rawValue.capitalized)
          Image(systemName: "chevron.down")
            .font(.caption2.bold())
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Color.accentBrand)
        .padding(.horizontal, 10)
        .padding(.vertical, Spacing.xxs)
        .overlay(Capsule().stroke(Color.accentBrand.opacity(0.6), lineWidth: 1))
      }
      .accessibilityLabel("Category")
      .accessibilityValue(viewModel.category.rawValue.capitalized)
    }
  }

  // MARK: - Composer
  private var composer: some View {
    VStack(alignment: .leading, spacing: 6) {
      TextField("Title (optional)", text: $viewModel.title)
        .font(.headline)
        .focused($focusedField, equals: .title)
        .submitLabel(.next)
        .onSubmit { focusedField = .body }

      TextField("Share your travel moment...", text: $viewModel.text, axis: .vertical)
        .font(.body)
        .lineLimit(3...)
        .focused($focusedField, equals: .body)
    }
  }

  // MARK: - Images
  private var imagesGrid: some View {
    let isSingle = thumbnails.count == 1
    let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: isSingle ? 1 : 2)

    return LazyVGrid(columns: columns, spacing: 6) {
      ForEach(Array(thumbnails.enumerated()), id: \.offset) { index, image in
        Color.clear
          .frame(height: isSingle ? 260 : 150)
          .overlay {
            Image(uiImage: image)
              .resizable()
              .scaledToFill()
          }
          .clipShape(RoundedRectangle(cornerRadius: 14))
          .overlay(alignment: .topTrailing) {
            Button {
              removeImage(at: index)
            } label: {
              Image(systemName: "xmark")
                .font(.caption.bold())
                .foregroundStyle(.white)
                .padding(6)
                .background(.black.opacity(0.6), in: Circle())
                .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
                .contentShape(.rect)
            }
            .accessibilityLabel("Remove photo \(index + 1)")
          }
          .accessibilityElement(children: .contain)
          .accessibilityLabel("Photo \(index + 1)")
      }
    }
  }

  // MARK: - Location
  private var locationChip: some View {
    HStack(spacing: 6) {
      Image(systemName: "mappin.and.ellipse")
      Text(viewModel.location)
        .lineLimit(1)
      Button {
        withAnimation { viewModel.location = "" }
      } label: {
        Image(systemName: "xmark.circle.fill")
      }
      .accessibilityLabel("Remove location")
    }
    .font(.caption)
    .foregroundStyle(.secondary)
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .background(Color.subtleFill, in: Capsule())
  }

  // MARK: - Bottom Toolbar
  private var bottomToolbar: some View {
    VStack(spacing: 0) {
      Divider()

      HStack(spacing: Spacing.xs) {
        PhotosPicker(
          selection: $pickerItems,
          maxSelectionCount: max(viewModel.remainingImageSlots, 1),
          matching: .images
        ) {
          toolbarIcon("photo.on.rectangle")
        }
        .disabled(viewModel.remainingImageSlots == 0)
        .accessibilityLabel("Add photos")

        Button {
          locationDraft = viewModel.location
          isLocationAlertPresented = true
        } label: {
          toolbarIcon("mappin.and.ellipse")
        }
        .accessibilityLabel("Add location")

        Button {
          viewModel.insertHashtag()
          focusedField = .body
        } label: {
          toolbarIcon("number")
        }
        .accessibilityLabel("Add hashtag")

        Spacer()

        characterCounter
      }
      .foregroundStyle(Color.accentBrand)
      .padding(.horizontal, Spacing.xs)
      .padding(.vertical, Spacing.xxs)
    }
    .background(Color.appBackground)
  }

  private func toolbarIcon(_ name: String) -> some View {
    Image(systemName: name)
      .font(.title3)
      .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
  }

  private var characterCounter: some View {
    let remaining = viewModel.remainingCharacters
    let progress = min(Double(viewModel.text.count) / Double(viewModel.maxCharacters), 1)
    let ringColor: Color = remaining < 0 ? .red : (remaining <= 20 ? .orange : .accentBrand)

    return ZStack {
      Circle()
        .stroke(Color.subtleFill, lineWidth: 2.5)
      Circle()
        .trim(from: 0, to: progress)
        .stroke(ringColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        .rotationEffect(.degrees(-90))

      if remaining <= 20 {
        Text("\(remaining)")
          .font(.caption2.weight(.semibold))
          .minimumScaleFactor(0.6)
          .foregroundStyle(ringColor)
      }
    }
    .frame(width: 28, height: 28)
    .padding(.trailing, Spacing.xs)
    .animation(.easeInOut(duration: 0.15), value: viewModel.text.count)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Characters remaining")
    .accessibilityValue("\(remaining)")
  }

  // MARK: - Actions
  private func removeImage(at index: Int) {
    withAnimation {
      viewModel.removeImage(at: index)
      if thumbnails.indices.contains(index) {
        thumbnails.remove(at: index)
      }
    }
  }

  /// Loads picked photos, downsizes them to JPEG and hands them to the ViewModel.
  private func addPhotos(from items: [PhotosPickerItem]) async {
    var uploads: [ImageUpload] = []
    var previews: [UIImage] = []
    for item in items {
      guard let data = try? await item.loadTransferable(type: Data.self),
            let encoded = await ImageEncoder.jpegUpload(from: data) else { continue }
      uploads.append(encoded.upload)
      previews.append(encoded.preview)
    }
    pickerItems = []

    let before = viewModel.images.count
    viewModel.addImages(uploads)
    let added = viewModel.images.count - before
    withAnimation {
      thumbnails.append(contentsOf: previews.prefix(added))
    }
  }
}

// MARK: - Image Encoding
/// Downscales photos so uploads stay well under the 10 MB limit.
/// Runs off the main actor: resizing a 48 MP photo would otherwise stall the UI.
private nonisolated enum ImageEncoder {
  static let maxDimension: CGFloat = 2048

  @concurrent
  static func jpegUpload(from data: Data) async -> (upload: ImageUpload, preview: UIImage)? {
    guard let image = UIImage(data: data) else { return nil }
    let longest = max(image.size.width, image.size.height)
    let scale = min(1, maxDimension / max(longest, 1))
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat.default()
    format.scale = 1
    let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      image.draw(in: CGRect(origin: .zero, size: size))
    }
    guard let data = resized.jpegData(compressionQuality: 0.8) else { return nil }
    return (ImageUpload(data: data, contentType: .jpeg), resized)
  }
}

// MARK: - Previews
#Preview {
  AddPostScreen(viewModel: PreviewContainer.make().makeAddPostViewModel())
    .previewEnvironment()
    .preferredColorScheme(.dark)
}
