//
//  SettingsScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 10/02/2026.
//

import SwiftUI

struct SettingsScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @Environment(\.requestSignIn) private var requestSignIn
  @State private var isLogoutConfirmationPresented = false
  @State private var isDeleteConfirmationPresented = false

  /// Language codes stored in `UserSettings.language`, with their display names.
  private let languages = [("en", "English"), ("ar", "العربية")]

  private var appVersion: String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
    let build = info?["CFBundleVersion"] as? String ?? "1"
    return "\(version) (\(build))"
  }

  // MARK: - Body
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.xl) {
        if appViewModel.isAuthenticated {
          preferencesSection
          accountSection
        } else {
          SignInPromptView(message: "Sign in to sync your language and theme across devices.")
        }

        VStack(spacing: Spacing.xxs) {
          Text("Dalil \(appVersion)")
          Text("Crafted for the Cultural Heritage Society")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.lg)
      }
      .padding(Spacing.screen)
    }
    .background(Color.appBackground.ignoresSafeArea())
    .navigationTitle("Settings")
    .navigationBarTitleDisplayMode(.inline)
    .disabled(appViewModel.isLoading)
    .confirmationDialog("Log out of Dalil?", isPresented: $isLogoutConfirmationPresented, titleVisibility: .visible) {
      Button("Log Out", role: .destructive) {
        appViewModel.signOut()
      }
    }
    .confirmationDialog(
      "Delete your account?",
      isPresented: $isDeleteConfirmationPresented,
      titleVisibility: .visible
    ) {
      Button("Delete Account", role: .destructive) {
        Task { await appViewModel.deleteAccount() }
      }
    } message: {
      Text("Your profile, posts and achievements are removed permanently. This can't be undone.")
    }
    .alert("Something Went Wrong", isPresented: Binding(
      get: { appViewModel.errorMessage != nil },
      set: { if !$0 { appViewModel.errorMessage = nil } }
    )) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(appViewModel.errorMessage ?? "")
    }
  }

  // MARK: - Sections
  private var preferencesSection: some View {
    @Bindable var appViewModel = appViewModel

    return VStack(alignment: .leading, spacing: Spacing.sm) {
      SectionHeader(title: "App Preferences")
      VStack(spacing: 0) {
        SettingRow(icon: "globe", title: "Language") {
          Picker("Language", selection: Binding(
            get: { appViewModel.selectedLanguage },
            set: { appViewModel.updateLanguage($0) }
          )) {
            ForEach(languages, id: \.0) { code, name in
              Text(name).tag(code)
            }
          }
          .pickerStyle(.menu)
          .tint(Color.accentBrand)
          .labelsHidden()
        }
        Divider().padding(.leading, 70)
        ToggleRow(icon: "moon.fill", title: "Dark Mode", isOn: $appViewModel.isDarkModeEnabled)
      }
      .glassMorphism()
    }
  }

  private var accountSection: some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      SectionHeader(title: "Account")
      VStack(spacing: 0) {
        Button {
          appViewModel.router.push(.profile)
        } label: {
          SettingRow(icon: "person.fill", title: "Personal Information", showsChevron: true)
        }
        Divider().padding(.leading, 70)
        Button {
          isLogoutConfirmationPresented = true
        } label: {
          SettingRow(icon: "rectangle.portrait.and.arrow.right", title: "Log Out", textColor: .red)
        }
        Divider().padding(.leading, 70)
        Button {
          isDeleteConfirmationPresented = true
        } label: {
          SettingRow(icon: "trash", title: "Delete Account", textColor: .red, accent: .red)
        }
      }
      .buttonStyle(.plain)
      .glassMorphism()
    }
  }
}

// MARK: - Previews
#Preview("Settings Screen - Dark Mode") {
  NavigationStack {
    SettingsScreen()
  }
  .previewEnvironment()
  .preferredColorScheme(.dark)
}

#Preview("Settings Screen - Light Mode") {
  NavigationStack {
    SettingsScreen()
  }
  .previewEnvironment()
  .preferredColorScheme(.light)
}
