//
//  FeaturedCarousel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Full-bleed hero cards that snap into place, with a soft scale as they leave the centre.
struct FeaturedCarousel: View {

  // MARK: - Properties
  let products: [Product]
  let displayPrice: (Product) -> String?
  let isOwned: (Product) -> Bool
  let onSelect: (Product) -> Void

  @State private var currentId: String?

  // MARK: - Body
  var body: some View {
    VStack(spacing: 14) {
      ScrollView(.horizontal) {
        LazyHStack(spacing: 14) {
          ForEach(products) { product in
            Button { onSelect(product) } label: {
              FeaturedCard(product: product, price: displayPrice(product), isOwned: isOwned(product))
            }
            .buttonStyle(PressableButtonStyle())
            .containerRelativeFrame(.horizontal) { width, _ in width * 0.86 }
            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
              content
                .scaleEffect(phase.isIdentity ? 1 : 0.94)
                .opacity(phase.isIdentity ? 1 : 0.75)
            }
            .id(product.id)
          }
        }
        .scrollTargetLayout()
      }
      .scrollTargetBehavior(.viewAligned)
      .scrollPosition(id: $currentId)
      .scrollIndicators(.hidden)
      .contentMargins(.horizontal, 20, for: .scrollContent)

      pageDots
    }
  }

  private var pageDots: some View {
    HStack(spacing: 6) {
      ForEach(products) { product in
        let isCurrent = product.id == (currentId ?? products.first?.id)
        Capsule()
          .fill(isCurrent ? Color.accentBrand : Color.primary.opacity(0.2))
          .frame(width: isCurrent ? 20 : 6, height: 6)
      }
    }
    .animation(.snappy, value: currentId)
    .accessibilityHidden(true)
  }
}

/// One hero card: photo, gradient scrim, kind eyebrow, serif title, maker and price.
private struct FeaturedCard: View {

  // MARK: - Properties
  let product: Product
  let price: String?
  let isOwned: Bool

  @ScaledMetric(relativeTo: .title) private var height: CGFloat = 420

  // MARK: - Body
  var body: some View {
    StoreImage(source: product.coverImage, symbolScale: 0.3)
      .frame(height: min(height, 520))
      .overlay { LinearGradient.gradientOverlay }
      .overlay(alignment: .topLeading) {
        HStack(spacing: 6) {
          Image(systemName: product.kind.symbolName)
          Text(product.isDigital ? "Dalil exclusive" : "Featured \(product.kind.title.lowercased())")
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(.white)
        .padding(.horizontal, 12).padding(.vertical, 7)
        .glassEffect(.regular.tint(.black.opacity(0.15)), in: Capsule())
        .padding(16)
      }
      .overlay(alignment: .bottomLeading) { caption }
      .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
      .shadow(color: .black.opacity(0.25), radius: 18, y: 10)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("\(product.title), \(subtitle), \(isOwned ? String(localized: "Owned") : priceText)")
      .accessibilityAddTraits(.isButton)
  }

  private var caption: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(product.title)
        .font(.storeDisplay(.title, weight: .bold))
        .foregroundStyle(.white)
        .lineLimit(3)
        .multilineTextAlignment(.leading)
      Text(subtitle)
        .font(.subheadline)
        .foregroundStyle(.white.opacity(0.85))
        .lineLimit(1)

      HStack {
        if isOwned {
          OwnedBadge()
        } else {
          Text(priceText)
            .font(.headline.monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(LinearGradient.coral))
        }
        Spacer()
        RatingLabel(rating: product.rating, reviewCount: product.reviewCount)
          .padding(.horizontal, 10).padding(.vertical, 6)
          .glassEffect(.regular, in: Capsule())
      }
      .padding(.top, 4)
    }
    .padding(Spacing.screen)
  }

  private var subtitle: String {
    product.isDigital ? String(localized: "By Dalil · \(product.category.title)") : [product.seller?.storeName, product.city].compactMap { $0 }.joined(separator: " · ")
  }

  private var priceText: String {
    if let price { return price }
    return product.kind == .experience ? String(localized: "from \(product.price.formatted())") : product.price.formatted()
  }
}

// MARK: - Previews
#Preview {
  FeaturedCarousel(products: Array(CommerceSampleData.products.prefix(3)), displayPrice: { _ in nil }, isOwned: { _ in false }, onSelect: { _ in })
    .background(Color.appBackground)
}
