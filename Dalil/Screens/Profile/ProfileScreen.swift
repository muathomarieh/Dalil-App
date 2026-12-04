//
//  ProfileScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 29/01/2026.
//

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
        ProfileImage(imageUrl: user.avatarURL, level: user.stats.level, diameter: 130)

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

  private func barButton(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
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
