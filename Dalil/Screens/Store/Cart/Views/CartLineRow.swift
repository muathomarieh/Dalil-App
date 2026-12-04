//
//  CartLineRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// One cart line: thumbnail, title, unit price, quantity stepper and line total.
struct CartLineRow: View {

  // MARK: - Properties
  let item: CartItem
  let onQuantityChange: (Int) -> Void

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  // MARK: - Body
  var body: some View {
    HStack(alignment: .top, spacing: 14) {
      StoreImage(source: item.product.coverImage, symbolScale: 0.4)
        .frame(width: 84, height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

      VStack(alignment: .leading, spacing: 6) {
        Text(item.product.title)
          .font(.subheadline.weight(.semibold))
          .lineLimit(3)
        Text(detail)
          .font(.caption)
          .foregroundStyle(Color.textSecondary)

        let layout = dynamicTypeSize.isAccessibilitySize
          ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
          : AnyLayout(HStackLayout())
        layout {
          QuantityStepper(
            value: item.quantity,
            range: 0...item.product.maxOrderQuantity,
            unit: item.product.kind == .experience ? .guests : .items,
            onChange: onQuantityChange
          )
          if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 4) }
          Text(item.lineTotal.formatted())
            .font(.subheadline.weight(.bold).monospacedDigit())
            .contentTransition(.numericText())
        }
        .padding(.top, 4)
      }
    }
    .padding(.vertical, 6)
  }

  private var detail: String {
    let unit = item.product.price.formatted()
    switch item.product.kind {
    case .experience:
      let perPerson = String(localized: "\(unit) per person")
      return item.product.city.map { "\(perPerson) · \($0)" } ?? perPerson
    default:
      return item.product.isLowStock
        ? String(localized: "\(unit) each · only \(item.product.stock ?? 0) left")
        : String(localized: "\(unit) each")
    }
  }
}
