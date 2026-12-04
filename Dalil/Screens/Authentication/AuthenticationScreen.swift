//
//  AuthenticationScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 27/01/2026.
//

import SwiftUI

struct AuthenticationScreen: View {

  // MARK: - Private Properties
  @State private var authViewModel: AuthViewModel
  @Environment(\.dismiss) private var dismiss

  // MARK: - Init
  init(viewModel: AuthViewModel) {
    _authViewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    @Bindable var authViewModel = authViewModel

    ScrollView {
      VStack(spacing: Spacing.lg) {
        Header()

        // MARK: - Login & Register
        VStack(spacing: 0) {
          AuthenticationTabView(selectedTab: $authViewModel.selectedTab)

          Divider()
            .padding(.top, Spacing.xs)

          VStack(alignment: .leading, spacing: Spacing.lg) {
            if authViewModel.selectedTab == .register {
              field("Display Name") {
                AppTextField(type: .name, placeholder: "Your name", text: $authViewModel.displayName)
              }
            }

            field("Email") {
              AppTextField(type: .email, placeholder: "name@example.com", text: $authViewModel.email)
            }

            field("Password") {
              AppTextField(type: .password, placeholder: "Password", text: $authViewModel.password)
            }

            if let errorMessage = authViewModel.errorMessage {
              Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.red)
                .accessibilityAddTraits(.updatesFrequently)
            }

            Button {
              Task { await authViewModel.signWithEmail() }
            } label: {
              if authViewModel.isLoading {
                ProgressView().tint(.white)
              } else {
                Label(authViewModel.selectedTab == .login ? "Sign In" : "Create Account", systemImage: "arrow.forward")
                  .labelStyle(.titleTrailingIcon)
              }
            }
            .buttonStyle(RoundedGradientButtonStyle())
            .disabled(authViewModel.isLoading)
          }
          .padding(Spacing.xl)
        }
        .background(
          RoundedRectangle(cornerRadius: Radius.xl)
            .fill(Color.surface)
        )
        .overlay(
          RoundedRectangle(cornerRadius: Radius.xl)
            .stroke(Color.hairline, lineWidth: 0.5)
        )
        .padding(.horizontal, Spacing.screen)

        // MARK: - Quick Access
        QuickAccessView(
          isGoogleAvailable: authViewModel.isGoogleSignInAvailable,
          isBusy: authViewModel.isLoading,
          googleSignIn: { Task { await authViewModel.signInWithGoogle() } },
          prepareAppleRequest: { authViewModel.prepareAppleRequest() },
          appleSignIn: { identityToken, displayName in
            Task { await authViewModel.signInWithApple(identityToken: identityToken, displayName: displayName) }
          },
          appleSignInFailed: { authViewModel.appleSignInFailed($0) }
        )
      }
    }
    .scrollDismissesKeyboard(.interactively)
    .background(Color.appBackground.ignoresSafeArea())
    .overlay(alignment: .topLeading) {
      Button {
        dismiss()
      } label: {
        Image(systemName: "chevron.backward")
          .font(.headline)
          .foregroundStyle(Color.textPrimary)
          .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
      }
      .accessibilityLabel("Back")
      .padding(.horizontal, Spacing.xs)
    }
    .animation(.default, value: authViewModel.selectedTab)
    .animation(.default, value: authViewModel.errorMessage)
  }

  // MARK: - Helpers
  private func field<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      Text(title)
        .overlineStyle()
      content()
    }
  }
}

// MARK: - Previews
#Preview {
  AuthenticationScreen(viewModel: PreviewContainer.make().makeAuthViewModel(selectedUserType: .Traveler))
}
