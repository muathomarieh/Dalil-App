//
//  AppViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation

@MainActor
@Observable
class AppViewModel {
  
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
      if user?.settings.isDarkTheme != isDarkModeEnabled  {
        updateSettings()
      }
    }
  }
  
  var selectedLanguage: String  {
    user?.settings.language ?? "Arabic"
  }
  
  // MARK: - Dependencies
  
  private let authService: AuthenticationServiceProtocol
  private let userService: UserServiceProtocol
  private let achievementService: AchievementServiceProtocol
  private let storageService: StorageServiceProtocol
  
  // MARK: - Initialization
  
  init(authService: AuthenticationServiceProtocol,
       userService: UserServiceProtocol,
       achievementService: AchievementServiceProtocol,
       storageService: StorageServiceProtocol) {
    self.authService = authService
    self.userService = userService
    self.achievementService = achievementService
    self.storageService = storageService
    
    listenToAuthState()
  }
  
  @MainActor
  func listenToAuthState() {
    authService.listenToAuthState { [weak self] authUser in
      guard let self = self else { return }
      
      Task { @MainActor in
        if let userId = authUser?.id {
          await self.loadUserData(userId: userId)
          print("Successfully fetched user")
        } else {
          self.user = nil
        }
      }
    }
  }
  
  func signOut() {
    do {
      try authService.signOut()
    } catch {
      print("Error signing out: \(error.localizedDescription)")
    }
  }
  
  
  func loadUserData(userId: String) async {
    isLoading = true
    errorMessage = nil
    
    do {
      user = try await userService.getUser(id: userId)
      isDarkModeEnabled = user!.settings.isDarkTheme
      if let user = user, !user.achievementsIDs.isEmpty {
        achievements = try await achievementService.getUserAchievements(achievementIds: user.achievementsIDs)
      }
    } catch {
      print("Error fetching user: \(error.localizedDescription)")
      errorMessage = error.localizedDescription
    }
    
    isLoading = false
  }
  
  // MARK: - Update Profile
  
  func updateProfile() async {
    guard var user = user else { return }
    
    isLoading = true
    errorMessage = nil
    
    user.displayName = editDisplayName
    user.bio = editBio
    
    do {
      try await userService.updateUser(user)
      self.user = user
      isEditingProfile = false
    } catch {
      errorMessage = error.localizedDescription
    }
    
    isLoading = false
  }
  
  @MainActor
  func updateSettings() {
    guard var user = user else { return }
    
    user.settings.isDarkTheme = isDarkModeEnabled
    Task {
      do {
        try await userService.updateUser(user)
        self.user = user
      } catch {
        print("Error updating user: \(error.localizedDescription)")
      }
    }
  }
  
  func updateLanguage(_ newLanguage: String) {
    guard var user = user else { return }
    user.settings.language = newLanguage
    
    Task {
      do {
        try await userService.updateUser(user)
        self.user = user
      } catch {
        print("Error updating language: \(error.localizedDescription)")
      }
    }
  }
  
  // MARK: - Upload Avatar
  
  //  func uploadAvatar(_ imageData: Data) async {
  //    guard let userId = user?.id else { return }
  //
  //    isLoading = true
  //    errorMessage = nil
  //
  //    do {
  //      let path = "avatars/\(userId)/profile.jpg"
  //      let url = try await storageService.uploadImage(imageData, path: path)
  //
  //      var updatedUser = user
  //      updatedUser?.avatarURL = url
  //
  //      if let updatedUser = updatedUser {
  //        try await userService.updateUser(updatedUser)
  //        self.user = updatedUser
  //      }
  //    } catch {
  //      errorMessage = error.localizedDescription
  //    }
  //
  //    isLoading = false
  //  }
  
  // MARK: - Helpers
  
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


