//
//  AuthViewModel.swift
//  Heritage Explorer
//
//  View model for authentication screens
//

import Foundation
import SwiftUI
import Combine

@MainActor
class AuthViewModel: ObservableObject {
    
    // MARK: - Published Properties
    
    @Published var currentUser: User?
    @Published var isAuthenticated = false
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    // Form fields
    @Published var email = ""
    @Published var password = ""
    @Published var displayName = ""
    @Published var confirmPassword = ""
    @Published var selectedUserType: User.UserType = .traveler
    
    // MARK: - Dependencies
    
    private let authService: AuthenticationServiceProtocol
    private let userService: UserServiceProtocol
    
    // MARK: - Initialization
    
    init(authService: AuthenticationServiceProtocol, userService: UserServiceProtocol) {
        self.authService = authService
        self.userService = userService
        
        // Check if user is already signed in
        checkAuthState()
    }
    
    // MARK: - Auth State
    
    func checkAuthState() {
        if let firebaseUser = authService.getCurrentUser() {
            Task {
                do {
                    let user = try await userService.getUser(id: firebaseUser.uid)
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
    
    // MARK: - Email/Password Sign In
    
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
    
    // MARK: - Email/Password Sign Up
    
    func signUpWithEmail() async {
        guard validateSignUp() else { return }
        
        isLoading = true
        errorMessage = nil
        
        do {
            let user = try await authService.signUpWithEmail(
                email: email,
                password: password,
                displayName: displayName,
                userType: selectedUserType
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
        
        if password != confirmPassword {
            errorMessage = "Passwords do not match"
            return false
        }
        
        return true
    }
    
    // MARK: - Helpers
    
    private func clearForm() {
        email = ""
        password = ""
        displayName = ""
        confirmPassword = ""
    }
}