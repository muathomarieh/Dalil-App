//
//  ProductCard.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Imagery-first grid card: 4:5 photo, kind badge, title, maker / city, price and rating.
struct ProductCard: View {

  // MARK: - Properties
  let product: Product
  var isOwned = false
  /// App Store price for digital items, when known.
  var displayPrice: String? = nil
  /// Hide the maker's name where it's implied (their own storefront).
  var showsSeller = true

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Color.clear
        .aspectRatio(4 / 5, contentMode: .fit)
        .overlay { StoreImage(source: product.coverImage) }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(alignment: .topLeading) {
          badge.padding(10)
        }

      VStack(alignment: .leading, spacing: 4) {
        Text(product.title)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.primary)
          // Always two lines tall so cards in the same grid row match in height.
          .lineLimit(2, reservesSpace: true)
          .multilineTextAlignment(.leading)

        Text(subtitle)
          .font(.caption)
          .foregroundStyle(Color.textSecondary)
          .lineLimit(1)

        ViewThatFits(in: .horizontal) {
          HStack {
            priceText
            Spacer(minLength: 4)
            RatingLabel(rating: product.rating, reviewCount: product.reviewCount, compact: true)
          }
          priceText
        }
        .padding(.top, 2)
      }
      .padding(.horizontal, 2)
    }
    .storeCardSurface(cornerRadius: 26)
    .contentShape(Rectangle())
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityText)
    .accessibilityAddTraits(.isButton)
  }

  // MARK: - Subviews

  @ViewBuilder
  private var badge: some View {
    if isOwned {
      OwnedBadge()
    } else if product.isSoldOut {
      Text("Sold out")
        .font(.caption2.weight(.bold))
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(.black.opacity(0.6), in: Capsule())
        .foregroundStyle(.white)
    } else if product.kind != .physical {
      Label(product.category.title, systemImage: product.category.symbolName)
        .font(.caption2.weight(.bold))
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .glassEffect(.regular, in: Capsule())
    }
  }

  private var priceText: some View {
    Text(priceString)
      .font(.subheadline.weight(.bold).monospacedDigit())
      .foregroundStyle(Color.accentBrand)
      .lineLimit(1)
  }

  // MARK: - Helpers

  private var priceString: String {
    if let displayPrice { return displayPrice }
    return product.kind == .experience ? String(localized: "from \(product.price.formatted())") : product.price.formatted()
  }

  private var subtitle: String {
    if product.isDigital { return String(localized: "By Dalil") }
    return [showsSeller ? product.seller?.storeName : nil, product.city].compactMap { $0 }.joined(separator: " · ")
  }

  private var accessibilityText: String {
    var parts = [product.title, subtitle, priceString]
    if isOwned { parts.append(String(localized: "Owned")) }
    if product.isSoldOut { parts.append(String(localized: "Sold out")) }
    return parts.joined(separator: ", ")
  }
}

// MARK: - Previews
#Preview {
  LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 20) {
    ForEach(CommerceSampleData.products.prefix(4)) { product in
      ProductCard(product: product)
    }
  }
  .padding()
  .background(Color.appBackground)
}
