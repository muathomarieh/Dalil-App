//
//  ProfileScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 29/01/2026.
//

import PhotosUI
import SwiftUI

/// The signed-in user's profile: the Profile tab, or pushed (e.g. from Community's avatar).
struct ProfileScreen: View {

  // MARK: - Properties
  /// Pushed onto the navigation stack: shows the navigation bar with the standard back button
  /// (and swipe-back) instead of the tab's own top bar.
  let isPushed: Bool

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @State private var viewModel: ProfileViewModel
  @State private var isPhotoSourcePresented = false
  @State private var isCameraPresented = false
  @State private var isLibraryPresented = false
  @State private var pickerItem: PhotosPickerItem?
  /// The photo being uploaded, shown right away; kept after success so the avatar doesn't flash.
  @State private var avatarPreview: UIImage?

  private let avatarDiameter: CGFloat = 130

  // MARK: - Init
  init(viewModel: ProfileViewModel, isPushed: Bool = false) {
    _viewModel = State(initialValue: viewModel)
    self.isPushed = isPushed
  }

  // MARK: - Body
  var body: some View {
    ZStack {
      LinearGradient.backgroundGradient.ignoresSafeArea()

      if let user = appViewModel.user {
        profile(for: user)
      }
    }
    .safeAreaInset(edge: .top) {
      if !isPushed {
        topBar
      }
    }
    .toolbar(isPushed ? .visible : .hidden, for: .navigationBar)
    .toolbar {
      ToolbarItemGroup(placement: .topBarTrailing) {
        if isPushed {
          navigationBarButtons
        }
      }
    }
    .navigationBarTitleDisplayMode(.inline)
    .task(id: appViewModel.user?.id) {
      await viewModel.load()
    }
    .photosPicker(isPresented: $isLibraryPresented, selection: $pickerItem, matching: .images)
    .onChange(of: pickerItem) { _, item in
      guard let item else { return }
      Task { await loadPicked(item) }
    }
    .fullScreenCover(isPresented: $isCameraPresented) {
      CameraPicker(allowsEditing: true) { image in
        Task { await upload(await ImageEncoder.squareJPEGUpload(from: image)) }
      }
      .ignoresSafeArea()
    }
    .alert("Couldn't Update Photo", isPresented: Binding(
      get: { appViewModel.avatarErrorMessage != nil },
      set: { if !$0 { appViewModel.avatarErrorMessage = nil } }
    )) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(appViewModel.avatarErrorMessage ?? "")
    }
    .alert("Couldn't Save", isPresented: Binding(
      get: { appViewModel.errorMessage != nil },
      set: { if !$0 { appViewModel.errorMessage = nil } }
    )) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(appViewModel.errorMessage ?? "")
    }
  }

  // MARK: - Profile
  private func profile(for user: UserModel) -> some View {
    @Bindable var appViewModel = appViewModel

    return ScrollView {
      VStack(spacing: 0) {
        avatar(for: user)

        if appViewModel.isEditingProfile {
          VStack(spacing: Spacing.md) {
            AppTextField(type: .name, placeholder: "Display Name", text: $appViewModel.editDisplayName)
            AppTextField(type: .name, placeholder: "Bio", lineLimit: 3, text: $appViewModel.editBio)
          }
          .padding(.horizontal, Spacing.md)
          .padding(.top, Spacing.xl)
        } else {
          Text(user.displayName)
            .font(.title.weight(.semibold))
            .foregroundStyle(Color.textPrimary)
            .padding(.top, Spacing.xl)

          if !user.bio.isEmpty {
            Text(user.bio)
              .font(.body)
              .italic()
              .foregroundStyle(Color.textSecondary)
              .multilineTextAlignment(.center)
              .padding(.horizontal, Spacing.xxl)
              .padding(.top, Spacing.xs)
          }
        }

        CollectedAchievementsCard(
          earned: viewModel.earnedAchievements,
          totalCount: viewModel.allAchievements.count,
          isLoading: viewModel.isLoading
        )
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.xxl)

        LevelProgressCard(
          stats: user.stats,
          requiredXP: user.stats.nextLevelXP,
          progress: viewModel.progress(for: user.stats)
        )
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.md)
      }
      .padding(.bottom, Spacing.lg)
    }
    .scrollIndicators(.hidden)
    .refreshable {
      await viewModel.load()
    }
  }

  // MARK: - Avatar
  /// Tap to change the photo: camera or library when there is a camera, otherwise the library.
  private func avatar(for user: UserModel) -> some View {
    Button {
      if CameraPicker.isAvailable {
        isPhotoSourcePresented = true
      } else {
        isLibraryPresented = true
      }
    } label: {
      ProfileImage(imageUrl: user.avatarURL, level: user.stats.level, diameter: avatarDiameter, localImage: avatarPreview)
        .overlay {
          if appViewModel.isUploadingAvatar {
            Circle()
              .fill(.black.opacity(0.35))
              .frame(width: avatarDiameter, height: avatarDiameter)
              .overlay { ProgressView().tint(.white).controlSize(.large) }
          }
        }
        .overlay(alignment: .topTrailing) {
          Image(systemName: "camera.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: 36, height: 36)
            .background(Circle().fill(LinearGradient.coral))
            .overlay(Circle().stroke(Color.appBackground, lineWidth: 2))
            .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
        }
    }
    .buttonStyle(.plain)
    .disabled(appViewModel.isUploadingAvatar)
    // Attached here so the popover points at the photo.
    .confirmationDialog("Profile Photo", isPresented: $isPhotoSourcePresented, titleVisibility: .visible) {
      Button("Take Photo") { isCameraPresented = true }
      Button("Choose from Library") { isLibraryPresented = true }
      Button("Cancel", role: .cancel) {}
    }
    .accessibilityLabel(appViewModel.isUploadingAvatar ? "Uploading profile photo" : "Change profile photo")
    .accessibilityValue("Level \(user.stats.level)")
  }

  // MARK: - Top Bar
  private var topBar: some View {
    HStack {
      if appViewModel.isEditingProfile {
        barButton("checkmark", label: "Save profile") {
          Task { await appViewModel.updateProfile() }
        }
        .disabled(appViewModel.isLoading)
        barButton("xmark", label: "Cancel editing", action: appViewModel.cancelEditing)
      } else {
        barButton("pencil", label: "Edit profile", action: appViewModel.startEditing)
      }
      Spacer()
      barButton("gearshape.fill", label: "Settings") {
        appViewModel.router.push(.settings)
      }
    }
    .padding(.horizontal, Spacing.md)
    .padding(.top, Spacing.xs)
  }

  /// The same actions as `topBar`, in the navigation bar when the screen is pushed.
  @ViewBuilder
  private var navigationBarButtons: some View {
    if appViewModel.isEditingProfile {
      Button("Cancel editing", systemImage: "xmark", action: appViewModel.cancelEditing)
      Button("Save profile", systemImage: "checkmark") {
        Task { await appViewModel.updateProfile() }
      }
      .disabled(appViewModel.isLoading)
    } else {
      Button("Edit profile", systemImage: "pencil", action: appViewModel.startEditing)
      Button("Settings", systemImage: "gearshape.fill") {
        appViewModel.router.push(.settings)
      }
    }
  }

  // MARK: - Photo
  private func loadPicked(_ item: PhotosPickerItem) async {
    pickerItem = nil
    guard let data = try? await item.loadTransferable(type: Data.self) else {
      appViewModel.avatarPhotoUnreadable()
      return
    }
    await upload(await ImageEncoder.squareJPEGUpload(from: data))
  }

  private func upload(_ encoded: (upload: ImageUpload, preview: UIImage)?) async {
    guard let encoded else {
      appViewModel.avatarPhotoUnreadable()
      return
    }
    let previous = avatarPreview
    avatarPreview = encoded.preview
    await appViewModel.updateAvatar(encoded.upload)
    if appViewModel.avatarErrorMessage != nil {
      avatarPreview = previous
    }
  }

  private func barButton(_ systemImage: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .font(.title2)
        .foregroundStyle(Color.textPrimary)
        .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
    }
    .accessibilityLabel(label)
  }
}

// MARK: - Preview
#Preview("Pushed") {
  NavigationStack {
    ProfileScreen(viewModel: PreviewContainer.make().makeProfileViewModel(), isPushed: true)
  }
  .previewEnvironment()
}

#Preview("Dark Mode") {
  ProfileScreen(viewModel: PreviewContainer.make().makeProfileViewModel())
    .preferredColorScheme(.dark)
    .previewEnvironment()
}

#Preview("Light Mode") {
  ProfileScreen(viewModel: PreviewContainer.make().makeProfileViewModel())
    .preferredColorScheme(.light)
    .previewEnvironment()
}
