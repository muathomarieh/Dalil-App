//
//  SignInPromptModifier.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

extension View {
  /// Presents a short "sign in to continue" sheet that opens the existing `AuthenticationScreen`,
  /// and closes itself as soon as the user is signed in.
  func signInPrompt(isPresented: Binding<Bool>, reason: String) -> some View {
    modifier(SignInPromptModifier(isPresented: isPresented, reason: reason))
  }
}

private struct SignInPromptModifier: ViewModifier {

  // MARK: - Properties
  @Binding var isPresented: Bool
  let reason: String

  @Environment(AppViewModel.self) private var appViewModel

  // MARK: - Body
  func body(content: Content) -> some View {
    content
      .sheet(isPresented: $isPresented) {
        SignInPromptSheet(reason: reason)
      }
      .onChange(of: appViewModel.isAuthenticated) { _, isAuthenticated in
        if isAuthenticated { isPresented = false }
      }
  }
}

private struct SignInPromptSheet: View {

  // MARK: - Properties
  let reason: String

  @Environment(AppContainer.self) private var container
  @Environment(\.dismiss) private var dismiss
  @State private var showsAuthentication = false
  @State private var detent: PresentationDetent = .medium

  // MARK: - Body
  var body: some View {
    Group {
      if showsAuthentication {
        AuthenticationScreen(viewModel: container.makeAuthViewModel())
          .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: { GlassIconLabel(systemName: "xmark", size: 36) }
              .accessibilityLabel("Close")
              .padding(16)
          }
      } else {
        prompt
      }
    }
    .presentationDetents([.medium, .large], selection: $detent)
    .presentationDragIndicator(.visible)
  }

  private var prompt: some View {
    ScrollView {
      VStack(spacing: 18) {
        ZStack {
          Circle().fill(LinearGradient.coral).frame(width: 72, height: 72)
          Image(systemName: "person.crop.circle.badge.checkmark")
            .font(.system(size: 32, weight: .semibold))
            .foregroundStyle(.white)
        }
        .shadow(color: Color.primaryGradientEnd.opacity(0.35), radius: 14, y: 6)
        .accessibilityHidden(true)

        VStack(spacing: 8) {
          Text("Sign in to continue")
            .font(.storeDisplay(.title2))
          Text(reason)
            .font(.subheadline)
            .foregroundStyle(Color.secondaryText)
            .multilineTextAlignment(.center)
        }

        Button {
          withAnimation(.snappy) {
            detent = .large
            showsAuthentication = true
          }
        } label: {
          Label("Sign in or create an account", systemImage: "arrow.right")
            .labelStyle(.titleOnly)
        }
        .buttonStyle(StoreCTAButtonStyle())

        Button("Not now") { dismiss() }
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Color.secondaryText)
      }
      .padding(28)
      .frame(maxWidth: .infinity)
    }
    .background(Color.darkSlate.ignoresSafeArea())
  }
}
