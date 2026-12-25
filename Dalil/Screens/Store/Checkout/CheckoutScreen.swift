//
//  CheckoutScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Checkout for physical goods and experiences: address (if needed) → place order → pay → confirmation.
/// Paid through the external payment provider (dev: `mock`), never In-App Purchase.
struct CheckoutScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @State private var viewModel: CheckoutViewModel

  // MARK: - Init
  init(viewModel: CheckoutViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    Group {
      switch viewModel.phase {
      case .confirmed(let order):
        OrderConfirmationView(
          order: order,
          onViewOrder: {
            appViewModel.router.popToRoot()
            appViewModel.router.push(.orders)
            appViewModel.router.push(.orderDetail(orderId: order.id))
          },
          onContinue: { appViewModel.router.popToRoot() }
        )
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
      default:
        form
      }
    }
    .animation(.snappy, value: viewModel.phase)
    .background(Color.appBackground.ignoresSafeArea())
    .navigationTitle(isConfirmed ? Text(verbatim: "") : Text("Checkout"))
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarBackButtonHidden(isConfirmed || isAwaitingPayment)
    .task { await viewModel.refreshCart() }
    .alert("Checkout", isPresented: Binding(get: { viewModel.errorMessage != nil }, set: { if !$0 { viewModel.errorMessage = nil } })) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(viewModel.errorMessage ?? "")
    }
  }

  // MARK: - Form

  private var form: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 28) {
        steps

        if case .payment(let result) = viewModel.phase {
          paymentCard(result)
        } else if viewModel.requiresAddress {
          section(eyebrow: "Step 1", title: "Where should we deliver?") {
            AddressStep(viewModel: viewModel)
          }
        } else {
          Label("Experiences only — no delivery needed. Your hosts will contact you with meeting details.", systemImage: "figure.hiking")
            .font(.subheadline)
            .foregroundStyle(Color.textSecondary)
            .padding(16)
            .storeCard(cornerRadius: 18)
        }

        section(eyebrow: "Summary", title: "Your order") {
          VStack(spacing: 14) {
            ForEach(viewModel.cart.items) { item in
              OrderItemRow(
                item: OrderItem(productId: item.product.id, title: item.product.title, imageURL: item.product.coverImage,
                                unitPriceMinor: item.product.priceMinor, quantity: item.quantity, sellerId: item.product.seller?.id),
                currency: item.product.currency
              )
            }
            Divider()
            totals
          }
          .padding(16)
          .storeCard(cornerRadius: 20)
        }

        Label("Payments are processed by our licensed payment partner. Dalil never stores your card.", systemImage: "lock.shield.fill")
          .font(.caption)
          .foregroundStyle(Color.textSecondary)
      }
      .padding(Spacing.screen)
    }
    .scrollDismissesKeyboard(.interactively)
    .safeAreaInset(edge: .bottom) { primaryButton }
  }

  private var steps: some View {
    HStack(spacing: 8) {
      stepDot(1, "Details", active: true)
      Capsule().fill(isAwaitingPayment ? AnyShapeStyle(LinearGradient.coral) : AnyShapeStyle(Color.primary.opacity(0.15))).frame(height: 2)
      stepDot(2, "Payment", active: isAwaitingPayment)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(isAwaitingPayment ? "Step 2 of 2, payment" : "Step 1 of 2, details")
  }

  private func stepDot(_ number: Int, _ title: LocalizedStringKey, active: Bool) -> some View {
    HStack(spacing: 6) {
      Text(number, format: .number)
        .font(.caption.weight(.bold))
        .foregroundStyle(active ? .white : Color.textSecondary)
        .frame(width: 24, height: 24)
        .background(Circle().fill(active ? AnyShapeStyle(LinearGradient.coral) : AnyShapeStyle(Color.primary.opacity(0.1))))
      Text(title)
        .font(.caption.weight(.semibold))
        .foregroundStyle(active ? .primary : Color.textSecondary)
    }
  }

  @ViewBuilder
  private var totals: some View {
    if case .payment(let result) = viewModel.phase {
      totalRow("Subtotal", result.order.subtotal.formatted())
      totalRow("Delivery", result.order.shipping.isZero ? String(localized: "Free") : result.order.shipping.formatted())
      totalRow("Total", result.order.total.formatted(), emphasized: true)
    } else {
      totalRow("Subtotal", viewModel.cart.subtotal.formatted())
      totalRow("Delivery", viewModel.requiresAddress ? String(localized: "Calculated next") : String(localized: "None"))
    }
  }

  private func paymentCard(_ result: CheckoutResult) -> some View {
    section(eyebrow: "Step 2", title: "Payment") {
      VStack(alignment: .leading, spacing: 14) {
        HStack(spacing: 14) {
          Image(systemName: "creditcard.fill")
            .font(.title2)
            .foregroundStyle(LinearGradient.coral)
            .frame(width: 48, height: 48)
            .background(Circle().fill(Color.accentBrand.opacity(0.12)))
          VStack(alignment: .leading, spacing: 2) {
            Text("Test payment").font(.headline)
            Text("Provider: \(result.payment.provider) · no real charge")
              .font(.caption)
              .foregroundStyle(Color.textSecondary)
          }
          Spacer()
        }
        Text("Order \(result.order.number) is reserved for you. Card payments with our partner are coming soon.")
          .font(.subheadline)
          .foregroundStyle(Color.textSecondary)
        if let address = result.order.shippingAddress {
          Label(address.singleLine, systemImage: "shippingbox")
            .font(.subheadline)
        }
      }
      .padding(16)
      .storeCard(cornerRadius: 20)
    }
  }

  private var primaryButton: some View {
    Button {
      Task {
        if isAwaitingPayment { await viewModel.pay() } else { await viewModel.placeOrder() }
      }
    } label: {
      if viewModel.isWorking {
        ProgressView().tint(.white)
      } else if case .payment(let result) = viewModel.phase {
        Label("Pay \(result.order.total.formatted())", systemImage: "lock.fill")
      } else {
        Text("Continue to payment")
      }
    }
    .buttonStyle(StoreCTAButtonStyle())
    .disabled(viewModel.isWorking || viewModel.cart.isEmpty)
    .padding(.horizontal, Spacing.screen)
    .padding(.vertical, 10)
    .background(.bar)
  }

  // MARK: - Helpers

  private var isConfirmed: Bool {
    if case .confirmed = viewModel.phase { return true }
    return false
  }

  private var isAwaitingPayment: Bool {
    if case .payment = viewModel.phase { return true }
    return false
  }

  private func section<Content: View>(eyebrow: LocalizedStringKey, title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      StoreSectionTitle(eyebrow: eyebrow, title: title)
      content()
    }
  }

  private func totalRow(_ title: LocalizedStringKey, _ value: String, emphasized: Bool = false) -> some View {
    HStack {
      Text(title).font(emphasized ? .headline : .subheadline)
      Spacer()
      Text(value)
        .font(emphasized ? .headline.monospacedDigit() : .subheadline.monospacedDigit())
        .foregroundStyle(emphasized ? .primary : Color.textSecondary)
    }
    .accessibilityElement(children: .combine)
  }
}

// MARK: - Address Step
/// On its own: once errors show, the address is checked on every keystroke, and that shouldn't redraw the order.
private struct AddressStep: View {

  // MARK: - Properties
  @Bindable var viewModel: CheckoutViewModel

  // MARK: - Body
  var body: some View {
    AddressForm(address: $viewModel.address, issues: viewModel.addressIssues)
  }
}

// MARK: - Previews
#Preview {
  let container = PreviewContainer.make()
  NavigationStack {
    CheckoutScreen(viewModel: container.makeCheckoutViewModel(defaultFullName: "Muath Omarieh"))
  }
  .previewEnvironment(container)
  .preferredColorScheme(.dark)
}
