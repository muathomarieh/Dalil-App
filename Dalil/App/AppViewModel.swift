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
  /// A post the guide wrote; the open post editor picks it up (`takePostDraft()`).
  private(set) var postDraft: AgentPostDraft?
  /// A review the guide wrote; that place's page picks it up (`takeReviewDraft(placeId:)`).
  private(set) var reviewDraft: AgentReviewDraft?

  var user: UserModel? = nil

  var isAuthenticated: Bool {
    user != nil
  }

  /// False until the auth service reports the first session (restored or signed out), so launch
  /// doesn't flash the welcome screen for a user who is already signed in.
  var isSessionResolved = false

  var achievements: [Achievement] = []
  var isLoading = false
  var errorMessage: String?

  // MARK: - Editing profile
  var isEditingProfile = false

  var editDisplayName = ""
  var editBio = ""

  // MARK: - Avatar
  private(set) var isUploadingAvatar = false
  var avatarErrorMessage: String?

  // MARK: - Update settings
  var isDarkModeEnabled: Bool = false {
    didSet {
      if let user, user.settings.isDarkTheme != isDarkModeEnabled {
        updateSettings()
      }
    }
  }

  // MARK: - Dependencies
  private let authService: AuthServiceProtocol
  private let userService: UserServiceProtocol
  private let achievementService: AchievementServiceProtocol
  /// Clears per-account state held outside the view tree (cart badge, App Store ownership).
  private let onSessionEnded: () -> Void

  // MARK: - Private Properties
  private var authStateTask: Task<Void, Never>?

  // MARK: - Initialization
  init(authService: AuthServiceProtocol,
       userService: UserServiceProtocol,
       achievementService: AchievementServiceProtocol,
       onSessionEnded: @escaping () -> Void = {}) {
    self.authService = authService
    self.userService = userService
    self.achievementService = achievementService
    self.onSessionEnded = onSessionEnded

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
    isSessionResolved = true
    guard let session else {
      user = nil
      achievements = []
      postDraft = nil
      reviewDraft = nil
      onSessionEnded()
      // The next account starts fresh, not on the previous user's screens.
      router.popToRoot()
      selectedTap = .home
      return
    }
    user = session.user
    isDarkModeEnabled = session.user.settings.isDarkTheme
    await loadAchievements()
  }

  /// The scene became active: retry a session that could not be confirmed yet (e.g. launched offline).
  func sceneDidBecomeActive() async {
    await authService.resumeSession()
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

  // MARK: - Guide actions

  /// Does what the user asked the guide to do. `visiblePlaceId`: the place page already on screen.
  func perform(_ action: AgentAction, visiblePlaceId: String? = nil) {
    guard isAuthenticated else { return }
    switch action {
    case .openPlace(let id):
      if id != visiblePlaceId { router.push(.detail(placeId: id)) }
    case .openAR(let placeId):
      // Leaving AR goes back to the place's page.
      if placeId != visiblePlaceId { router.push(.detail(placeId: placeId)) }
      router.push(.arExperience(placeId: placeId))
    case .openScreen(let screen):
      open(screen)
    case .draftPost(let draft):
      postDraft = draft
      // "Make it shorter" while the editor is open changes that post (its photos stay).
      if !router.isPostEditorOnTop { router.push(.addPost) }
    case .draftReview(let draft):
      reviewDraft = draft
      if draft.placeId != visiblePlaceId { router.push(.detail(placeId: draft.placeId)) }
    }
  }

  func takePostDraft() -> AgentPostDraft? {
    defer { postDraft = nil }
    return postDraft
  }

  func takeReviewDraft(placeId: String) -> AgentReviewDraft? {
    guard let draft = reviewDraft, draft.placeId == placeId else { return nil }
    reviewDraft = nil
    return draft
  }

  private func open(_ screen: AgentScreen) {
    switch screen {
    case .home: showTab(.home)
    case .community: showTab(.community)
    case .profile: showTab(.profile)
    case .settings: router.push(.settings)
    case .emergency: router.push(.emergency)
    case .reportProblem: router.push(.bugReport)
    }
  }

  private func showTab(_ tab: NavTabs) {
    router.popToRoot()
    selectedTap = tab
  }

  // MARK: - Load
  func loadAchievements() async {
    do {
      achievements = try await achievementService.getMyAchievements()
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  /// Reloads XP, level and achievements after something that may have paid XP (Photo Challenge, review).
  func refreshProgress() async {
    guard user != nil else { return }
    if let fresh = try? await userService.getCurrentUser() {
      user = fresh
    }
    await loadAchievements()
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

  // MARK: - Upload Avatar

  /// Uploads a new profile photo, then shows the server's copy of the profile. One upload at a time.
  func updateAvatar(_ image: ImageUpload) async {
    guard user != nil, !isUploadingAvatar else { return }
    isUploadingAvatar = true
    avatarErrorMessage = nil
    do {
      user = try await userService.updateAvatar(image)
    } catch is CancellationError {
    } catch {
      avatarErrorMessage = error.localizedDescription
    }
    isUploadingAvatar = false
  }

  /// The picked photo could not be read or encoded, so nothing was uploaded.
  func avatarPhotoUnreadable() {
    avatarErrorMessage = String(localized: "We couldn't read that photo. Please try another one.")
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
    user?.stats.levelProgress ?? 0
  }
}
