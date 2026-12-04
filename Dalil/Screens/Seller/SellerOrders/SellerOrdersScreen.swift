//
//  SellerOrdersScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Orders to fulfil: filter by status, mark shipped (with tracking), delivered / completed, or cancel.
struct SellerOrdersScreen: View {

  // MARK: - Private Properties
  @State private var viewModel: SellerOrdersViewModel
  @State private var shippingOrder: SellerOrder?
  @State private var cancellingOrder: SellerOrder?
  @State private var trackingNumber = ""

  // MARK: - Init
  init(viewModel: SellerOrdersViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    VStack(spacing: 0) {
      filters
      Group {
        if viewModel.isLoading {
          StoreStateView(kind: .loading("Fetching orders…"))
        } else if let error = viewModel.errorMessage, viewModel.orders.isEmpty {
          StoreStateView(kind: .error(message: error), actionTitle: "Try again") { Task { await viewModel.load() } }
        } else if viewModel.orders.isEmpty {
          StoreStateView(kind: .empty(symbol: "tray", title: "No orders here", message: "New orders appear as soon as buyers pay."))
        } else {
          list
        }
      }
      .frame(maxHeight: .infinity)
    }
    .background(Color.appBackground.ignoresSafeArea())
    .navigationTitle("Orders")
    .navigationBarTitleDisplayMode(.inline)
    .task { await viewModel.load() }
    .sensoryFeedback(.success, trigger: viewModel.updateCount)
    .alert("Mark as shipped", isPresented: Binding(get: { shippingOrder != nil }, set: { if !$0 { shippingOrder = nil } })) {
      TextField("Tracking number (optional)", text: $trackingNumber)
        .textInputAutocapitalization(.characters)
      Button("Cancel", role: .cancel) {}
      Button("Mark shipped") {
        if let order = shippingOrder {
          let tracking = trackingNumber
          Task { await viewModel.update(order, to: .shipped, trackingNumber: tracking) }
        }
      }
    } message: {
      Text("The buyer will see the tracking number on their order.")
    }
    .alert("Orders", isPresented: Binding(get: { viewModel.message != nil }, set: { if !$0 { viewModel.message = nil } })) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(viewModel.message ?? "")
    }
  }

  // MARK: - Subviews

  private var filters: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 8) {
        ForEach(SellerOrdersViewModel.filters, id: \.self) { status in
          let isSelected = status == viewModel.statusFilter
          Button {
            withAnimation(.snappy) { viewModel.statusFilter = status }
          } label: {
            Text(status.map { $0 == .paid ? String(localized: "To fulfil") : $0.title } ?? String(localized: "All"))
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(isSelected ? .white : .primary)
              .padding(.horizontal, 14).padding(.vertical, 9)
              .background {
                if isSelected {
                  Capsule().fill(LinearGradient.coral)
                } else {
                  Capsule().strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                }
              }
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
      }
      .padding(.horizontal, Spacing.screen)
      .padding(.vertical, 10)
    }
    .scrollIndicators(.hidden)
  }

  private var list: some View {
    ScrollView {
      LazyVStack(spacing: 16) {
        ForEach(viewModel.orders) { order in
          SellerOrderCard(
            order: order,
            isUpdating: viewModel.updatingOrderId == order.id,
            onShip: {
              trackingNumber = ""
              shippingOrder = order
            },
            onDeliver: { Task { await viewModel.update(order, to: .delivered) } },
            onCancel: { cancellingOrder = order }
          )
          // On the order's own card, so the iOS 26 popover points at it.
          .confirmationDialog("Cancel this order?", isPresented: Binding(
            get: { cancellingOrder?.id == order.id },
            set: { if !$0 { cancellingOrder = nil } }
          ), titleVisibility: .visible) {
            Button("Cancel order", role: .destructive) {
              Task { await viewModel.update(order, to: .cancelled) }
            }
          } message: {
            Text("Stock is returned and the buyer is refunded by the payment partner.")
          }
          .task { await viewModel.loadMoreIfNeeded(after: order) }
        }
        if viewModel.isLoadingMore {
          ProgressView().tint(Color.accentBrand).padding()
        }
      }
      .padding(Spacing.screen)
    }
    .refreshable { await viewModel.load() }
  }
}

// MARK: - Previews
#Preview {
  let container = PreviewContainer.makeSeller()
  NavigationStack {
    SellerOrdersScreen(viewModel: container.makeSellerOrdersViewModel())
  }
  .previewEnvironment(container)
  .preferredColorScheme(.dark)
}
