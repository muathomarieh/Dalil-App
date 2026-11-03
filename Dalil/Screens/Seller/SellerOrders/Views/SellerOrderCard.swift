//
//  SellerOrderCard.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// A seller's slice of an order with fulfilment actions.
struct SellerOrderCard: View {

  // MARK: - Properties
  let order: SellerOrder
  let isUpdating: Bool
  let onShip: () -> Void
  let onDeliver: () -> Void
  let onCancel: () -> Void

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 2) {
          Text(order.number).font(.headline.monospaced())
          Text("\(order.buyerName) · \(order.createdAt.formatted(.relative(presentation: .named)))")
            .font(.caption)
            .foregroundStyle(Color.textSecondary)
        }
        Spacer(minLength: 8)
        VStack(alignment: .trailing, spacing: 6) {
          OrderStatusPill(status: order.status)
          if let refund = order.refundLabel {
            RefundLabel(title: refund, isSettled: order.refundStatus == .refunded)
          }
        }
      }

      VStack(spacing: 12) {
        ForEach(order.items) { OrderItemRow(item: $0, currency: order.currency) }
      }

      if let address = order.shippingAddress {
        Label {
          VStack(alignment: .leading, spacing: 2) {
            /// A deleted buyer's address keeps only city and country.
            if !address.fullName.isEmpty {
              Text(address.fullName).font(.subheadline.weight(.semibold))
            }
            Text(address.singleLine).font(.caption).foregroundStyle(Color.textSecondary)
            if !address.phone.isEmpty {
              Text(address.phone).font(.caption).foregroundStyle(Color.textSecondary)
            }
          }
        } icon: {
          Image(systemName: "shippingbox.fill").foregroundStyle(Color.accentBrand)
        }
      }

      if let tracking = order.trackingNumber {
        Label("Tracking \(tracking)", systemImage: "barcode.viewfinder")
          .font(.caption.monospaced())
          .foregroundStyle(Color.textSecondary)
          .textSelection(.enabled)
      }

      HStack {
        Text("Your share").font(.subheadline)
        Spacer()
        Text(order.subtotal.formatted()).font(.headline.monospacedDigit())
      }

      if !order.allowedTransitions.isEmpty {
        actions
      }
    }
    .padding(16)
    .storeCard(cornerRadius: 22)
    .overlay {
      if isUpdating {
        RoundedRectangle(cornerRadius: 22).fill(.ultraThinMaterial)
        ProgressView().tint(Color.accentBrand)
      }
    }
  }

  private var actions: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 10) { actionButtons }
      VStack(spacing: 10) { actionButtons }
    }
  }

  @ViewBuilder
  private var actionButtons: some View {
    if order.allowedTransitions.contains(.shipped) {
      Button(action: onShip) { Label("Mark shipped", systemImage: "shippingbox") }
        .buttonStyle(StoreCTAButtonStyle())
    }
    if order.allowedTransitions.contains(.delivered) {
      Button(action: onDeliver) {
        Label(order.needsShipping ? "Delivered" : "Mark completed", systemImage: "checkmark.circle")
      }
      .buttonStyle(StoreCTAButtonStyle(prominent: order.allowedTransitions.contains(.shipped) ? false : true))
    }
    if order.allowedTransitions.contains(.cancelled) {
      Button(role: .destructive, action: onCancel) { Text("Cancel") }
        .font(.subheadline.weight(.semibold))
        .frame(minHeight: Layout.minTapTarget)
        .padding(.horizontal, 8)
    }
  }
}
