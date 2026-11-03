//
//  SignInPromptView.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Shown in place of account-only content while signed out.
struct SignInPromptView: View {

  // MARK: - Properties
  var title: String = "Sign in to Dalil"
  var message: String = "Collect achievements, share your journeys and keep your profile in sync."

  // MARK: - Private Properties
  @Environment(\.requestSignIn) private var requestSignIn

  // MARK: - Body
  var body: some View {
    ContentUnavailableView {
      Label(title, systemImage: "person.crop.circle.badge.plus")
    } description: {
      Text(message)
    } actions: {
      Button {
        requestSignIn()
      } label: {
        Label("Sign In", systemImage: "arrow.right")
          .labelStyle(.titleTrailingIcon)
          .fixedSize()
          .frame(minWidth: 200)
      }
      .buttonStyle(RoundedGradientButtonStyle())
      .fixedSize()
    }
  }
}

// MARK: - Previews
#Preview {
  SignInPromptView()
    .background(Color.appBackground)
}
