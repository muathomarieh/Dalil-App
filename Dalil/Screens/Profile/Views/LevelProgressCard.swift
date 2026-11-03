//
//  LevelProgressCard.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/01/2026.
//

import SwiftUI

struct LevelProgressCard: View {

  // MARK: - Properties
  let stats: UserStats
  let requiredXP: Int
  /// 0...1
  let progress: Double

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.md) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Level \(stats.level)")
            .font(.title3.weight(.semibold))
            .foregroundStyle(.primary)
          Text(stats.currentTitle)
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }

        Spacer()

        HStack(alignment: .firstTextBaseline, spacing: 2) {
          Text("\(stats.currentXP)/\(requiredXP)")
            .font(.headline)
            .monospacedDigit()
            .foregroundStyle(.primary)
          Text("XP")
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
        }
      }

      Text("\(max(requiredXP - stats.currentXP, 0)) XP to reach level \(stats.level + 1)")
        .font(.subheadline)
        .foregroundStyle(.secondary)

      Capsule()
        .fill(Color.subtleFill)
        .frame(height: 12)
        .overlay(alignment: .leading) {
          GeometryReader { geometry in
            Capsule()
              .fill(LinearGradient.coral)
              .frame(width: geometry.size.width * progress)
          }
        }
    }
    .padding(Spacing.xl)
    .glassMorphism()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Level \(stats.level), \(stats.currentTitle)")
    .accessibilityValue("\(stats.currentXP) of \(requiredXP) XP")
  }
}

// MARK: - Previews
#Preview {
  LevelProgressCard(stats: SampleData.traveler.stats, requiredXP: 400, progress: 0.6)
    .padding()
}
