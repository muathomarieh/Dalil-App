//
//  SellerProductRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// A listing in the seller dashboard: thumbnail, title, price, stock.
struct SellerProductRow: View {

  // MARK: - Properties
  let product: Product

  // MARK: - Body
  var body: some View {
    HStack(spacing: 14) {
      StoreImage(source: product.coverImage, symbolScale: 0.4)
        .frame(width: 64, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .opacity(product.isActive ? 1 : 0.5)

      VStack(alignment: .leading, spacing: 4) {
        Text(product.title)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.primary)
          .lineLimit(2)
        HStack(spacing: 8) {
          Text(product.price.formatted())
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(Color.accentBrand)
          Text(verbatim: "·").foregroundStyle(Color.textSecondary)
          Text(stockText)
            .font(.caption)
            .foregroundStyle(product.isSoldOut ? .red : Color.textSecondary)
        }
      }
      Spacer(minLength: 8)
      Image(systemName: "chevron.forward")
        .font(.caption.weight(.bold))
        .foregroundStyle(Color.textSecondary)
    }
    .padding(12)
    .storeCard(cornerRadius: 18)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(product.title), \(product.price.formatted()), \(stockText)\(product.isActive ? "" : String(localized: ", hidden"))")
    .accessibilityAddTraits(.isButton)
  }

  private var stockText: String {
    guard let stock = product.stock else { return product.kind == .experience ? String(localized: "Open availability") : String(localized: "Unlimited") }
    if stock == 0 { return String(localized: "Sold out") }
    return product.kind == .experience ? String(localized: "\(stock) spots") : String(localized: "\(stock) in stock")
  }
}
