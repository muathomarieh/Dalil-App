//
//  ProfileScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 29/01/2026.
//

import SwiftUI

struct ProfileScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @State private var viewModel: ProfileViewModel

  // MARK: - Init
  init(viewModel: ProfileViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    ZStack {
      LinearGradient.backgroundGradient.ignoresSafeArea()

      if let user = appViewModel.user {
        profile(for: user)
      } else {
        SignInPromptView()
      }
    }
    .safeAreaInset(edge: .top) {
      topBar
    }
    .toolbar(.hidden, for: .navigationBar)
    .task(id: appViewModel.user?.id) {
      guard appViewModel.isAuthenticated else { return }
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
          requiredXP: viewModel.requiredXP(after: user.stats.level),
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
      if appViewModel.isAuthenticated {
        if appViewModel.isEditingProfile {
          barButton("checkmark", label: "Save profile") {
            Task { await appViewModel.updateProfile() }
          }
          .disabled(appViewModel.isLoading)
          barButton("xmark", label: "Cancel editing", action: appViewModel.cancelEditing)
        } else {
          barButton("pencil", label: "Edit profile", action: appViewModel.startEditing)
        }
      }
      Spacer()
      barButton("gearshape.fill", label: "Settings") {
        appViewModel.router.push(.settings)
      }
    }
    .padding(.horizontal, Spacing.md)
    .padding(.top, Spacing.xs)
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
