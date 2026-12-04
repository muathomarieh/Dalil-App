//
//  TitleAndRatingRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct TitleAndRatingRow: View {

  // MARK: - Properties
  let place: Place

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(verbatim: "\(place.name) - \(place.subtitle)")
        .font(.screenTitle)
        .foregroundStyle(.primary)
        .accessibilityAddTraits(.isHeader)

      HStack(spacing: Spacing.xxs) {
        Image(systemName: "star.fill")
          .foregroundStyle(.orange)
        Text(place.rating, format: .number.precision(.fractionLength(1)))
          .font(.headline)
          .foregroundStyle(.primary)
        Text("(\(place.reviewCount.compactFormatted) reviews) · \(place.category.title)")
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Rated \(place.rating.formatted(.number.precision(.fractionLength(1)))) from \(place.reviewCount) reviews, \(place.category.title)")
    }
  }
}

// MARK: - Previews
#Preview {
  TitleAndRatingRow(place: SampleData.places[0])
    .padding()
}
