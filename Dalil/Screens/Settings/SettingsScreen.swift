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
  @State private var isLogoutConfirmationPresented = false
  @State private var isDeleteConfirmationPresented = false
  /// Title of a feature that isn't built yet; shows a "Coming soon" alert while set.
  @State private var comingSoonFeature: String?

  @Environment(\.openURL) private var openURL

  /// The language the app's UI runs in, named in that language ("English", "العربية").
  private var appLanguageName: String {
    let code = Bundle.main.preferredLocalizations.first ?? "en"
    let locale = Locale(identifier: code)
    return locale.localizedString(forLanguageCode: code)?.localizedCapitalized ?? code
  }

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
        preferencesSection
        supportSection
        accountSection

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
    .alert(comingSoonFeature ?? "", isPresented: Binding(
      get: { comingSoonFeature != nil },
      set: { if !$0 { comingSoonFeature = nil } }
    )) {
      Button("OK", role: .cancel) {}
    } message: {
      Text("Coming soon.")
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
        // iOS owns the per-app language (Settings → Dalil → Language); changing it relaunches the app.
        Button {
          if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        } label: {
          SettingRow(icon: "globe", title: "Language", showsChevron: true) {
            Text(appLanguageName)
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Settings to change the app language")
        Divider().padding(.leading, 70)
        ToggleRow(icon: "moon.fill", title: "Dark Mode", isOn: $appViewModel.isDarkModeEnabled)
      }
      .glassMorphism()
    }
  }

  // TODO: Wire the concierge phone line once support is set up.
  private var supportSection: some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      SectionHeader(title: "Support & Feedback")
      VStack(spacing: 0) {
        Button {
          appViewModel.router.push(.bugReport)
        } label: {
          SettingRow(icon: "ladybug.fill", title: "Report a Bug", showsChevron: true)
        }
        Divider().padding(.leading, 70)
        Button {
          appViewModel.router.push(.photoCredits)
        } label: {
          SettingRow(icon: "photo.on.rectangle.angled", title: "Photo Credits", showsChevron: true)
        }
      }
      .buttonStyle(.plain)
      .glassMorphism()

      Button {
        comingSoonFeature = String(localized: "Concierge Help Call")
      } label: {
        Label("Concierge Help Call", systemImage: "phone.fill")
      }
      .buttonStyle(RoundedGradientButtonStyle())
      .padding(.top, Spacing.xs)
    }
  }

  private var accountSection: some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      SectionHeader(title: "Account")
      VStack(spacing: 0) {
        Button {
          comingSoonFeature = String(localized: "Security & Privacy")
        } label: {
          SettingRow(icon: "lock.shield.fill", title: "Security & Privacy", showsChevron: true)
        }
        Divider().padding(.leading, 70)
        // Each dialog sits on its own row: on iOS 26 it appears as a popover pointing at that row.
        Button {
          isLogoutConfirmationPresented = true
        } label: {
          SettingRow(icon: "rectangle.portrait.and.arrow.right", title: "Log Out", textColor: .red)
        }
        .confirmationDialog("Log out of Dalil?", isPresented: $isLogoutConfirmationPresented, titleVisibility: .visible) {
          Button("Log Out", role: .destructive) {
            appViewModel.signOut()
          }
        }
        Divider().padding(.leading, 70)
        Button {
          isDeleteConfirmationPresented = true
        } label: {
          SettingRow(icon: "trash", title: "Delete Account", textColor: .red, accent: .red)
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
