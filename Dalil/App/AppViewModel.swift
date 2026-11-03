//
//  AppViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation

@MainActor
@Observable
final class AppViewModel {

  // MARK: - Properties
  var selectedTap: NavTabs = .home
  var router = AppRouter()
  var searchText: String = ""

  var user: UserModel? = nil

  var isAuthenticated: Bool {
    user != nil
  }

  var achievements: [Achievement] = []
  var isLoading = false
  var errorMessage: String?

  // MARK: - Editing profile
  var isEditingProfile = false

  var editDisplayName = ""
  var editBio = ""

  // MARK: - Update settings
  var isDarkModeEnabled: Bool = false {
    didSet {
      if let user, user.settings.isDarkTheme != isDarkModeEnabled {
        updateSettings()
      }
    }
  }

  var selectedLanguage: String {
    user?.settings.language ?? "Arabic"
  }

  // MARK: - Dependencies
  private let authService: AuthServiceProtocol
  private let userService: UserServiceProtocol
  private let achievementService: AchievementServiceProtocol

  // MARK: - Private Properties
  private var authStateTask: Task<Void, Never>?

  // MARK: - Initialization
  init(authService: AuthServiceProtocol,
       userService: UserServiceProtocol,
       achievementService: AchievementServiceProtocol) {
    self.authService = authService
    self.userService = userService
    self.achievementService = achievementService

    listenToAuthState()
  }

  // MARK: - Auth State
  func listenToAuthState() {
    authStateTask?.cancel()
    authStateTask = Task { [weak self, authService] in
      for await session in authService.authStateChanges {
        await self?.apply(session)
      }
    }
  }

  private func apply(_ session: AuthSession?) async {
    guard let session else {
      user = nil
      achievements = []
      return
    }
    user = session.user
    isDarkModeEnabled = session.user.settings.isDarkTheme
    await loadAchievements()
  }

  func signOut() {
    Task {
      do {
        try await authService.signOut()
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }

  func deleteAccount() async {
    isLoading = true
    errorMessage = nil
    do {
      try await authService.deleteAccount()
    } catch {
      errorMessage = error.localizedDescription
    }
    isLoading = false
  }

  // MARK: - Load
  func loadAchievements() async {
    do {
      achievements = try await achievementService.getMyAchievements()
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  // MARK: - Update Profile
  func updateProfile() async {
    guard user != nil else { return }

    isLoading = true
    errorMessage = nil

    do {
      user = try await userService.updateProfile(displayName: editDisplayName, bio: editBio)
      isEditingProfile = false
    } catch {
      errorMessage = error.localizedDescription
    }

    isLoading = false
  }

  func updateSettings() {
    guard var settings = user?.settings else { return }
    settings.isDarkTheme = isDarkModeEnabled
    save(settings)
  }

  func updateLanguage(_ newLanguage: String) {
    guard var settings = user?.settings else { return }
    settings.language = newLanguage
    save(settings)
  }

  // MARK: - Upload Avatar
  func updateAvatar(_ image: ImageUpload) async {
    isLoading = true
    errorMessage = nil
    do {
      user = try await userService.updateAvatar(image)
    } catch {
      errorMessage = error.localizedDescription
    }
    isLoading = false
  }

  // MARK: - Helpers

  /// Applies settings optimistically, then stores the server's copy.
  private func save(_ settings: UserSettings) {
    user?.settings = settings
    Task {
      do {
        user = try await userService.updateSettings(settings)
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }

  func startEditing() {
    editDisplayName = user?.displayName ?? ""
    editBio = user?.bio ?? ""
    isEditingProfile = true
  }

  func cancelEditing() {
    isEditingProfile = false
  }

  var progressToNextLevel: Double {
    guard let user = user else { return 0 }
    let currentXP = Double(user.stats.currentXP)
    let requiredXP = Double(xpRequiredForLevel(user.stats.level + 1))
    return currentXP / requiredXP
  }

  private func xpRequiredForLevel(_ level: Int) -> Int {
    return level * 100
  }
}
