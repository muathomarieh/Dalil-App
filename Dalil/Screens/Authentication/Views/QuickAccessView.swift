//
//  QuickAccessView.swift
//  Dalil
//
//  Created by Muath Omarieh on 16/02/2026.
//

import SwiftUI

/// Third-party sign-in buttons.
struct QuickAccessView: View {

  // MARK: - Properties
  let googleSignIn: () -> Void
  let appleSignIn: () -> Void

  // MARK: - Body
  var body: some View {
    VStack(spacing: Spacing.md) {
      SidedDividedText()

      HStack(spacing: Spacing.lg) {
        Button(action: appleSignIn) {
          Image(.apple1)
            .resizable()
            .renderingMode(.template)
            .foregroundStyle(.primaryInverse)
        }
        .buttonStyle(CircleButton(buttonColor: .primary))
        .accessibilityLabel("Sign in with Apple")

        Button(action: googleSignIn) {
          Image(.google)
            .resizable()
        }
        .buttonStyle(CircleButton())
        .accessibilityLabel("Sign in with Google")
      }
    }
    .padding(.bottom, Spacing.xxl)
  }
}

// MARK: - Previews
#Preview {
  QuickAccessView(googleSignIn: {}, appleSignIn: {})
}
