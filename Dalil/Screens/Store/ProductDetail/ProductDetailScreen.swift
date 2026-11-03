//
//  ProductDetailScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Product page: gallery, title / price / rating, seller, details and a sticky purchase bar.
/// Physical goods and experiences go to the cart; Dalil digital items are bought with In-App Purchase.
struct ProductDetailScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @State private var viewModel: ProductDetailViewModel
  @State private var isSignInPresented = false
  @State private var showsAddedConfirmation = false

  // MARK: - Init
  init(viewModel: ProductDetailViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    Group {
      if let product = viewModel.product {
        content(product)
      } else if let error = viewModel.loadError {
        StoreStateView(kind: .error(message: error), actionTitle: "Try again") {
          Task { await viewModel.load() }
        }
        .frame(maxHeight: .infinity)
      } else {
        StoreStateView(kind: .loading())
          .frame(maxHeight: .infinity)
      }
    }
    .background(Color.darkSlate.ignoresSafeArea())
    .navigationBarTitleDisplayMode(.inline)
    .toolbarBackground(.hidden, for: .navigationBar)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          requireSignIn { appViewModel.router.push(.cart) }
        } label: {
          Image(systemName: "bag")
            .overlay(alignment: .topTrailing) {
              BadgeView(count: viewModel.cartCount, backgroundColor: .orangePrime)
                .offset(x: 10, y: -10)
            }
        }
        .accessibilityLabel("Cart")
        .accessibilityValue("\(viewModel.cartCount) items")
      }
    }
    .task { await viewModel.load() }
    .sensoryFeedback(.success, trigger: viewModel.addedToCartCount)
    .sensoryFeedback(.success, trigger: viewModel.purchaseCount)
    .signInPrompt(isPresented: $isSignInPresented, reason: signInReason)
    .alert("Store", isPresented: Binding(get: { viewModel.message != nil }, set: { if !$0 { viewModel.message = nil } })) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(viewModel.message ?? "")
    }
    .onChange(of: viewModel.addedToCartCount) {
      showsAddedConfirmation = true
      Task {
        try? await Task.sleep(for: .seconds(1.6))
        showsAddedConfirmation = false
      }
    }
  }

  // MARK: - Content

  private func content(_ product: Product) -> some View {
    ScrollView {
      VStack(spacing: 0) {
        ProductGallery(images: product.imageURLs)

        VStack(alignment: .leading, spacing: 24) {
          header(product)
          kindDetails(product)
          if let seller = product.seller {
            Button { appViewModel.router.push(.sellerStorefront(sellerId: seller.id)) } label: { SellerRow(seller: seller) }
              .buttonStyle(PressableButtonStyle())
          }
          VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: "About")
            ExpandableText(text: product.description, lineLimit: 5)
          }
          paymentNote(product)
        }
        .padding(20)
        .padding(.top, 8)
        .background(
          UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous)
            .fill(Color.darkSlate)
        )
        .offset(y: -32)
        .padding(.bottom, -32)
      }
    }
    .scrollIndicators(.hidden)
    .ignoresSafeArea(edges: .top)
    .safeAreaInset(edge: .bottom) {
      ProductPurchaseBar(
        priceText: viewModel.priceText,
        caption: barCaption(product),
        action: barAction(product),
        isWorking: viewModel.isAddingToCart || viewModel.isPurchasing,
        onPrimary: { primaryAction(product) }
      )
    }
  }

  private func header(_ product: Product) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Eyebrow(text: "\(product.kind.title) · \(product.category.title)")
      Text(product.title)
        .font(.storeDisplay(.title, weight: .bold))
        .foregroundStyle(.primary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)

      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) { headerMeta(product) }
        VStack(alignment: .leading, spacing: 6) { headerMeta(product) }
      }
    }
  }

  @ViewBuilder
  private func headerMeta(_ product: Product) -> some View {
    RatingLabel(rating: product.rating, reviewCount: product.reviewCount)
    if let city = product.city {
      Label(city, systemImage: "mappin.and.ellipse")
        .font(.caption)
        .foregroundStyle(Color.secondaryText)
    }
    if viewModel.isOwned {
      OwnedBadge()
    }
  }

  @ViewBuilder
  private func kindDetails(_ product: Product) -> some View {
    switch product.kind {
    case .experience:
      HStack(spacing: 12) {
        infoTile(symbol: "mappin.circle.fill", title: "Meeting point", value: viewModel.placeName ?? product.city ?? "Shared after booking")
        infoTile(symbol: "person.2.fill", title: "Hosted by", value: product.seller?.storeName ?? "Local host")
      }
      quantityRow(product, unit: "guests", title: "Guests")

    case .physical:
      HStack(spacing: 12) {
        infoTile(symbol: product.isSoldOut ? "xmark.circle.fill" : "shippingbox.fill", title: "Stock", value: stockText(product))
        infoTile(symbol: "truck.box.fill", title: "Delivery", value: "Across Jordan")
      }
      if !product.isSoldOut {
        quantityRow(product, unit: "items", title: "Quantity")
      }

    case .digital:
      VStack(alignment: .leading, spacing: 12) {
        digitalPoint("arrow.down.circle.fill", "Instant access, yours to keep\(product.isSubscription ? " while subscribed" : "")")
        digitalPoint("wifi.slash", "Works offline once downloaded")
        digitalPoint("person.2.fill", "Restore anytime on your devices")
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .storeCard(cornerRadius: 20)
    }
  }

  private func quantityRow(_ product: Product, unit: String, title: String) -> some View {
    HStack {
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.headline)
        if viewModel.quantityInCart > 0 {
          Text("\(viewModel.quantityInCart) already in your cart")
            .font(.caption)
            .foregroundStyle(Color.secondaryText)
        }
      }
      Spacer()
      QuantityStepper(value: viewModel.quantity, range: viewModel.quantityRange, unit: unit) { viewModel.quantity = $0 }
        .disabled(!viewModel.canAddToCart)
    }
  }

  private func infoTile(symbol: String, title: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Image(systemName: symbol)
        .font(.title3)
        .foregroundStyle(LinearGradient.coral)
      Text(title)
        .font(.caption)
        .foregroundStyle(Color.secondaryText)
      Text(value)
        .font(.subheadline.weight(.semibold))
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .storeCard(cornerRadius: 18)
    .accessibilityElement(children: .combine)
  }

  private func digitalPoint(_ symbol: String, _ text: String) -> some View {
    Label {
      Text(text).font(.subheadline)
    } icon: {
      Image(systemName: symbol).foregroundStyle(Color.orangePrime)
    }
  }

  @ViewBuilder
  private func paymentNote(_ product: Product) -> some View {
    if product.isDigital {
      if product.isSubscription {
        Text("Dalil Pro renews automatically each month at the price shown unless cancelled at least 24 hours before the end of the period. Payment is charged to your Apple Account. Manage or cancel in Settings › Apple Account › Subscriptions.")
          .font(.caption)
          .foregroundStyle(Color.secondaryText)
      } else {
        Label("Purchased through the App Store with your Apple Account.", systemImage: "apple.logo")
          .font(.caption)
          .foregroundStyle(Color.secondaryText)
      }
    } else {
      Label("Paid securely at checkout to the seller through our payment partner.", systemImage: "lock.shield")
        .font(.caption)
        .foregroundStyle(Color.secondaryText)
    }
  }

  // MARK: - Purchase Bar

  private func barAction(_ product: Product) -> ProductPurchaseBar.Action {
    if product.isDigital {
      return viewModel.isOwned ? .owned(canOpen: product.category == .arTours && product.placeId != nil) : .buy
    }
    if product.isSoldOut || !product.isActive { return .soldOut }
    return .addToCart(isEnabled: viewModel.canAddToCart, justAdded: showsAddedConfirmation)
  }

  private func barCaption(_ product: Product) -> String? {
    switch product.kind {
    case .experience: return "per person"
    case .physical: return viewModel.quantity > 1 ? "× \(viewModel.quantity)" : nil
    case .digital: return viewModel.isOwned ? "In your library" : (product.isSubscription ? "Cancel anytime" : "One-time purchase")
    }
  }

  private func primaryAction(_ product: Product) {
    switch barAction(product) {
    case .owned(true):
      if let placeId = product.placeId { appViewModel.router.push(.arExperience(placeId: placeId)) }
    case .buy:
      requireSignIn { Task { await viewModel.purchase(accountId: appViewModel.user?.id) } }
    case .addToCart:
      requireSignIn { Task { await viewModel.addToCart() } }
    default:
      break
    }
  }

  // MARK: - Helpers

  private var signInReason: String {
    viewModel.product?.isDigital == true
      ? "Purchases are linked to your Dalil account so you can restore them on any device."
      : "Sign in to save items to your cart and check out."
  }

  private func requireSignIn(_ action: () -> Void) {
    guard appViewModel.isAuthenticated else {
      isSignInPresented = true
      return
    }
    action()
  }

  private func stockText(_ product: Product) -> String {
    guard let stock = product.stock else { return "Made to order" }
    if stock == 0 { return "Sold out" }
    return product.isLowStock ? "Only \(stock) left" : "In stock"
  }
}

// MARK: - Previews
#Preview("Experience - Dark") {
  let container = PreviewContainer.make()
  NavigationStack {
    ProductDetailScreen(viewModel: container.makeProductDetailViewModel(productId: "exp-rum-sunset"))
  }
  .previewEnvironment(container)
  .preferredColorScheme(.dark)
}

#Preview("Digital - Light") {
  let container = PreviewContainer.make()
  NavigationStack {
    ProductDetailScreen(viewModel: container.makeProductDetailViewModel(productId: "dig-dalil-pro"))
  }
  .previewEnvironment(container)
  .preferredColorScheme(.light)
}
