//
//  TopSellerBubble.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Seller logo in a coral ring with name and city, like a story bubble.
struct TopSellerBubble: View {

  // MARK: - Properties
  let seller: SellerProfile

  @ScaledMetric(relativeTo: .caption) private var diameter: CGFloat = 76

  // MARK: - Body
  var body: some View {
    VStack(spacing: 8) {
      StoreImage(source: seller.logoURL, symbolScale: 0.42)
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .padding(3)
        .overlay(Circle().strokeBorder(LinearGradient.coral, lineWidth: 2.5))
        .overlay(alignment: .bottomTrailing) {
          if seller.isVerified {
            VerifiedSeal()
              .font(.title3)
              .background(Circle().fill(Color.appBackground).padding(2))
          }
        }

      VStack(spacing: 2) {
        Text(seller.storeName)
          .font(.caption.weight(.semibold))
          .foregroundStyle(.primary)
          .lineLimit(2, reservesSpace: true)
          .multilineTextAlignment(.center)
        Text(seller.city)
          .font(.caption2)
          .foregroundStyle(Color.textSecondary)
      }
    }
    .frame(width: diameter + 26)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(seller.storeName), \(seller.city)\(seller.isVerified ? String(localized: ", verified") : "")")
    .accessibilityAddTraits(.isButton)
  }
}

// MARK: - Previews
#Preview {
  HStack {
    ForEach(CommerceSampleData.sellers.prefix(3)) { TopSellerBubble(seller: $0) }
  }
  .padding()
  .background(Color.appBackground)
}
