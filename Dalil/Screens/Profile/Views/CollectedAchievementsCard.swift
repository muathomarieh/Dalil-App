//
//  CollectedAchievementsCard.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/01/2026.
//

import SwiftUI

struct CollectedAchievementsCard: View {

  // MARK: - Properties
  let earned: [Achievement]
  let totalCount: Int
  var isLoading: Bool = false
  /// Shown when nothing is earned yet; another traveler's profile passes its own wording.
  var emptyMessage: LocalizedStringKey = "Visit places to collect your first achievement."

  // MARK: - Private Properties
  private let columns = [GridItem(.adaptive(minimum: 90), spacing: Spacing.lg)]
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.lg) {
      // The count goes under the title at accessibility text sizes.
      let header = dynamicTypeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
        : AnyLayout(HStackLayout())
      header {
        Text("Collected Achievements")
          .font(.title3.weight(.semibold))
          .foregroundStyle(.primary)
          .accessibilityAddTraits(.isHeader)

        if !dynamicTypeSize.isAccessibilitySize { Spacer() }

        Text("\(earned.count) / \(totalCount)")
          .font(.subheadline.weight(.medium))
          .monospacedDigit()
          .foregroundStyle(.secondary)
          .padding(.horizontal, Spacing.sm)
          .padding(.vertical, 6)
          .background(Capsule().fill(Color.subtleFill))
          .accessibilityLabel("\(earned.count) of \(totalCount) collected")
      }

      if earned.isEmpty {
        Group {
          if isLoading {
            ProgressView()
          } else {
            Label(emptyMessage, systemImage: "rosette")
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }
        }
        .frame(maxWidth: .infinity, minHeight: 80)
      } else {
        LazyVGrid(columns: columns, spacing: Spacing.lg) {
          ForEach(earned) { achievement in
            AchievementView(achievement: achievement)
          }
        }
      }
    }
    .padding(Spacing.xl)
    .glassMorphism()
  }
}

// MARK: - Previews
#Preview {
  CollectedAchievementsCard(earned: SampleData.achievements, totalCount: 10)
    .padding()
}
