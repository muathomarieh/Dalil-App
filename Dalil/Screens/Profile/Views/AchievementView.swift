//
//  AchievementView.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/01/2026.
//

import SwiftUI

/// Round badge for one earned achievement.
struct AchievementView: View {

  // MARK: - Properties
  let achievement: Achievement

  // MARK: - Body
  var body: some View {
    VStack(spacing: Spacing.sm) {
      badge
        .frame(width: 70, height: 70)
        .clipShape(.circle)
        .frame(width: 90, height: 90)
        .glassEffect(.clear, in: .circle)
        .overlay(Circle().stroke(achievement.rarity.color.opacity(0.6), lineWidth: 1.5))

      Text(achievement.title)
        .font(.subheadline.weight(.medium))
        .foregroundStyle(Color.textPrimary)
        .multilineTextAlignment(.center)
        .lineLimit(2)
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(achievement.title), \(achievement.rarity.title)")
    .accessibilityHint(achievement.description)
  }

  // MARK: - Helpers
  @ViewBuilder
  private var badge: some View {
    if let url = URL(string: achievement.imageURL), url.scheme != nil {
      CachedImage(url: url, maxPixelSize: 300) { phase in
        if let image = phase.image {
          image.resizable().scaledToFill()
        } else {
          symbol
        }
      }
    } else {
      symbol
    }
  }

  private var symbol: some View {
    Image(systemName: "rosette")
      .font(.largeTitle)
      .foregroundStyle(.white)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(achievement.rarity.color.gradient)
  }
}

private extension Achievement.AchievementRarity {
  var color: Color {
    switch self {
    case .common: return .teal
    case .rare: return .blue
    case .epic: return .purple
    case .legendary: return .orangePrime
    }
  }
}

// MARK: - Previews
#Preview {
  HStack {
    ForEach(SampleData.achievements) { AchievementView(achievement: $0) }
  }
  .padding()
}
