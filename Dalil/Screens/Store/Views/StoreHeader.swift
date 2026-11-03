//
//  StoreHeader.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Store tab header: editorial title, account menu (orders, seller hub, restore) and the cart button.
struct StoreHeader: View {

  // MARK: - Properties
  let cartCount: Int
  let isBusiness: Bool
  let isRestoring: Bool
  let onCart: () -> Void
  let onOrders: () -> Void
  let onSellerHub: () -> Void
  let onRestore: () -> Void

  // MARK: - Body
  var body: some View {
    HStack(alignment: .center, spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Eyebrow(text: "Dalil Souq")
        Text("Made in Jordan")
          .font(.storeDisplay(.largeTitle, weight: .bold))
          .foregroundStyle(.primary)
          .lineLimit(2)
          .minimumScaleFactor(0.8)
          .accessibilityAddTraits(.isHeader)
      }

      Spacer(minLength: 8)

      Menu {
        Button("My orders", systemImage: "shippingbox", action: onOrders)
        if isBusiness {
          Button("Seller hub", systemImage: "storefront", action: onSellerHub)
        }
        Divider()
        Button(isRestoring ? "Restoring…" : "Restore purchases", systemImage: "arrow.clockwise", action: onRestore)
          .disabled(isRestoring)
      } label: {
        GlassIconLabel(systemName: isBusiness ? "storefront" : "person.crop.circle")
      }
      .accessibilityLabel(isBusiness ? "Account and seller hub" : "Account")

      Button(action: onCart) {
        GlassIconLabel(systemName: "bag")
          .overlay(alignment: .topTrailing) {
            BadgeView(count: cartCount, backgroundColor: .accentBrand)
              .offset(x: 4, y: -4)
              .contentTransition(.numericText(value: Double(cartCount)))
          }
      }
      .buttonStyle(.plain)
      .symbolEffect(.bounce, value: cartCount)
      .accessibilityLabel("Cart")
      .accessibilityValue(cartCount == 0 ? "Empty" : "\(cartCount) items")
    }
  }
}

// MARK: - Previews
#Preview {
  StoreHeader(cartCount: 3, isBusiness: true, isRestoring: false, onCart: {}, onOrders: {}, onSellerHub: {}, onRestore: {})
    .padding()
    .background(Color.appBackground)
}
