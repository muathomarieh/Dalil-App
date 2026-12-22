//
//  WatchPlaceCard.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import SwiftUI

/// The Home place card on the wrist: photo, name, city and rating.
struct WatchPlaceCard: View {

  // MARK: - Properties
  let place: Place

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Spacer(minLength: 0)
      Text(place.name)
        .font(.headline)
        .lineLimit(2)
      HStack(spacing: Spacing.xxs) {
        if place.reviewCount > 0 {
          Image(systemName: "star.fill")
            .foregroundStyle(.yellow)
          Text(place.rating, format: .number.precision(.fractionLength(1)))
          Text(verbatim: "·")
        }
        Text(place.location.city)
          .lineLimit(1)
      }
      .font(.caption2.weight(.medium))
      .opacity(0.9)
    }
    .foregroundStyle(.white)
    .padding(Spacing.sm)
    .frame(maxWidth: .infinity, minHeight: 104, alignment: .bottomLeading)
    .background {
      PlaceImage(source: place.images.first)
        .overlay {
          LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
        }
    }
    .clipShape(RoundedRectangle(cornerRadius: Radius.md))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(place.name), \(place.location.city)")
    .accessibilityValue("Rated \(place.rating.formatted(.number.precision(.fractionLength(1)))) out of 5")
    .accessibilityAddTraits(.isButton)
  }
}

// MARK: - Previews
#Preview {
  WatchPlaceCard(place: SampleData.places[0])
}
