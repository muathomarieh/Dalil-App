//
//  OrderItemRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// One line of a placed order: thumbnail, title, quantity × unit price.
struct OrderItemRow: View {

  // MARK: - Properties
  let item: OrderItem
  let currency: String

  // MARK: - Body
  var body: some View {
    HStack(spacing: 12) {
      StoreImage(source: item.imageURL, symbolScale: 0.4)
        .frame(width: 56, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

      VStack(alignment: .leading, spacing: 3) {
        Text(item.title)
          .font(.subheadline.weight(.semibold))
          .lineLimit(2)
        Text("\(item.quantity) × \(Money(minorUnits: item.unitPriceMinor, currency: currency).formatted())")
          .font(.caption)
          .foregroundStyle(Color.secondaryText)
      }
      Spacer(minLength: 8)
      Text(Money(minorUnits: item.unitPriceMinor * item.quantity, currency: currency).formatted())
        .font(.subheadline.weight(.semibold).monospacedDigit())
    }
    .accessibilityElement(children: .combine)
  }
}
