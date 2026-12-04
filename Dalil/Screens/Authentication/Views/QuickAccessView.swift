//
//  QuickAccessView.swift
//  Dalil
//
//  Created by Muath Omarieh on 16/02/2026.
//

import AuthenticationServices
import SwiftUI

/// Third-party sign-in: Sign in with Apple (system button, follows the color scheme) and Google.
/// Extracts the Apple credential here so the ViewModel only ever sees plain strings.
struct QuickAccessView: View {

  // MARK: - Properties
  let isGoogleAvailable: Bool
  let isBusy: Bool
  let googleSignIn: () -> Void
  /// Returns the hashed nonce for the Apple request (the ViewModel keeps the raw value).
  let prepareAppleRequest: () -> String
  /// `identityToken`, `displayName` (first sign-in only)
  let appleSignIn: (String, String?) -> Void
  let appleSignInFailed: (String) -> Void

  // MARK: - Private Properties
  @Environment(\.colorScheme) private var colorScheme

  // MARK: - Body
  var body: some View {
    VStack(spacing: Spacing.md) {
      SidedDividedText()

      VStack(spacing: Spacing.sm) {
        SignInWithAppleButton(.continue) { request in
          request.requestedScopes = [.fullName, .email]
          request.nonce = prepareAppleRequest()
        } onCompletion: { result in
          handleApple(result)
        }
        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
        // The style is read once at creation; rebuild the button when the scheme flips.
        .id(colorScheme)
        .frame(height: Layout.minTapTarget + Spacing.xs)
        .clipShape(RoundedRectangle(cornerRadius: Radius.md))

        Button(action: googleSignIn) {
          HStack(spacing: Spacing.sm) {
            Image(.google)
              .resizable()
              .scaledToFit()
              .frame(width: 18, height: 18)
              .saturation(isGoogleAvailable ? 1 : 0)
            Text("Continue with Google")
              .font(.headline)
          }
          .foregroundStyle(Color.textPrimary)
          .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget + Spacing.xs)
          .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
          .overlay(RoundedRectangle(cornerRadius: Radius.md).stroke(Color.hairline, lineWidth: 1))
          .opacity(isGoogleAvailable ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .disabled(!isGoogleAvailable)
        .accessibilityHint(isGoogleAvailable ? Text(verbatim: "") : Text("Not available in this build"))

        if !isGoogleAvailable {
          Text("Google sign-in isn't set up for this build.")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      .padding(.horizontal, Spacing.screen)
      .disabled(isBusy)
    }
    .padding(.bottom, Spacing.xxl)
  }

  // MARK: - Helpers
  private func handleApple(_ result: Result<ASAuthorization, any Error>) {
    switch result {
    case .success(let authorization):
      guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
            let tokenData = credential.identityToken,
            let identityToken = String(data: tokenData, encoding: .utf8) else {
        appleSignInFailed(String(localized: "Apple didn't return a sign-in token. Please try again."))
        return
      }
      let name = credential.fullName
        .map { PersonNameComponentsFormatter.localizedString(from: $0, style: .default) }?
        .trimmingCharacters(in: .whitespaces)
      appleSignIn(identityToken, name?.isEmpty == false ? name : nil)
    case .failure(let error):
      if (error as? ASAuthorizationError)?.code == .canceled { return }
      appleSignInFailed(error.localizedDescription)
    }
  }
}

// MARK: - Previews
#Preview("Light") {
  QuickAccessView(isGoogleAvailable: true, isBusy: false, googleSignIn: {}, prepareAppleRequest: { "" }, appleSignIn: { _, _ in }, appleSignInFailed: { _ in })
    .preferredColorScheme(.light)
}

#Preview("Dark, Google not configured") {
  QuickAccessView(isGoogleAvailable: false, isBusy: false, googleSignIn: {}, prepareAppleRequest: { "" }, appleSignIn: { _, _ in }, appleSignInFailed: { _ in })
    .preferredColorScheme(.dark)
}
