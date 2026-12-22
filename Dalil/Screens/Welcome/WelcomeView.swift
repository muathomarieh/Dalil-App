//
//  WelcomeView.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/01/2026.
//

import SwiftUI

/// The launch splash: shown on every start while the session restores (at least `RootScreen`'s
/// splash time), then the app moves on to the main screens or to sign-in on its own. No spinner:
/// the wait is short and the screen moves on by itself.
struct WelcomeView: View {

  // MARK: - Body
  var body: some View {
    ZStack {
      ImageBackGroundView(image: .petraMonasteryCaveFrame)
      LinearGradient.gradientOverlay.ignoresSafeArea()

      ScrollView {
        VStack(spacing: 0) {
          logo
            .padding(.top, Spacing.xxxl)
            .padding(.bottom, Spacing.xxl)

          Spacer(minLength: Spacing.xxl)

          VStack(alignment: .leading, spacing: Spacing.xl) {
            Text("Experience\nthe Story")
              .font(.largeTitle.bold())
              .accessibilityAddTraits(.isHeader)

            Text("Discover the living heritage and untold narratives of local communities. Journey through history like a local, not just a visitor.")
              .font(.title3.weight(.light))
              .opacity(0.9)
              .lineSpacing(4)
          }
          .foregroundStyle(.white)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.bottom, Spacing.xxxl)
        }
        .padding(.horizontal, Spacing.xxl)
        .containerRelativeFrame(.vertical, alignment: .top) { length, _ in length }
      }
      .scrollBounceBehavior(.basedOnSize)
    }
  }

  // MARK: - Logo
  private var logo: some View {
    VStack(spacing: Spacing.xl) {
      // The app icon (the launch screen shows the same image, so the two screens flow into each other).
      Image("LaunchLogo")
        .resizable()
        .scaledToFit()
        .frame(width: 88, height: 88)
        .shadow(color: .black.opacity(0.35), radius: 12, y: 6)

      VStack(spacing: Spacing.xs) {
        Text("Dalil")
          .font(.title2.bold())
          .italic()
          .latinTracking(2)
          .textCase(.uppercase)
          .foregroundStyle(.white)

        Rectangle()
          .fill(Color.accentBrand)
          .frame(width: 48, height: 2)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Dalil")
  }
}

// MARK: - Previews
#Preview {
  WelcomeView()
    .previewEnvironment()
}
