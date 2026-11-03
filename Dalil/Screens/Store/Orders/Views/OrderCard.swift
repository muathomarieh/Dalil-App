//
//  OrderCard.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Summary card for one order: number, date, status, thumbnails and total.
struct OrderCard: View {
  let order: Order

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 2) {
          Text(order.number)
            .font(.headline.monospaced())
            .foregroundStyle(.primary)
          Text(order.createdAt.formatted(date: .abbreviated, time: .shortened))
            .font(.caption)
            .foregroundStyle(Color.textSecondary)
        }
        Spacer(minLength: 8)
        VStack(alignment: .trailing, spacing: 6) {
          OrderStatusPill(status: order.status)
          if order.refundPendingMinor > 0 {
            RefundLabel(title: RefundStatus.required.title, isSettled: false)
          }
        }
      }

      HStack(spacing: -12) {
        ForEach(order.items.prefix(4)) { item in
          StoreImage(source: item.imageURL, symbolScale: 0.4)
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.mediumSlate, lineWidth: 3))
        }
        if order.items.count > 4 {
          Text("+\(order.items.count - 4)")
            .font(.caption.weight(.bold))
            .frame(width: 52, height: 52)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.subtleFill))
        }
        Spacer()
        VStack(alignment: .trailing, spacing: 2) {
          Text("\(order.itemCount) item\(order.itemCount == 1 ? "" : "s")")
            .font(.caption)
            .foregroundStyle(Color.textSecondary)
          Text(order.total.formatted())
            .font(.headline.monospacedDigit())
            .foregroundStyle(.primary)
        }
      }
    }
    .padding(16)
    .storeCard(cornerRadius: 22)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Order \(order.number), \(order.status.title), \(order.itemCount) items, total \(order.total.formatted()), placed \(order.createdAt.formatted(date: .abbreviated, time: .omitted))")
    .accessibilityAddTraits(.isButton)
  }
}
