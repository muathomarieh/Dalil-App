//
//  AboutSectionView.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct AboutSectionView: View {

  // MARK: - Properties
  let place: Place
  /// "Listen" control; hidden when `nil` or when the place has no narration.
  var narration: NarrationViewModel? = nil
  var onStartChallenge: () -> Void = {}

  // MARK: - Body
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Spacing.lg) {
        VStack(alignment: .leading, spacing: Spacing.md) {
          if let narration, narration.isAvailable {
            NarrationControl(viewModel: narration)
            Divider()
          }
          ExpandableText(text: place.description, lineLimit: 3)
        }
        .padding()
        .glassMorphism(shadowRadius: 0)

        if !place.keyFacts.isEmpty {
          KeyFactsSection(facts: place.keyFacts)
        }

        PhotoChallengeCard(onStart: onStartChallenge)
      }
      .padding(.vertical, Spacing.md)
      .padding(.bottom, Spacing.xl)
    }
    .scrollIndicators(.hidden)
  }
}

struct KeyFactsSection: View {

  // MARK: - Properties
  let facts: [String]

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      Text("Key Facts")
        .font(.sectionTitle)
        .foregroundStyle(.primary)
        .accessibilityAddTraits(.isHeader)

      ForEach(facts, id: \.self) { fact in
        Label {
          Text(fact)
            .font(.subheadline)
            .foregroundStyle(.primary)
        } icon: {
          Image(systemName: "star")
            .foregroundStyle(Color.accentBrand)
        }
      }
    }
  }
}

// MARK: - Previews
#Preview {
  AboutSectionView(place: SampleData.places[0])
    .padding()
}
