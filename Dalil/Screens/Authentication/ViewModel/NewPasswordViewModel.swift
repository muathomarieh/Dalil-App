//
//  NewPasswordViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 21/12/2026.
//

import Foundation

/// The new-password form shown after a password-reset link signed the user in.
@MainActor
@Observable
final class NewPasswordViewModel {

  // MARK: - Properties
  var password = ""
  var confirmation = ""
  private(set) var isSaving = false
  private(set) var isSaved = false
  var errorMessage: String?

  var canSave: Bool { !password.isEmpty && !confirmation.isEmpty && !isSaving }

  // MARK: - Dependencies
  private let authService: AuthServiceProtocol

  // MARK: - Init
  init(authService: AuthServiceProtocol) {
    self.authService = authService
  }

  // MARK: - Actions
  func save() async {
    errorMessage = nil
    guard password.count >= 8 else {
      errorMessage = AuthError.weakPassword.errorDescription
      return
    }
    guard password == confirmation else {
      errorMessage = String(localized: "The two passwords don't match.")
      return
    }
    isSaving = true
    defer { isSaving = false }
    do {
      try await authService.updatePassword(password)
      isSaved = true
    } catch {
      errorMessage = error.localizedDescription
    }
  }
}
