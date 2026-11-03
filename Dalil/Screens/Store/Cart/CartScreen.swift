//
//  CartScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// The bag: lines grouped by seller, steppers, swipe to remove, subtotal and checkout.
struct CartScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @State private var viewModel: CartViewModel

  // MARK: - Init
  init(viewModel: CartViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    Group {
      if !appViewModel.isAuthenticated {
        SignInPromptView(title: "Sign in to see your bag", message: "Your bag is saved to your Dalil account, so it follows you across devices.")
      } else if viewModel.isLoading {
        StoreStateView(kind: .loading("Fetching your bag…"))
      } else if let error = viewModel.loadError {
        StoreStateView(kind: .error(message: error), actionTitle: "Try again") { Task { await viewModel.load() } }
      } else if viewModel.cart.isEmpty {
        StoreStateView(
          kind: .empty(symbol: "bag", title: "Your bag is empty", message: "Handmade silver, Dead Sea minerals, nights in Wadi Rum — find something to bring home."),
          actionTitle: "Explore the souq"
        ) {
          appViewModel.selectedTap = .store
          appViewModel.router.popToRoot()
        }
      } else {
        list
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.appBackground.ignoresSafeArea())
    .navigationTitle("Your bag")
    .navigationBarTitleDisplayMode(.large)
    .task(id: appViewModel.isAuthenticated) {
      if appViewModel.isAuthenticated { await viewModel.load() }
    }
    .sensoryFeedback(.impact(weight: .light), trigger: viewModel.removalCount)
    .alert("Cart", isPresented: Binding(get: { viewModel.message != nil }, set: { if !$0 { viewModel.message = nil } })) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(viewModel.message ?? "")
    }
  }

  // MARK: - List

  private var list: some View {
    List {
      ForEach(viewModel.groups) { group in
        Section {
          ForEach(group.items) { item in
            CartLineRow(item: item) { quantity in
              Task { await viewModel.setQuantity(quantity, for: item) }
            }
            .listRowBackground(Color.mediumSlate)
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
              Button(role: .destructive) {
                Task { await viewModel.remove(item) }
              } label: {
                Label("Remove", systemImage: "trash")
              }
            }
            .accessibilityAction(named: "Remove from cart") {
              Task { await viewModel.remove(item) }
            }
          }
        } header: {
          sellerHeader(group)
        }
      }

      Section {
        summaryRow("Subtotal", value: viewModel.cart.subtotal.formatted(), isEmphasized: true)
        summaryRow("Delivery", value: viewModel.cart.containsPhysicalItems ? "Calculated at checkout" : "No delivery needed")
      }
      .listRowBackground(Color.mediumSlate)
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .refreshable { await viewModel.load() }
    .animation(.snappy, value: viewModel.cart)
    .safeAreaInset(edge: .bottom) {
      VStack(spacing: 6) {
        Button {
          appViewModel.router.push(.checkout)
        } label: {
          HStack {
            Text(viewModel.isCheckoutEnabled ? "Checkout" : "Checkout coming soon")
            Spacer()
            Text(viewModel.cart.subtotal.formatted()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
          }
        }
        .buttonStyle(StoreCTAButtonStyle())
        .disabled(!viewModel.isCheckoutEnabled)
        .accessibilityLabel(viewModel.isCheckoutEnabled
          ? "Checkout, subtotal \(viewModel.cart.subtotal.formatted())"
          : "Checkout coming soon")

        if !viewModel.isCheckoutEnabled {
          Text("Payments open soon. Your bag is saved.")
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
      }
      .padding(.horizontal, Spacing.screen)
      .padding(.vertical, 10)
      .background(.bar)
    }
  }

  private func sellerHeader(_ group: CartSellerGroup) -> some View {
    HStack(spacing: 8) {
      StoreImage(source: group.seller?.logoURL, symbolScale: 0.45)
        .frame(width: 24, height: 24)
        .clipShape(Circle())
      Text(group.seller?.storeName ?? "Dalil")
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.primary)
        .textCase(nil)
      if group.seller?.isVerified == true { VerifiedSeal().font(.caption) }
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
  }

  private func summaryRow(_ title: String, value: String, isEmphasized: Bool = false) -> some View {
    HStack {
      Text(title)
        .font(isEmphasized ? .headline : .subheadline)
      Spacer()
      Text(value)
        .font(isEmphasized ? .headline.monospacedDigit() : .subheadline)
        .foregroundStyle(isEmphasized ? .primary : Color.textSecondary)
        .multilineTextAlignment(.trailing)
    }
    .accessibilityElement(children: .combine)
  }
}

// MARK: - Previews
#Preview {
  let container = PreviewContainer.make()
  NavigationStack {
    CartScreen(viewModel: container.makeCartViewModel())
  }
  .previewEnvironment(container)
  .task {
    if let product = try? await container.commerce.store.product(id: "phys-sun-pendant") {
      try? await container.commerce.cart.add(product, quantity: 1)
    }
  }
}
