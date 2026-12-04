//
//  SellerRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// "Sold by" card linking to the seller's storefront.
struct SellerRow: View {

  // MARK: - Properties
  let seller: SellerSummary

  // MARK: - Body
  var body: some View {
    HStack(spacing: 14) {
      StoreImage(source: seller.logoURL, symbolScale: 0.45)
        .frame(width: 52, height: 52)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(LinearGradient.coral, lineWidth: 2))

      VStack(alignment: .leading, spacing: 3) {
        Eyebrow(text: "Sold by", color: Color.textSecondary)
        HStack(spacing: 6) {
          Text(seller.storeName)
            .font(.headline)
            .foregroundStyle(.primary)
            .multilineTextAlignment(.leading)
          if seller.isVerified { VerifiedSeal() }
        }
      }

      Spacer(minLength: 8)

      Text("Visit shop")
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Color.accentBrand)
      Image(systemName: "chevron.forward")
        .font(.caption.weight(.bold))
        .foregroundStyle(Color.accentBrand)
    }
    .padding(16)
    .storeCard(cornerRadius: 20)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Sold by \(seller.storeName)\(seller.isVerified ? String(localized: ", verified") : ""). Visit shop")
    .accessibilityAddTraits(.isButton)
  }
}
