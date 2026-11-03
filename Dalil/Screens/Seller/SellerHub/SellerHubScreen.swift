//
//  SellerHubScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Business sellers' dashboard: onboarding when there's no shop yet, otherwise stats, listings and orders.
struct SellerHubScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @State private var viewModel: SellerHubViewModel

  private let statColumns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

  // MARK: - Init
  init(viewModel: SellerHubViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    Group {
      if !appViewModel.isAuthenticated {
        SignInPromptView(title: "Sign in to sell on Dalil", message: "Business accounts can open a shop, list handmade goods and host experiences.")
      } else {
        hubContent(viewModel: viewModel)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.appBackground.ignoresSafeArea())
    .navigationTitle("Seller hub")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      if viewModel.state == .ready && appViewModel.isAuthenticated {
        ToolbarItem(placement: .primaryAction) {
          Button { appViewModel.router.push(.productEditor(productId: nil)) } label: {
            Label("New listing", systemImage: "plus")
          }
        }
      }
    }
    .task(id: appViewModel.isAuthenticated) {
      if appViewModel.isAuthenticated { await viewModel.load() }
    }
    .alert("Seller hub", isPresented: Binding(get: { viewModel.message != nil }, set: { if !$0 { viewModel.message = nil } })) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(viewModel.message ?? "")
    }
  }

  @ViewBuilder
  private func hubContent(viewModel: SellerHubViewModel) -> some View {
    @Bindable var viewModel = viewModel
    Group {
      switch viewModel.state {
      case .loading:
        StoreStateView(kind: .loading("Opening your shop…"))
      case .failed(let message):
        StoreStateView(kind: .error(message: message), actionTitle: "Try again") { Task { await viewModel.load() } }
      case .onboarding:
        SellerOnboardingForm(draft: $viewModel.draft, issues: viewModel.draftIssues, isSaving: viewModel.isSaving) {
          Task { await viewModel.createStore() }
        }
      case .ready:
        dashboard(listingFilter: $viewModel.listingFilter)
      }
    }
  }

  // MARK: - Dashboard

  private func dashboard(listingFilter: Binding<SellerHubViewModel.ListingFilter>) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 28) {
        if let profile = viewModel.profile {
          Button { appViewModel.router.push(.sellerStorefront(sellerId: profile.id)) } label: { shopHeader(profile) }
            .buttonStyle(PressableButtonStyle())
        }

        LazyVGrid(columns: statColumns, spacing: 12) {
          SellerStatTile(symbol: "banknote.fill", value: viewModel.stats.revenueThisMonth.formatted(), title: "Revenue this month", isHighlighted: true)
          SellerStatTile(symbol: "tray.full.fill", value: "\(viewModel.stats.openOrders)", title: "Open orders")
          SellerStatTile(symbol: "square.grid.2x2.fill", value: "\(viewModel.stats.activeProducts)", title: "Active listings")
          SellerStatTile(symbol: "eye.slash.fill", value: "\(viewModel.stats.inactiveProducts)", title: "Hidden listings")
        }

        HStack(spacing: 12) {
          Button { appViewModel.router.push(.sellerOrders) } label: {
            Label("Orders", systemImage: "shippingbox.fill")
          }
          .buttonStyle(StoreCTAButtonStyle(prominent: false))
          Button { appViewModel.router.push(.productEditor(productId: nil)) } label: {
            Label("New listing", systemImage: "plus")
          }
          .buttonStyle(StoreCTAButtonStyle())
        }

        VStack(alignment: .leading, spacing: 14) {
          StoreSectionTitle(eyebrow: "Your shop", title: "Listings")
          Picker("Listings", selection: listingFilter) {
            ForEach(SellerHubViewModel.ListingFilter.allCases) { Text($0.title).tag($0) }
          }
          .pickerStyle(.segmented)

          if viewModel.visibleProducts.isEmpty {
            StoreStateView(kind: .empty(
              symbol: viewModel.listingFilter == .active ? "plus.square.dashed" : "eye.slash",
              title: viewModel.listingFilter == .active ? "No active listings" : "Nothing hidden",
              message: viewModel.listingFilter == .active ? "Add your first piece or experience — good photos sell." : "Listings you hide appear here."
            ))
          } else {
            LazyVStack(spacing: 12) {
              ForEach(viewModel.visibleProducts) { product in
                Button { appViewModel.router.push(.productEditor(productId: product.id)) } label: { SellerProductRow(product: product) }
                  .buttonStyle(PressableButtonStyle())
                  .contextMenu {
                    Button(product.isActive ? "Hide listing" : "Show listing", systemImage: product.isActive ? "eye.slash" : "eye") {
                      Task { await viewModel.setActive(!product.isActive, for: product) }
                    }
                  }
                  .accessibilityAction(named: product.isActive ? "Hide listing" : "Show listing") {
                    Task { await viewModel.setActive(!product.isActive, for: product) }
                  }
                  .task { await viewModel.loadMoreIfNeeded(after: product) }
              }
            }
          }
        }
      }
      .padding(Spacing.screen)
    }
    .refreshable { await viewModel.load() }
  }

  private func shopHeader(_ profile: SellerProfile) -> some View {
    HStack(spacing: 14) {
      StoreImage(source: profile.logoURL, symbolScale: 0.45)
        .frame(width: 60, height: 60)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(LinearGradient.coral, lineWidth: 2))
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          Text(profile.storeName)
            .font(.storeDisplay(.title3, weight: .bold))
            .foregroundStyle(.primary)
            .multilineTextAlignment(.leading)
          if profile.isVerified { VerifiedSeal() }
        }
        Text(profile.isVerified ? "Verified seller · \(profile.city)" : "Verification pending · \(profile.city)")
          .font(.caption)
          .foregroundStyle(Color.textSecondary)
      }
      Spacer()
      Text("View shop")
        .font(.caption.weight(.semibold))
        .foregroundStyle(Color.accentBrand)
    }
    .padding(16)
    .storeCard(cornerRadius: 22)
  }
}

// MARK: - Previews
#Preview("Seller hub") {
  let container = PreviewContainer.makeSeller()
  NavigationStack {
    SellerHubScreen(viewModel: container.makeSellerHubViewModel())
  }
  .previewEnvironment(container)
  .preferredColorScheme(.dark)
}
