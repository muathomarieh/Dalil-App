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

  @State private var selectedItems: [PhotosPickerItem] = []
  @State private var selectedImages: [UIImage] = []
  @State private var postTitle: String = ""
  @State private var postText: String = ""
  @State private var location: String = ""
  @State private var locationDraft: String = ""
  @State private var category: CommunityCategories = .personal
  @State private var isLocationAlertPresented: Bool = false
  @State private var isDiscardDialogPresented: Bool = false

  private let maxCharacters = 500
  private let maxImages = 4

  private enum Field {
    case title, body
  }

  private var trimmedText: String {
    postText.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var canPost: Bool {
    (!trimmedText.isEmpty || !selectedImages.isEmpty) && postText.count <= maxCharacters
  }

  private var hasDraft: Bool {
    !postTitle.isEmpty || !postText.isEmpty || !selectedImages.isEmpty || !location.isEmpty
  }

  /// Hashtags parsed from the post text, e.g. "#Petra" -> "Petra"
  private var hashtags: [String] {
    let words = postText.split(whereSeparator: { $0.isWhitespace })
    var seen = Set<String>()
    return words.compactMap { word -> String? in
      guard word.hasPrefix("#") else { return nil }
      let tag = word.dropFirst().filter { $0.isLetter || $0.isNumber || $0 == "_" }
      guard !tag.isEmpty, seen.insert(tag.lowercased()).inserted else { return nil }
      return String(tag)
    }
  }

  // MARK: - Body
  var body: some View {

    ZStack {
      Color.darkSlate.ignoresSafeArea()

      VStack(spacing: 0) {
        topBar

        Divider()

        ScrollView {
          HStack(alignment: .top, spacing: 12) {
            ProfileImage(
              imageUrl: appVM.user?.avatarURL,
              level: nil,
              diameter: 44
            )

            VStack(alignment: .leading, spacing: 10) {
              authorHeader
              composer

              if !hashtags.isEmpty {
                hashtagsRow
              }

              if !selectedImages.isEmpty {
                imagesGrid
              }

              if !location.isEmpty {
                locationChip
              }
            }
          }
          .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
      }
    }
    .toolbar(.hidden, for: .navigationBar)
    .safeAreaInset(edge: .bottom) {
      bottomToolbar
    }
    .onAppear {
      focusedField = .body
    }
    .onChange(of: selectedItems) { _, newItems in
      Task {
        var images: [UIImage] = []
        for item in newItems {
          if let data = try? await item.loadTransferable(type: Data.self),
             let image = UIImage(data: data) {
            images.append(image)
          }
        }
        withAnimation {
          selectedImages = images
        }
      }
    }
    .alert("Add Location", isPresented: $isLocationAlertPresented) {
      TextField("Where are you?", text: $locationDraft)
      Button("Cancel", role: .cancel) {}
      Button("Add") {
        withAnimation {
          location = locationDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        }
      }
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
        if hasDraft {
          isDiscardDialogPresented = true
        } else {
          dismiss()
        }
      }
      .foregroundStyle(Color.primary)

      Spacer()

      Text("New Post")
        .font(.headline)

      Spacer()

      Button {
        submitPost()
      } label: {
        Text("Post")
          .font(.subheadline.bold())
          .foregroundStyle(.white)
          .padding(.horizontal, 18)
          .padding(.vertical, 8)
          .background(LinearGradient.coral)
          .clipShape(Capsule())
          .opacity(canPost ? 1 : 0.4)
      }
      .disabled(!canPost)
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
  }

  // MARK: - Author Header
  private var authorHeader: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(appVM.user?.displayName ?? "Anonymous")
        .font(.subheadline.bold())

      /// Audience / category selector, like Facebook's "Public" chip
      Menu {
        Picker("Category", selection: $category) {
          ForEach(CommunityCategories.allCases) { category in
            Label(category.rawValue.capitalized, systemImage: category.icon)
              .tag(category)
          }
        }
      } label: {
        HStack(spacing: 4) {
          Image(systemName: category.icon)
          Text(category.rawValue.capitalized)
          Image(systemName: "chevron.down")
            .font(.caption2.bold())
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Color.orangePrime)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .overlay(
          Capsule()
            .stroke(Color.orangePrime.opacity(0.6), lineWidth: 1)
        )
      }
    }
  }

  // MARK: - Composer
  private var composer: some View {
    VStack(alignment: .leading, spacing: 6) {
      TextField("Title (optional)", text: $postTitle)
        .font(.headline)
        .focused($focusedField, equals: .title)
        .submitLabel(.next)
        .onSubmit { focusedField = .body }

      TextField("Share your travel moment...", text: $postText, axis: .vertical)
        .font(.body)
        .lineLimit(3...)
        .focused($focusedField, equals: .body)
    }
  }

  // MARK: - Hashtags
  private var hashtagsRow: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack {
        ForEach(hashtags, id: \.self) { tag in
          Text("#\(tag)")
            .font(.caption2)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.orange.opacity(0.15))
            .foregroundColor(.orange)
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
      }
    }
  }

  // MARK: - Images
  private var imagesGrid: some View {
    let columns = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]
    let height: CGFloat = selectedImages.count == 1 ? 260 : 150

    return LazyVGrid(columns: selectedImages.count == 1 ? [GridItem(.flexible())] : columns, spacing: 6) {
      ForEach(Array(selectedImages.enumerated()), id: \.offset) { index, image in
        Color.clear
          .frame(height: height)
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
                .background(.black.opacity(0.6))
                .clipShape(Circle())
            }
            .padding(6)
          }
      }
    }
  }

  // MARK: - Location
  private var locationChip: some View {
    HStack(spacing: 6) {
      Image(systemName: "mappin.and.ellipse")
      Text(location)
        .lineLimit(1)
      Button {
        withAnimation { location = "" }
      } label: {
        Image(systemName: "xmark.circle.fill")
      }
    }
    .font(.caption)
    .foregroundStyle(.gray)
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .background(Color.primary.opacity(0.08))
    .clipShape(Capsule())
  }

  // MARK: - Bottom Toolbar
  private var bottomToolbar: some View {
    VStack(spacing: 0) {
      Divider()

      HStack(spacing: 22) {
        PhotosPicker(
          selection: $selectedItems,
          maxSelectionCount: maxImages,
          matching: .images
        ) {
          Image(systemName: "photo.on.rectangle")
        }

        Button {
          locationDraft = location
          isLocationAlertPresented = true
        } label: {
          Image(systemName: "mappin.and.ellipse")
        }

        Button {
          insertHashtag()
        } label: {
          Image(systemName: "number")
        }

        Spacer()

        characterCounter
      }
      .font(.title3)
      .foregroundStyle(Color.orangePrime)
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
    }
    .background(Color.darkSlate)
  }

  private var characterCounter: some View {
    let progress = min(Double(postText.count) / Double(maxCharacters), 1)
    let remaining = maxCharacters - postText.count
    let ringColor: Color = remaining < 0 ? .red : (remaining <= 20 ? .orange : .orangePrime)

    return ZStack {
      Circle()
        .stroke(Color.gray.opacity(0.3), lineWidth: 2.5)
      Circle()
        .trim(from: 0, to: progress)
        .stroke(ringColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        .rotationEffect(.degrees(-90))

      if remaining <= 20 {
        Text("\(remaining)")
          .font(.system(size: 10, weight: .semibold))
          .foregroundStyle(ringColor)
      }
    }
    .frame(width: 26, height: 26)
    .animation(.easeInOut(duration: 0.15), value: postText.count)
  }

  // MARK: - Actions
  private func insertHashtag() {
    if !postText.isEmpty && !(postText.last?.isWhitespace ?? true) {
      postText += " "
    }
    postText += "#"
    focusedField = .body
  }

  private func removeImage(at index: Int) {
    withAnimation {
      selectedImages.remove(at: index)
      if selectedItems.indices.contains(index) {
        selectedItems.remove(at: index)
      }
    }
  }

  private func submitPost() {
    // TODO: - Upload images and create the post via PostService once the backend is ready
    dismiss()
  }
}

// MARK: - Previews
#Preview {
  AddPostScreen()
    .environment(DependencyContainer.shared.makeAppViewModel())
    .preferredColorScheme(.dark)
}
