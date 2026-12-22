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
  @Environment(VoiceAgentViewModel.self) private var voiceAgent
  @State private var isLogoutConfirmationPresented = false
  @State private var isDeleteConfirmationPresented = false
  /// Title of a feature that isn't built yet; shows a "Coming soon" alert while set.
  @State private var comingSoonFeature: String?
  @State private var isLanguagePickerPresented = false
  /// The language just chosen, named in that language; shows the "next launch" note while set.
  @State private var chosenLanguageName: String?

  @Environment(\.openURL) private var openURL
  @AppStorage(AppAccessibility.textSizeKey) private var textSize = AppTextSize.system
  @AppStorage(AppAccessibility.boldTextKey) private var boldText = false
  @AppStorage(AppAccessibility.reduceMotionKey) private var reduceMotion = false

  /// The language the app's UI runs in, named in that language ("English", "العربية").
  private var appLanguageName: String {
    let code = Bundle.main.preferredLocalizations.first ?? "en"
    let locale = Locale(identifier: code)
    return locale.localizedString(forLanguageCode: code)?.localizedCapitalized ?? code
  }

  /// A language named in itself ("English", "العربية"), as iOS lists it.
  private func languageName(_ language: ContentLanguage) -> String {
    let locale = Locale(identifier: language.rawValue)
    return locale.localizedString(forLanguageCode: language.rawValue)?.localizedCapitalized ?? language.rawValue
  }

  /// Saves the per-app language; iOS applies it when the app next launches.
  private func choose(_ language: ContentLanguage) {
    let saved = ContentLanguage(identifier: UserDefaults.standard.stringArray(forKey: "AppleLanguages")?.first)
    // Nothing to do when the app already runs in it and no other choice is waiting for a relaunch.
    guard language != ContentLanguage.current || saved != language else { return }
    UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
    chosenLanguageName = languageName(language)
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
        accessibilitySection
        voiceGuideSection
        supportSection
        accountSection

        Text("Dalil \(appVersion)")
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
        // The choice is the per-app language of iOS (the same setting as Settings → Dalil → Language),
        // so the whole app, its content and its dates switch together the next time Dalil opens.
        Button {
          isLanguagePickerPresented = true
        } label: {
          SettingRow(icon: "globe", title: "Language", showsChevron: true) {
            Text(appLanguageName)
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Choose English or Arabic")
        .confirmationDialog("Language", isPresented: $isLanguagePickerPresented, titleVisibility: .visible) {
          ForEach(ContentLanguage.allCases, id: \.self) { language in
            Button(languageName(language)) { choose(language) }
          }
          Button("Cancel", role: .cancel) {}
        } message: {
          Text("Dalil will open in the language you choose the next time you start it.")
        }
        .alert("Language Changed", isPresented: Binding(
          get: { chosenLanguageName != nil },
          set: { if !$0 { chosenLanguageName = nil } }
        )) {
          Button("OK", role: .cancel) {}
        } message: {
          Text("Dalil will open in \(chosenLanguageName ?? "") the next time you start it. To switch now, close Dalil from the App Switcher and open it again.")
        }
        Divider().padding(.leading, 70)
        ToggleRow(icon: "moon.fill", title: "Dark Mode", isOn: $appViewModel.isDarkModeEnabled)
      }
      .glassMorphism()
    }
  }

  private var accessibilitySection: some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      SectionHeader(title: "Accessibility")
      VStack(spacing: 0) {
        // A menu with its own label: it grows with large text, where a menu-style Picker overlaps the next row.
        Menu {
          Picker("Text Size", selection: $textSize) {
            ForEach(AppTextSize.allCases) { size in
              Text(size.title).tag(size)
            }
          }
        } label: {
          SettingRow(icon: "textformat.size", title: "Text Size") {
            HStack(spacing: Spacing.xxs) {
              Text(textSize.title)
              Image(systemName: "chevron.up.chevron.down")
                .font(.caption)
                .accessibilityHidden(true)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
          }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Text Size")
        .accessibilityValue(Text(textSize.title))
        Divider().padding(.leading, 70)
        ToggleRow(icon: "bold", title: "Bold Text", isOn: $boldText)
        Divider().padding(.leading, 70)
        ToggleRow(icon: "figure.walk.motion", title: "Reduce Motion", isOn: $reduceMotion)
      }
      .glassMorphism()
      Text("These add to your iPhone's own settings: VoiceOver, Larger Text and the rest of Settings → Accessibility work in Dalil too.")
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, Spacing.xs)
    }
  }

  private var voiceGuideSection: some View {
    @Bindable var voiceAgent = voiceAgent

    return VStack(alignment: .leading, spacing: Spacing.sm) {
      SectionHeader(title: "Voice Guide")
      VStack(spacing: 0) {
        ToggleRow(icon: "bubble.left.and.text.bubble.right.fill", title: "Show the Oryx", isOn: $voiceAgent.isOryxEnabled)
        Divider().padding(.leading, 70)
        ToggleRow(icon: "waveform", title: "“Hey Dalil”", isOn: $voiceAgent.isWakeWordEnabled)
          .disabled(!voiceAgent.isOryxEnabled)
      }
      .glassMorphism()
      Text("Say “Hey Dalil” or “يا دليل” to ask hands-free. While it's on, the microphone listens on your iPhone whenever Dalil is open; nothing leaves your phone until you ask a question.")
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, Spacing.xs)
    }
  }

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
        appViewModel.router.push(.emergency)
      } label: {
        Label("Emergency", systemImage: "phone.fill")
          .font(.title3.weight(.bold))
          .foregroundStyle(.white)
          .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget)
          .padding(.vertical, Spacing.md)
          .background(LinearGradient.emergency, in: RoundedRectangle(cornerRadius: Radius.md))
          .shadow(color: .red.opacity(0.35), radius: 15, y: 8)
      }
      .buttonStyle(PressableButtonStyle())
      .padding(.top, Spacing.xs)
      .accessibilityHint("Call 911 and find the nearest hospitals")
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
