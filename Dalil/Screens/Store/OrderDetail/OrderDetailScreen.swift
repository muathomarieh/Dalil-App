//
//  OrderDetailScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// One order: status timeline, items, delivery address and totals.
struct OrderDetailScreen: View {

  // MARK: - Private Properties
  @State private var viewModel: OrderDetailViewModel

  // MARK: - Init
  init(viewModel: OrderDetailViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    Group {
      if let order = viewModel.order {
        content(order)
      } else if let error = viewModel.errorMessage {
        StoreStateView(kind: .error(message: error), actionTitle: "Try again") { Task { await viewModel.load() } }
      } else {
        StoreStateView(kind: .loading())
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.appBackground.ignoresSafeArea())
    .navigationTitle(viewModel.order?.number ?? String(localized: "Order"))
    .navigationBarTitleDisplayMode(.inline)
    .task { await viewModel.load() }
  }

  private func content(_ order: Order) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        VStack(alignment: .leading, spacing: 6) {
          Eyebrow(text: "Placed \(order.createdAt.formatted(date: .long, time: .omitted))")
          Text(order.status.title)
            .font(.storeDisplay(.title, weight: .bold))
            .accessibilityAddTraits(.isHeader)
          if let refund = order.refundLabel {
            RefundLabel(title: refund, isSettled: order.refundPendingMinor == 0)
          }
        }

        OrderTimelineView(status: order.status, isDeliverable: order.shippingAddress != nil)
          .padding(18)
          .frame(maxWidth: .infinity, alignment: .leading)
          .storeCard(cornerRadius: 22)

        card(title: "Items") {
          VStack(spacing: 14) {
            ForEach(order.items) { OrderItemRow(item: $0, currency: order.currency) }
          }
        }

        if let address = order.shippingAddress {
          card(title: "Delivery to") {
            VStack(alignment: .leading, spacing: 4) {
              if !address.fullName.isEmpty {
                Text(address.fullName).font(.headline)
              }
              Text(address.singleLine).font(.subheadline).foregroundStyle(Color.textSecondary)
              if !address.phone.isEmpty {
                Text(address.phone).font(.subheadline).foregroundStyle(Color.textSecondary)
              }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
        }

        card(title: "Payment") {
          VStack(spacing: 10) {
            row("Subtotal", order.subtotal.formatted())
            row("Delivery", order.shipping.isZero ? String(localized: "None") : order.shipping.formatted())
            Divider()
            row("Total", order.total.formatted(), emphasized: true)
            if order.refundPendingMinor > 0 {
              row("Refund pending", order.refundPending.formatted())
            }
          }
        }
      }
      .padding(Spacing.screen)
    }
    .refreshable { await viewModel.load() }
  }

  private func card<Content: View>(title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Eyebrow(text: title)
      content()
    }
    .padding(18)
    .storeCard(cornerRadius: 22)
  }

  private func row(_ title: LocalizedStringKey, _ value: String, emphasized: Bool = false) -> some View {
    HStack {
      Text(title).font(emphasized ? .headline : .subheadline)
      Spacer()
      Text(value).font(emphasized ? .headline.monospacedDigit() : .subheadline.monospacedDigit())
    }
    .accessibilityElement(children: .combine)
  }
}

// MARK: - Previews
#Preview {
  let container = PreviewContainer.make()
  NavigationStack {
    OrderDetailScreen(viewModel: container.makeOrderDetailViewModel(orderId: "9b7e3d10-55c2-4a1f-8e6b-2c4d9f0a7b12"))
  }
  .previewEnvironment(container)
  .preferredColorScheme(.dark)
}
