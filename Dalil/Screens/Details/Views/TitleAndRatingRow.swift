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

  // MARK: - Private Properties
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(verbatim: "\(place.name) - \(place.subtitle)")
        .font(.screenTitle)
        .foregroundStyle(.primary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)

      // The category goes under the rating at accessibility text sizes.
      let layout = dynamicTypeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
        : AnyLayout(HStackLayout(spacing: Spacing.xxs))
      // Without reviews only the category is shown: a 0.0 rating would read as a bad one.
      if place.reviewCount > 0 {
        layout {
          HStack(spacing: Spacing.xxs) {
            Image(systemName: "star.fill")
              .foregroundStyle(.orange)
            Text(place.rating, format: .number.precision(.fractionLength(1)))
              .font(.headline)
              .foregroundStyle(.primary)
          }
          Text("(\(place.reviewCount.compactFormatted) reviews) · \(place.category.title)")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rated \(place.rating.formatted(.number.precision(.fractionLength(1)))) from \(place.reviewCount) reviews, \(place.category.title)")
      } else {
        Text(place.category.title)
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
    }
  }
}

// MARK: - Previews
#Preview {
  TitleAndRatingRow(place: SampleData.places[0])
    .padding()
}
