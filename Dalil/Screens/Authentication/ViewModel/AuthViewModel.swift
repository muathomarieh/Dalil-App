//
//  AuthViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation
import SwiftUI
import Combine
import Observation

@MainActor
@Observable
class AuthViewModel {
  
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
  var selectedTap: AuthTab = .login
  
  // MARK: - Dependencies
  
  private let authService: AuthenticationServiceProtocol
  private let userService: UserServiceProtocol
  
  // MARK: - Initialization
  
  init(authService: AuthenticationServiceProtocol, userService: UserServiceProtocol) {
    self.authService = authService
    self.userService = userService
    
    /// Check if user is already signed in
    checkAuthState()
  }
  
  // MARK: - Auth State
  func checkAuthState() {
    if let authUser = authService.getCurrentUser() {
      Task {
        do {
          let user = try await userService.getUser(id: authUser.id)
          self.currentUser = user
          self.isAuthenticated = true
        } catch {
          self.isAuthenticated = false
        }
      }
    }
  }
  
  // MARK: - Google Sign In
  func signInWithGoogle() async {
    isLoading = true
    errorMessage = nil
    
    do {
      let user = try await authService.signInWithGoogle()
      self.currentUser = user
      self.isAuthenticated = true
    } catch {
      errorMessage = error.localizedDescription
    }
    
    isLoading = false
  }
  
  // MARK: - Email/Password Sign In/Up
  func signWithEmail() async {
    print("Sign in with email: \(email), \(password), \(selectedTap)")
    switch selectedTap {
    case .login:
      await signInWithEmail()
    case .register:
      await signUpWithEmail()
    }
  }
  
  func signInWithEmail() async {
    guard validateEmail() else { return }
    
    isLoading = true
    errorMessage = nil
    
    do {
      let user = try await authService.signInWithEmail(email: email, password: password)
      self.currentUser = user
      self.isAuthenticated = true
    } catch {
      errorMessage = error.localizedDescription
    }
    
    isLoading = false
  }
  
  func signUpWithEmail() async {
    guard validateSignUp() else { return }
    
    isLoading = true
    errorMessage = nil
    
    do {
      let user = try await authService.signUpWithEmail(
        email: email,
        password: password,
        displayName: displayName,
        userType: selectedUserType ?? .Traveler
      )
      self.currentUser = user
      self.isAuthenticated = true
    } catch {
      errorMessage = error.localizedDescription
    }
    
    isLoading = false
  }
  
  // MARK: - Sign Out
  
  func signOut() {
    do {
      try authService.signOut()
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
    
    if password.count < 6 {
      errorMessage = "Password must be at least 6 characters"
      return false
    }
    
    return true
  }
  
  // MARK: - Helpers
  private func clearForm() {
    email = ""
    password = ""
    displayName = ""
  }
}
