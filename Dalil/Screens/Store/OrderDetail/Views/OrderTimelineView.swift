//
//  OrderTimelineView.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Vertical status timeline: placed → confirmed → shipped → delivered, or a terminal cancelled / refunded state.
struct OrderTimelineView: View {

  // MARK: - Properties
  let status: OrderStatus
  let isDeliverable: Bool

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
        HStack(alignment: .top, spacing: 14) {
          VStack(spacing: 0) {
            ZStack {
              Circle()
                .fill(isReached(step) ? AnyShapeStyle(LinearGradient.coral) : AnyShapeStyle(Color.primary.opacity(0.1)))
                .frame(width: 32, height: 32)
              Image(systemName: isReached(step) ? step.symbolName : "circle")
                .font(.caption.weight(.bold))
                .foregroundStyle(isReached(step) ? .white : Color.textSecondary)
            }
            .overlay {
              if step == status && !status.isTerminal {
                Circle().strokeBorder(Color.accentBrand.opacity(0.4), lineWidth: 6).frame(width: 44, height: 44)
              }
            }
            if index < steps.count - 1 {
              Rectangle()
                .fill(isReached(steps[index + 1]) ? AnyShapeStyle(LinearGradient.coral) : AnyShapeStyle(Color.hairline))
                .frame(width: 2, height: 30)
            }
          }

          VStack(alignment: .leading, spacing: 2) {
            Text(title(for: step))
              .font(.subheadline.weight(isReached(step) ? .semibold : .regular))
              .foregroundStyle(isReached(step) ? .primary : Color.textSecondary)
            if step == status {
              Text(caption)
                .font(.caption)
                .foregroundStyle(Color.textSecondary)
            }
          }
          .padding(.top, 6)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(isReached(step) ? "Done" : "Pending")
      }
    }
  }

  // MARK: - Helpers

  private var steps: [OrderStatus] {
    let happy: [OrderStatus] = isDeliverable ? OrderStatus.timeline : [.pendingPayment, .paid, .delivered]
    if status.isCancelledOrRefunded { return [.pendingPayment, status] }
    return happy
  }

  private func isReached(_ step: OrderStatus) -> Bool {
    if status.isCancelledOrRefunded { return true }
    guard let current = steps.firstIndex(of: status), let index = steps.firstIndex(of: step) else { return false }
    return index <= current
  }

  private func title(for step: OrderStatus) -> String {
    switch step {
    case .pendingPayment: return String(localized: "Order placed")
    case .delivered where !isDeliverable: return String(localized: "Completed")
    default: return step.title
    }
  }

  private var caption: String {
    switch status {
    case .pendingPayment: return String(localized: "Waiting for payment to go through.")
    case .paid: return isDeliverable ? String(localized: "The maker is preparing your order.") : String(localized: "Your hosts have your booking.")
    case .shipped: return String(localized: "On its way to you.")
    case .delivered: return isDeliverable ? String(localized: "Delivered. Enjoy!") : String(localized: "Hope you loved it!")
    case .cancelled: return String(localized: "This order was cancelled. Any payment is returned.")
    case .refunded: return String(localized: "Refunded to your original payment method.")
    }
  }
}
