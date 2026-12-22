//
//  PasswordResetTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 21/12/2026.
//

import Foundation
import Testing
@testable import Dalil

/// Forgot Password: the reset email, the `dalil://reset-password` link, and the new-password form.
/// Also the app locale that dates are written in.
@MainActor
struct PasswordResetTests {

  private func makeRemote(_ backend: FakeAuthRepository) -> RemoteAuthService {
    RemoteAuthService(auth: backend, userRepository: StubUserRepository(), userCache: InMemorySessionUserCache(),
                      retryDelay: { _ in .milliseconds(20) })
  }

  // MARK: - Links

  @Test func resetLinkParsesWithItsCode() throws {
    let url = try #require(URL(string: "dalil://reset-password?code=abc123"))
    #expect(DeepLink(url: url) == .resetPassword)
    #expect(DeepLink.resetPassword.url.absoluteString == "dalil://reset-password")
  }

  // MARK: - Remote service

  @Test func resetEmailRedirectsBackIntoTheApp() async throws {
    let backend = FakeAuthRepository()
    try await makeRemote(backend).sendPasswordReset(email: "sara@dalil.app")
    #expect(backend.resetRequests.map(\.email) == ["sara@dalil.app"])
    #expect(backend.resetRequests.first?.redirectTo == DeepLink.resetPassword.url)
  }

  @Test func resetLinkSignsInAndPublishesTheSession() async throws {
    let backend = FakeAuthRepository()
    let auth = makeRemote(backend)
    let link = try #require(URL(string: "dalil://reset-password?code=abc123"))

    let user = try await auth.openPasswordResetLink(link)
    #expect(backend.resetLinks == [link])
    #expect(auth.currentSession?.userId == user.id)

    await #expect(throws: AuthError.weakPassword) { try await auth.updatePassword("short") }
    try await auth.updatePassword("a-new-password")
    #expect(backend.newPasswords == ["a-new-password"])
  }

  @Test func expiredResetLinkKeepsTheUserSignedOut() async throws {
    let backend = FakeAuthRepository()
    backend.signInError = DataError.validation(reason: "Code expired")
    let auth = makeRemote(backend)
    await #expect(throws: (any Error).self) {
      try await auth.openPasswordResetLink(URL(string: "dalil://reset-password?code=old")!)
    }
    #expect(auth.currentSession == nil)
  }

  // MARK: - In memory

  @Test func inMemoryResetChangesThePassword() async throws {
    let store = SampleData.makeStore(signedIn: false)
    let auth = InMemoryAuthService(store: store, credentials: [SampleData.traveler.email: "old-password"])
    let link = try #require(URL(string: "dalil://reset-password?email=\(SampleData.traveler.email)"))

    try await auth.sendPasswordReset(email: SampleData.traveler.email)
    _ = try await auth.openPasswordResetLink(link)
    try await auth.updatePassword("brand-new-password")
    try await auth.signOut()

    await #expect(throws: AuthError.invalidCredentials) {
      try await auth.signInWithEmail(email: SampleData.traveler.email, password: "old-password")
    }
    let user = try await auth.signInWithEmail(email: SampleData.traveler.email, password: "brand-new-password")
    #expect(user.id == SampleData.traveler.id)
  }

  // MARK: - Forms

  @Test func forgotPasswordNeedsAnEmailAndConfirmsWithoutRevealingAccounts() async {
    let store = SampleData.makeStore(signedIn: false)
    let viewModel = AuthViewModel(authService: InMemoryAuthService(store: store))

    await viewModel.sendPasswordReset()
    #expect(viewModel.errorMessage == "Enter your email address above, then tap Forgot Password.")
    #expect(viewModel.infoMessage == nil)

    viewModel.email = "  nobody@example.com "
    await viewModel.sendPasswordReset()
    #expect(viewModel.errorMessage == nil)
    #expect(viewModel.infoMessage?.contains("nobody@example.com") == true)
  }

  @Test func newPasswordFormChecksLengthAndConfirmation() async {
    let backend = FakeAuthRepository()
    let viewModel = NewPasswordViewModel(authService: makeRemote(backend))

    viewModel.password = "short"; viewModel.confirmation = "short"
    await viewModel.save()
    #expect(viewModel.errorMessage == AuthError.weakPassword.errorDescription)

    viewModel.password = "long-enough-1"; viewModel.confirmation = "long-enough-2"
    await viewModel.save()
    #expect(viewModel.errorMessage == "The two passwords don't match.")

    viewModel.confirmation = "long-enough-1"
    await viewModel.save()
    #expect(viewModel.isSaved)
    #expect(backend.newPasswords == ["long-enough-1"])
  }

  // MARK: - Dates

  @Test func appLocaleKeepsTheRegionAndUsesTheAppLanguage() {
    let locale = Locale.app
    #expect(locale.language.languageCode?.identifier == ContentLanguage.current.rawValue)
    #expect(locale.region == Locale.current.region)
  }
}
