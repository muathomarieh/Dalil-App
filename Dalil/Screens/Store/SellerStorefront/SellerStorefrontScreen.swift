//
//  SellerStorefrontScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// A maker's shop: cover, logo, verified seal, rating, story and their listings.
struct SellerStorefrontScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @State private var viewModel: SellerStorefrontViewModel

  private let columns = [GridItem(.adaptive(minimum: 156, maximum: 260), spacing: 16, alignment: .top)]

  // MARK: - Init
  init(viewModel: SellerStorefrontViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    Group {
      if let seller = viewModel.seller {
        content(seller)
      } else if let error = viewModel.errorMessage {
        StoreStateView(kind: .error(message: error), actionTitle: "Try again") { Task { await viewModel.load() } }
          .frame(maxHeight: .infinity)
      } else {
        StoreStateView(kind: .loading()).frame(maxHeight: .infinity)
      }
    }
    .background(Color.appBackground.ignoresSafeArea())
    .navigationBarTitleDisplayMode(.inline)
    .toolbarBackground(.hidden, for: .navigationBar)
    .task { await viewModel.load() }
  }

  // MARK: - Content

  private func content(_ seller: SellerProfile) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        StoreImage(source: seller.coverURL, symbolScale: 0.25)
          .frame(height: 260)
          .overlay { LinearGradient(colors: [.clear, Color.appBackground], startPoint: .center, endPoint: .bottom) }

        VStack(alignment: .leading, spacing: 16) {
          StoreImage(source: seller.logoURL, symbolScale: 0.45)
            .frame(width: 96, height: 96)
            .clipShape(Circle())
            .padding(4)
            .background(Circle().fill(Color.appBackground))
            .overlay(Circle().strokeBorder(LinearGradient.coral, lineWidth: 3))
            .shadow(color: .black.opacity(0.3), radius: 10, y: 6)
            .padding(.top, -70)

          VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
              Text(seller.storeName)
                .font(.storeDisplay(.title, weight: .bold))
                .accessibilityAddTraits(.isHeader)
              if seller.isVerified {
                VerifiedSeal().font(.title3)
              }
            }
            ViewThatFits(in: .horizontal) {
              HStack(spacing: 12) { meta(seller) }
              VStack(alignment: .leading, spacing: 6) { meta(seller) }
            }
          }

          if !seller.bio.isEmpty {
            Text(seller.bio)
              .font(.system(.body, design: .serif))
              .italic()
              .foregroundStyle(Color.textSecondary)
              .fixedSize(horizontal: false, vertical: true)
          }

          if viewModel.availableKinds.count > 1 {
            Picker("Show", selection: Binding(get: { viewModel.kindFilter }, set: { viewModel.kindFilter = $0 })) {
              Text("All").tag(ProductKind?.none)
              ForEach(viewModel.availableKinds) { kind in
                Text(kind.pluralTitle).tag(Optional(kind))
              }
            }
            .pickerStyle(.segmented)
            .padding(.top, 4)
          }

          products
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.bottom, 32)
      }
    }
    .scrollIndicators(.hidden)
    .ignoresSafeArea(edges: .top)
    .refreshable { await viewModel.load() }
  }

  @ViewBuilder
  private func meta(_ seller: SellerProfile) -> some View {
    if seller.reviewCount > 0 {
      RatingLabel(rating: seller.rating, reviewCount: seller.reviewCount)
    }
    Label(seller.city, systemImage: "mappin.and.ellipse")
      .font(.caption)
      .foregroundStyle(Color.textSecondary)
    Label("\(seller.productCount) listings", systemImage: "square.grid.2x2")
      .font(.caption)
      .foregroundStyle(Color.textSecondary)
    Label("Since \(seller.createdAt.formatted(.dateTime.year()))", systemImage: "calendar")
      .font(.caption)
      .foregroundStyle(Color.textSecondary)
  }

  @ViewBuilder
  private var products: some View {
    if viewModel.products.isEmpty {
      StoreStateView(kind: .empty(symbol: "shippingbox", title: "No listings yet", message: "This maker is preparing their first pieces."))
    } else {
      LazyVGrid(columns: columns, spacing: 22) {
        ForEach(viewModel.products) { product in
          Button { appViewModel.router.push(.product(id: product.id)) } label: { ProductCard(product: product, showsSeller: false) }
            .buttonStyle(PressableButtonStyle())
            .task { await viewModel.loadMoreIfNeeded(after: product) }
        }
      }
      .padding(.top, 8)
    }
  }
}

// MARK: - Previews
#Preview {
  let container = PreviewContainer.make()
  NavigationStack {
    SellerStorefrontScreen(viewModel: container.makeSellerStorefrontViewModel(sellerId: "seller-silver-house"))
  }
  .previewEnvironment(container)
  .preferredColorScheme(.dark)
}
