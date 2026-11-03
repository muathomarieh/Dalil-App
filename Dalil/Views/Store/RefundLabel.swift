//
//  RefundLabel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// "Refund pending" / "Refunded" next to an order's status, used by buyer and seller order screens.
struct RefundLabel: View {

  // MARK: - Properties
  let title: String
  /// `true` once the money is back with the buyer.
  let isSettled: Bool

  // MARK: - Body
  var body: some View {
    Label(title, systemImage: isSettled ? "checkmark.circle.fill" : "arrow.uturn.backward.circle")
      .font(.caption.weight(.semibold))
      .foregroundStyle(isSettled ? Color.green : Color.orange)
      .accessibilityLabel(title)
  }
}

#Preview {
  VStack(spacing: 12) {
    RefundLabel(title: RefundStatus.required.title, isSettled: false)
    RefundLabel(title: RefundStatus.refunded.title, isSettled: true)
  }
  .padding()
}
