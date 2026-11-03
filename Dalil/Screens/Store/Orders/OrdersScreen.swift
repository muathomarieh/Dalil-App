//
//  OrdersScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// The buyer's order history.
struct OrdersScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @State private var viewModel: OrdersViewModel

  // MARK: - Init
  init(viewModel: OrdersViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    Group {
      if !appViewModel.isAuthenticated {
        SignInPromptView(title: "Sign in to track orders", message: "See delivery updates and bookings for everything you've bought on Dalil.")
      } else if viewModel.isLoading {
        StoreStateView(kind: .loading("Fetching your orders…"))
      } else if let error = viewModel.errorMessage, viewModel.orders.isEmpty {
        StoreStateView(kind: .error(message: error), actionTitle: "Try again") { Task { await viewModel.load() } }
      } else if viewModel.orders.isEmpty {
        StoreStateView(
          kind: .empty(symbol: "shippingbox", title: "No orders yet", message: "When you buy a souvenir or book an experience, it shows up here."),
          actionTitle: "Explore the souq"
        ) { appViewModel.router.popToRoot() }
      } else {
        list
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.appBackground.ignoresSafeArea())
    .navigationTitle("My orders")
    .navigationBarTitleDisplayMode(.large)
    .task(id: appViewModel.isAuthenticated) {
      if appViewModel.isAuthenticated { await viewModel.load() }
    }
  }

  private var list: some View {
    ScrollView {
      LazyVStack(spacing: 16) {
        ForEach(viewModel.orders) { order in
          Button { appViewModel.router.push(.orderDetail(orderId: order.id)) } label: { OrderCard(order: order) }
            .buttonStyle(PressableButtonStyle())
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
  let container = PreviewContainer.make()
  NavigationStack {
    OrdersScreen(viewModel: container.makeOrdersViewModel())
  }
  .previewEnvironment(container)
  .preferredColorScheme(.dark)
}
