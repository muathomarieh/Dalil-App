//
//  AuthViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation
import Observation

@MainActor
@Observable
final class AuthViewModel {

  // MARK: - Properties
  var currentUser: UserModel?
  var isAuthenticated = false
  var isLoading = false
  var errorMessage: String?

  /// Form fields
  var email = ""
  var password = ""
  var displayName = ""
  var selectedUserType: UserType?
  var selectedTab: AuthTab = .login

  // MARK: - Dependencies
  private let authService: AuthServiceProtocol

  // MARK: - Initialization
  /// Session state itself is observed by `AppViewModel`; this ViewModel only drives the sign-in form.
  init(authService: AuthServiceProtocol, selectedUserType: UserType? = nil) {
    self.authService = authService
    self.selectedUserType = selectedUserType
  }

  // MARK: - Google Sign In
  /// TODO: - Phase 3: present the Google Sign-In sheet, then call `signInWithGoogle(idToken:)`.
  func signInWithGoogle() async {
    errorMessage = "Google sign-in is coming soon."
  }

  func signInWithGoogle(idToken: String) async {
    await authenticate {
      try await $0.signInWithGoogle(idToken: idToken, userType: self.selectedUserType)
    }
  }

  // MARK: - Apple Sign In
  /// TODO: - Phase 3: run `ASAuthorizationController`, then call `signInWithApple(identityToken:displayName:)`.
  func signInWithApple() async {
    errorMessage = "Sign in with Apple is coming soon."
  }

  /// Called with the credential from `ASAuthorizationAppleIDCredential` (UI flow lands in Phase 3).
  func signInWithApple(identityToken: String, displayName: String?) async {
    await authenticate {
      try await $0.signInWithApple(identityToken: identityToken, displayName: displayName, userType: self.selectedUserType)
    }
  }

  // MARK: - Email/Password Sign In/Up
  func signWithEmail() async {
    switch selectedTab {
    case .login:
      await signInWithEmail()
    case .register:
      await signUpWithEmail()
    }
  }

  func signInWithEmail() async {
    guard validateEmail() else { return }
    await authenticate { [email, password] in
      try await $0.signInWithEmail(email: email, password: password)
    }
  }

  func signUpWithEmail() async {
    guard validateSignUp() else { return }
    await authenticate { [email, password, displayName, selectedUserType] in
      try await $0.signUpWithEmail(
        email: email,
        password: password,
        displayName: displayName,
        userType: selectedUserType ?? .Traveler
      )
    }
  }

  // MARK: - Sign Out

  func signOut() async {
    do {
      try await authService.signOut()
      self.currentUser = nil
      self.isAuthenticated = false
      clearForm()
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  // MARK: - Validation
  // TODO: - Enhance Validation
  private func validateEmail() -> Bool {
    if email.isEmpty {
      errorMessage = "Email is required"
      return false
    }

    if password.isEmpty {
      errorMessage = "Password is required"
      return false
    }

    return true
  }

  private func validateSignUp() -> Bool {
    if displayName.isEmpty {
      errorMessage = "Display name is required"
      return false
    }

    if !validateEmail() {
      return false
    }

    if password.count < 8 {
      errorMessage = "Password must be at least 8 characters"
      return false
    }

    return true
  }

  // MARK: - Helpers
  private func authenticate(_ action: (AuthServiceProtocol) async throws -> UserModel) async {
    isLoading = true
    errorMessage = nil

    do {
      currentUser = try await action(authService)
      isAuthenticated = true
    } catch {
      errorMessage = error.localizedDescription
    }

    isLoading = false
  }

  private func clearForm() {
    email = ""
    password = ""
    displayName = ""
  }
}
