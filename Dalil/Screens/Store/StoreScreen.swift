//
//  StoreScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 07/02/2026.
//

import SwiftUI

/// The Store tab: curated home (featured, Dalil exclusives, experiences, souvenirs, top sellers)
/// and a searchable, filterable product grid.
struct StoreScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @Environment(\.requestSignIn) private var requestSignIn
  @State private var viewModel: StoreViewModel
  @State private var isFilterSheetPresented = false
  /// Global bottom of the header block and top of the filter bar; they separate once the bar pins.
  @State private var headerBottom: CGFloat = 0
  @State private var filterBarTop: CGFloat = 0

  private var isFilterBarPinned: Bool { filterBarTop > headerBottom + 0.5 }

  private let gridColumns = [GridItem(.adaptive(minimum: 156, maximum: 260), spacing: 16, alignment: .top)]

  // MARK: - Init
  init(viewModel: StoreViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  // MARK: - Body
  var body: some View {
    @Bindable var viewModel = viewModel

    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
        StoreHeader(
          cartCount: viewModel.cartCount,
          isBusiness: appViewModel.user?.userType == .Business,
          isRestoring: viewModel.isRestoring,
          onCart: { requireSignIn { push(.cart) } },
          onOrders: { requireSignIn { push(.orders) } },
          onSellerHub: { requireSignIn { push(.sellerHub) } },
          onRestore: { requireSignIn { Task { await viewModel.restorePurchases() } } }
        )
        .padding(.horizontal, Spacing.screen)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { headerBottom = $0 }

        Section {
          if viewModel.isBrowsing {
            results
          } else {
            homeContent
          }
        } header: {
          StoreFilterBar(
            searchText: $viewModel.searchText,
            filter: $viewModel.filter,
            refinementCount: viewModel.refinements.refinementCount,
            onRefine: { isFilterSheetPresented = true }
          )
          .padding(.vertical, 10)
          .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { filterBarTop = $0 }
          .background(alignment: .bottom) {
            Color.appBackground.opacity(0.94)
              .padding(.top, isFilterBarPinned ? -filterBarTop : 0)
          }
        }
      }
      .padding(.bottom, 32)
    }
    .scrollIndicators(.hidden)
    .scrollDismissesKeyboard(.immediately)
  
    .background(Color.appBackground.ignoresSafeArea())
    .toolbar(.hidden, for: .navigationBar)
    .refreshable { await viewModel.load(isSignedIn: appViewModel.isAuthenticated) }
    .task {
      await viewModel.loadIfNeeded(isSignedIn: appViewModel.isAuthenticated)
      #if DEBUG
      openDemoRoutesOnce()
      #endif
    }
    .onChange(of: appViewModel.isAuthenticated) { _, isSignedIn in
      Task { await viewModel.sessionChanged(isSignedIn: isSignedIn) }
    }
    .sheet(isPresented: $isFilterSheetPresented) {
      StoreFilterSheet(refinements: viewModel.refinements, kind: viewModel.filter.kind) { viewModel.applyRefinements($0) }
    }
    .alert("Store", isPresented: Binding(get: { viewModel.message != nil }, set: { if !$0 { viewModel.message = nil } })) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(viewModel.message ?? "")
    }
  }

  // MARK: - Home

  @ViewBuilder
  private var homeContent: some View {
    switch viewModel.homeState {
    case .idle, .loading:
      StoreStateView(kind: .loading("Opening the souq…"))
        .padding(.top, 60)
    case .failed(let message):
      StoreStateView(kind: .error(message: message), actionTitle: "Try again") {
        Task { await viewModel.load(isSignedIn: appViewModel.isAuthenticated) }
      }
      .padding(.top, 40)
    case .loaded:
      if viewModel.home.isEmpty {
        StoreStateView(kind: .empty(symbol: "storefront", title: "The souq is quiet", message: "New makers and experiences are on their way. Check back soon."))
          .padding(.top, 40)
      } else {
        VStack(alignment: .leading, spacing: 36) {
          featured
          exclusives
          experiences
          souvenirs
          topSellers
        }
        .padding(.top, 8)
      }
    }
  }

  @ViewBuilder
  private var featured: some View {
    if !viewModel.home.featured.isEmpty {
      FeaturedCarousel(
        products: viewModel.home.featured,
        displayPrice: viewModel.displayPrice(for:),
        isOwned: viewModel.isOwned,
        onSelect: { push(.product(id: $0.id)) }
      )
    }
  }

  @ViewBuilder
  private var exclusives: some View {
    if !viewModel.home.digital.isEmpty {
      VStack(alignment: .leading, spacing: 14) {
        StoreSectionTitle(eyebrow: "Only on Dalil", title: "Dalil Exclusives", actionTitle: "See all") {
          viewModel.filter = .digital
        }
        .padding(.horizontal, Spacing.screen)

        ScrollView(.horizontal) {
          LazyHStack(alignment: .top, spacing: 14) {
            ForEach(viewModel.home.digital) { product in
              Button { push(.product(id: product.id)) } label: {
                DigitalTicketCard(product: product, price: viewModel.displayPrice(for: product), isOwned: viewModel.isOwned(product))
              }
              .buttonStyle(PressableButtonStyle())
            }
          }
          .padding(.horizontal, Spacing.screen)
          .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
      }
    }
  }

  @ViewBuilder
  private var experiences: some View {
    if !viewModel.home.experiences.isEmpty {
      VStack(alignment: .leading, spacing: 14) {
        StoreSectionTitle(eyebrow: "Book with locals", title: "Experiences near you", actionTitle: "See all") {
          viewModel.filter = .experiences
        }
        .padding(.horizontal, Spacing.screen)

        ScrollView(.horizontal) {
          LazyHStack(alignment: .top, spacing: 16) {
            ForEach(viewModel.home.experiences) { product in
              Button { push(.product(id: product.id)) } label: { ExperienceCard(product: product) }
                .buttonStyle(PressableButtonStyle())
            }
          }
          .scrollTargetLayout()
          .padding(.horizontal, Spacing.screen)
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
      }
    }
  }

  @ViewBuilder
  private var souvenirs: some View {
    if !viewModel.home.souvenirs.isEmpty {
      VStack(alignment: .leading, spacing: 14) {
        StoreSectionTitle(eyebrow: "Made by hand", title: "Handmade souvenirs", actionTitle: "See all") {
          viewModel.filter = .souvenirs
        }

        LazyVGrid(columns: gridColumns, spacing: 22) {
          ForEach(viewModel.home.souvenirs.prefix(4)) { product in
            Button { push(.product(id: product.id)) } label: { ProductCard(product: product) }
              .buttonStyle(PressableButtonStyle())
          }
        }
      }
      .padding(.horizontal, Spacing.screen)
    }
  }

  @ViewBuilder
  private var topSellers: some View {
    if !viewModel.home.topSellers.isEmpty {
      VStack(alignment: .leading, spacing: 14) {
        StoreSectionTitle(eyebrow: "Meet the makers", title: "Top sellers")
          .padding(.horizontal, Spacing.screen)

        ScrollView(.horizontal) {
          LazyHStack(alignment: .top, spacing: 12) {
            ForEach(viewModel.home.topSellers) { seller in
              Button { push(.sellerStorefront(sellerId: seller.id)) } label: { TopSellerBubble(seller: seller) }
                .buttonStyle(PressableButtonStyle())
            }
          }
          .padding(.horizontal, Spacing.screen)
        }
        .scrollIndicators(.hidden)
      }
    }
  }

  // MARK: - Results

  @ViewBuilder
  private var results: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text(resultsTitle)
          .font(.storeDisplay(.title3))
        Spacer()
        Button("Clear") {
          withAnimation(.snappy) { viewModel.clearBrowsing() }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Color.accentBrand)
      }

      switch viewModel.resultsState {
      case .idle, .loading:
        StoreStateView(kind: .loading("Searching…"))
          .padding(.top, 40)
      case .failed(let message):
        StoreStateView(kind: .error(message: message), actionTitle: "Try again", action: viewModel.retryResults)
      case .loaded where viewModel.results.isEmpty:
        StoreStateView(
          kind: .empty(symbol: "magnifyingglass", title: "Nothing matches yet", message: "Try another word or remove a filter."),
          actionTitle: "Clear filters"
        ) {
          viewModel.applyRefinements(ProductQuery())
        }
      case .loaded:
        LazyVGrid(columns: gridColumns, spacing: 22) {
          ForEach(viewModel.results) { product in
            Button { push(.product(id: product.id)) } label: {
              ProductCard(product: product, isOwned: viewModel.isOwned(product), displayPrice: viewModel.displayPrice(for: product))
            }
            .buttonStyle(PressableButtonStyle())
            .task { await viewModel.loadMoreIfNeeded(after: product) }
          }
        }
        if viewModel.isLoadingMore {
          ProgressView().tint(Color.accentBrand).frame(maxWidth: .infinity).padding()
        }
      }
    }
    .padding(.horizontal, Spacing.screen)
    .padding(.top, 8)
  }

  private var resultsTitle: String {
    let search = viewModel.searchText.trimmingCharacters(in: .whitespaces)
    if !search.isEmpty { return "Results for “\(search)”" }
    return viewModel.filter == .all ? "All items" : viewModel.filter.title
  }

  // MARK: - Actions

  private func push(_ route: Route) {
    appViewModel.router.push(route)
  }

  /// Account actions (cart, orders, purchases, seller hub) ask for sign-in first.
  private func requireSignIn(then action: () -> Void) {
    guard appViewModel.isAuthenticated else {
      requestSignIn()
      return
    }
    action()
  }

  #if DEBUG
  private func openDemoRoutesOnce() {
    guard !StoreDemoLaunch.didOpenRoutes, appViewModel.router.path.isEmpty else { return }
    StoreDemoLaunch.didOpenRoutes = true
    for route in StoreDemoLaunch.routes {
      appViewModel.router.push(route)
    }
  }
  #endif
}

// MARK: - Previews
#Preview("Store - Dark") {
  let container = PreviewContainer.make()
  NavigationStack {
    StoreScreen(viewModel: container.makeStoreViewModel())
  }
  .previewEnvironment(container)
  .preferredColorScheme(.dark)
}

#Preview("Store - Light") {
  let container = PreviewContainer.make()
  NavigationStack {
    StoreScreen(viewModel: container.makeStoreViewModel())
  }
  .previewEnvironment(container)
  .preferredColorScheme(.light)
}
