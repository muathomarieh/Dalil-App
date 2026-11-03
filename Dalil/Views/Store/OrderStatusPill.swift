//
//  OrderStatusPill.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Coloured capsule for an `OrderStatus`, used by buyer and seller order screens.
struct OrderStatusPill: View {

  // MARK: - Properties
  let status: OrderStatus

  // MARK: - Body
  var body: some View {
    Label(status.title, systemImage: status.symbolName)
      .font(.caption.weight(.semibold))
      .foregroundStyle(tint)
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
      .background(Capsule().fill(tint.opacity(0.14)))
      .accessibilityLabel("Status: \(status.title)")
  }

  private var tint: Color {
    switch status {
    case .pendingPayment: return .orange
    case .paid: return .accentBrand
    case .shipped: return .blue
    case .delivered: return .green
    case .cancelled, .refunded: return .secondary
    }
  }
}
