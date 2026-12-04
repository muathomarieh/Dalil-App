//
//  PhotoChallengeCard.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct PhotoChallengeCard: View {

  // MARK: - Properties
  var onStart: () -> Void = {}

  // MARK: - Body
  var body: some View {
    Button(action: onStart) {
      VStack(alignment: .leading, spacing: Spacing.sm) {
        Text("Photo Challenge")
          .font(.cardTitle)
          .foregroundStyle(.primary)
        Text("Snap this place and let Dalil recognise it. Your first match earns \(PhotoChallengeReward.xpReward) XP!")
          .font(.subheadline.weight(.medium))
          .foregroundStyle(.secondary)
          .padding(.trailing, 72)
          .fixedSize(horizontal: false, vertical: true)

        Label("Start Challenge", systemImage: "arrow.forward")
          .labelStyle(.titleTrailingIcon)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Color.accentBrand)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding()
      .glassMorphism()
      .overlay(alignment: .topTrailing) {
        Image(.camera)
          .resizable()
          .frame(width: 80, height: 80)
          .rotationEffect(.degrees(15))
          .offset(x: -Spacing.md, y: -Spacing.xl)
          .accessibilityHidden(true)
      }
    }
    .buttonStyle(PressableButtonStyle())
    .multilineTextAlignment(.leading)
    .padding(.top, Spacing.md)
  }
}

// MARK: - Previews
#Preview {
  ZStack {
    Color.appBackground.ignoresSafeArea()
    PhotoChallengeCard()
      .padding()
  }
}
