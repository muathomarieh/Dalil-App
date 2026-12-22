//
//  CityCard.swift
//  Dalil
//
//  Created by Muath Omarieh on 05/02/2026.
//

import SwiftUI

struct CityCard: View {

  // MARK: - Properties
  let place: Place

  // MARK: - Body
  var body: some View {
    HStack(alignment: .bottom) {
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text(place.name)
          .font(.title2.bold())
        Text(place.subtitle)
          .font(.subheadline)
          .opacity(0.9)
      }
      .foregroundStyle(.white)
      .multilineTextAlignment(.leading)

      Spacer(minLength: Spacing.sm)

      Image(systemName: "chevron.forward")
        .font(.headline)
        .foregroundStyle(.white)
        .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
        .background(Circle().fill(Color.accentBrand).shadow(radius: 4, x: 0, y: 4))
    }
    .padding(Spacing.md)
    .frame(maxWidth: .infinity, minHeight: 200, alignment: .bottomLeading)
    .background {
      PlaceImage(source: place.images.first)
        .overlay {
          LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
        }
    }
    .overlay(alignment: .topTrailing) {
      // A site nobody has reviewed shows no stars rather than a misleading 0.0.
      if place.reviewCount > 0 {
        RatingView(rating: place.rating)
          .padding(Spacing.md)
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: Radius.lg))
    .shadow(color: .black.opacity(0.2), radius: 10, y: 5)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(place.name), \(place.subtitle)")
    .accessibilityValue(place.reviewCount > 0 ? String(localized: "Rated \(place.rating.formatted(.number.precision(.fractionLength(1)))) out of 5") : String())
    .accessibilityAddTraits(.isButton)
  }
}

struct RatingView: View {

  // MARK: - Properties
  let rating: Double

  // MARK: - Body
  var body: some View {
    Label {
      Text(rating, format: .number.precision(.fractionLength(1)))
        .fontWeight(.semibold)
        .foregroundStyle(.primary)
    } icon: {
      Image(systemName: "star.fill")
        .foregroundStyle(.yellow)
    }
    .labelStyle(.titleAndIcon)
    .font(.caption)
    .padding(.horizontal, Spacing.xs)
    .padding(.vertical, Spacing.xxs)
    .glassMorphism(cornerRadius: Radius.sm)
    .accessibilityLabel("Rated \(rating.formatted(.number.precision(.fractionLength(1)))) out of 5")
  }
}

// MARK: - Previews
#Preview {
  CityCard(place: SampleData.places[0])
    .padding()
}
