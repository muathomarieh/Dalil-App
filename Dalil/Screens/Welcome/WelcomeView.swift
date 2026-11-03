//
//  WelcomeView.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/01/2026.
//

import SwiftUI

struct WelcomeView: View {

  // MARK: - Private Properties
  @Environment(AppContainer.self) private var container
  @Environment(\.dismiss) private var dismiss
  @State private var userType: UserType?

  // MARK: - Body
  var body: some View {
    ZStack {
      ImageBackGroundView(image: .gateForPetra)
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

          VStack(spacing: Spacing.md) {
            Button {
              userType = .Traveler
            } label: {
              Label("Continue as Traveler", systemImage: "arrow.right")
                .labelStyle(.titleTrailingIcon)
            }

            Button {
              userType = .Business
            } label: {
              Label("Continue as Business", systemImage: "arrow.right")
                .labelStyle(.titleTrailingIcon)
            }
          }
          .buttonStyle(RoundedGradientButtonStyle())
          .padding(.bottom, Spacing.xxxl)
        }
        .padding(.horizontal, Spacing.xxl)
        .containerRelativeFrame(.vertical, alignment: .top) { length, _ in length }
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .overlay(alignment: .topTrailing) {
      Button {
        dismiss()
      } label: {
        Image(systemName: "xmark")
          .font(.headline)
          .foregroundStyle(.white)
          .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
          .background(.black.opacity(0.3), in: Circle())
      }
      .accessibilityLabel("Close")
      .padding(.horizontal, Spacing.md)
    }
    .fullScreenCover(item: $userType) { userType in
      AuthenticationScreen(viewModel: container.makeAuthViewModel(selectedUserType: userType))
    }
  }

  // MARK: - Logo
  private var logo: some View {
    VStack(spacing: Spacing.xl) {
      Circle()
        .fill(Color.button)
        .frame(width: 64, height: 64)
        .shadow(color: Color.accentBrand.opacity(0.3), radius: 8)
        .overlay(
          Image(systemName: "location.north.circle.fill")
            .font(.largeTitle)
            .foregroundStyle(.white)
        )

      VStack(spacing: Spacing.xs) {
        Text("Dalil")
          .font(.title2.bold())
          .italic()
          .tracking(2)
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
