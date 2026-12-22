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
  /// Confirmation after a password-reset email was requested.
  var infoMessage: String?

  /// Form fields
  var email = ""
  var password = ""
  var displayName = ""
  var selectedUserType: UserType?
  var selectedTab: AuthTab = .login

  /// `false` when this build has no Google client id; the button is shown disabled.
  var isGoogleSignInAvailable: Bool { googleSignIn.isAvailable }

  // MARK: - Dependencies
  private let authService: AuthServiceProtocol
  private let googleSignIn: GoogleSignInProviding
  /// Nonce of the Apple request in flight (its hash went into the request).
  private var appleNonce: AuthNonce?

  // MARK: - Initialization
  /// Session state itself is observed by `AppViewModel`; this ViewModel only drives the sign-in form.
  init(authService: AuthServiceProtocol, googleSignIn: GoogleSignInProviding = UnavailableGoogleSignIn(), selectedUserType: UserType? = nil) {
    self.authService = authService
    self.googleSignIn = googleSignIn
    self.selectedUserType = selectedUserType
  }

  // MARK: - Google Sign In
  /// Presents Google's sheet, then exchanges the ID token with the backend. Cancelling is silent.
  func signInWithGoogle() async {
    guard googleSignIn.isAvailable else {
      errorMessage = GoogleSignInError.notConfigured.errorDescription
      return
    }
    errorMessage = nil
    let nonce = AuthNonce.make()
    do {
      let credential = try await googleSignIn.signIn(hashedNonce: nonce.hashed)
      await signInWithGoogle(credential, nonce: nonce.raw)
    } catch GoogleSignInError.cancelled {
      return
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func signInWithGoogle(_ credential: GoogleCredential, nonce: String?) async {
    await authenticate { [selectedUserType] in
      try await $0.signInWithGoogle(credential, nonce: nonce, userType: selectedUserType)
    }
  }

  // MARK: - Apple Sign In
  /// Starts an Apple request: returns the hashed nonce for `ASAuthorizationAppleIDRequest.nonce`.
  func prepareAppleRequest() -> String {
    let nonce = AuthNonce.make()
    appleNonce = nonce
    return nonce.hashed
  }

  /// Called with the credential from `SignInWithAppleButton`. Apple sends the name only on the first sign-in.
  func signInWithApple(identityToken: String, displayName: String?) async {
    let nonce = appleNonce?.raw
    appleNonce = nil
    await authenticate { [selectedUserType] in
      try await $0.signInWithApple(identityToken: identityToken, nonce: nonce, displayName: displayName, userType: selectedUserType)
    }
  }

  /// The Apple sheet failed (not cancelled).
  func appleSignInFailed(_ message: String) {
    errorMessage = message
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

  // MARK: - Password Reset

  /// Emails a reset link to the address in the form. The message is the same whether or not the
  /// address has an account.
  func sendPasswordReset() async {
    let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
    errorMessage = nil
    infoMessage = nil
    guard address.contains("@"), address.contains(".") else {
      errorMessage = String(localized: "Enter your email address above, then tap Forgot Password.")
      return
    }
    isLoading = true
    defer { isLoading = false }
    do {
      try await authService.sendPasswordReset(email: address)
      infoMessage = String(localized: "If an account uses \(address), we've emailed it a link to reset the password. Open the link on this iPhone.")
    } catch {
      errorMessage = error.localizedDescription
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
      errorMessage = String(localized: "Email is required")
      return false
    }

    if password.isEmpty {
      errorMessage = String(localized: "Password is required")
      return false
    }

    return true
  }

  private func validateSignUp() -> Bool {
    if displayName.isEmpty {
      errorMessage = String(localized: "Display name is required")
      return false
    }

    if !validateEmail() {
      return false
    }

    if password.count < 8 {
      errorMessage = String(localized: "Password must be at least 8 characters")
      return false
    }

    return true
  }

  // MARK: - Helpers
  private func authenticate(_ action: (AuthServiceProtocol) async throws -> UserModel) async {
    isLoading = true
    errorMessage = nil
    infoMessage = nil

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
