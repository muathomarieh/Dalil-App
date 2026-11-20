//
//  ExperienceCard.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Wide card for "Experiences near you": landscape photo, city + rating chips, title, per-person price.
struct ExperienceCard: View {

  // MARK: - Properties
  let product: Product

  @ScaledMetric(relativeTo: .headline) private var width: CGFloat = 270

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      StoreImage(source: product.coverImage, symbolScale: 0.36)
        .frame(height: 180)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(alignment: .topLeading) {
          if let city = product.city {
            Label(city, systemImage: "mappin.and.ellipse")
              .font(.caption.weight(.semibold))
              .padding(.horizontal, 10).padding(.vertical, 6)
              .glassEffect(.regular, in: Capsule())
              .padding(10)
          }
        }
        .overlay(alignment: .topTrailing) {
          RatingLabel(rating: product.rating, reviewCount: product.reviewCount, compact: true)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .glassEffect(.regular, in: Capsule())
            .padding(10)
        }

      VStack(alignment: .leading, spacing: 4) {
        Text(product.title)
          .font(.headline)
          .foregroundStyle(.primary)
          .lineLimit(2, reservesSpace: true)
          .multilineTextAlignment(.leading)
        Text(product.seller?.storeName ?? "")
          .font(.caption)
          .foregroundStyle(Color.textSecondary)
          .lineLimit(1)
        HStack(spacing: 4) {
          Text(product.price.formatted())
            .font(.subheadline.weight(.bold).monospacedDigit())
            .foregroundStyle(Color.accentBrand)
          Text("/ person")
            .font(.caption)
            .foregroundStyle(Color.textSecondary)
        }
      }
      .padding(.horizontal, 4)
    }
    .storeCardSurface(cornerRadius: 30)
    .frame(width: min(width, 340))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(product.title), \(product.city ?? ""), \(product.price.formatted()) per person, rated \(product.rating.formatted(.number.precision(.fractionLength(1))))")
    .accessibilityAddTraits(.isButton)
  }
}

// MARK: - Previews
#Preview {
  ExperienceCard(product: CommerceSampleData.products[0])
    .padding()
    .background(Color.appBackground)
}
