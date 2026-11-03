//
//  ProductPurchaseBar.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Sticky bottom bar: price on the left, the primary action on the right.
struct ProductPurchaseBar: View {

  enum Action: Equatable {
    case addToCart(isEnabled: Bool, justAdded: Bool)
    case buy
    case owned(canOpen: Bool)
    case soldOut
  }

  // MARK: - Properties
  let priceText: String
  let caption: String?
  let action: Action
  let isWorking: Bool
  let onPrimary: () -> Void

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  // MARK: - Body
  var body: some View {
    let layout = dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
      : AnyLayout(HStackLayout(spacing: 16))

    layout {
      VStack(alignment: .leading, spacing: 2) {
        Text(priceText)
          .font(.title3.weight(.bold).monospacedDigit())
          .foregroundStyle(.primary)
          .contentTransition(.numericText())
        if let caption {
          Text(caption)
            .font(.caption)
            .foregroundStyle(Color.textSecondary)
        }
      }
      .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, alignment: .leading)
      .layoutPriority(1)

      Button(action: onPrimary) {
        ZStack {
          if isWorking {
            ProgressView().tint(.white)
          } else {
            label.transition(.blurReplace)
          }
        }
        .animation(.snappy, value: action)
      }
      .buttonStyle(StoreCTAButtonStyle(prominent: isProminent))
      .disabled(!isEnabled || isWorking)
    }
    .padding(.horizontal, Spacing.screen)
    .padding(.vertical, 14)
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
    .padding(.horizontal, 12)
    .padding(.bottom, 6)
  }

  // MARK: - Helpers

  @ViewBuilder
  private var label: some View {
    switch action {
    case .addToCart(_, let justAdded):
      if justAdded {
        Label("Added", systemImage: "checkmark")
      } else {
        Label("Add to cart", systemImage: "bag.badge.plus")
      }
    case .buy:
      Label("Buy", systemImage: "lock.open.fill")
    case .owned(let canOpen):
      Label(canOpen ? "Open" : "Owned", systemImage: canOpen ? "arkit" : "checkmark.seal.fill")
    case .soldOut:
      Text("Unavailable")
    }
  }

  private var isEnabled: Bool {
    switch action {
    case .addToCart(let isEnabled, let justAdded): return isEnabled && !justAdded
    case .buy: return true
    case .owned(let canOpen): return canOpen
    case .soldOut: return false
    }
  }

  private var isProminent: Bool {
    if case .owned = action { return false }
    return true
  }
}
