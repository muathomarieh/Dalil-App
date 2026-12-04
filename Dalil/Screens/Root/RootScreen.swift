//
//  RootScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/02/2026.
//

import SwiftUI

struct RootScreen: View {

  // MARK: - Properties
  let container: AppContainer

  // MARK: - Private Properties
  @Environment(\.scenePhase) private var scenePhase
  @State private var appViewModel: AppViewModel

  // MARK: - Init
  init(container: AppContainer) {
    self.container = container
    _appViewModel = State(initialValue: container.makeAppViewModel())
  }

  // MARK: - Body
  var body: some View {
    // Sign-in is required: nothing but the welcome flow is reachable without an account.
    Group {
      if appViewModel.isAuthenticated {
        mainStack
      } else if appViewModel.isSessionResolved {
        WelcomeView()
      } else {
        // Restoring a stored session (e.g. launched offline with no cached account yet).
        ProgressView()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(Color(.systemBackground))
      }
    }
    #if DEBUG
    .fullScreenCover(isPresented: .constant(StoreDemoLaunch.screen != nil)) {
      switch StoreDemoLaunch.screen {
      case "welcome": WelcomeView()
      case "auth": AuthenticationScreen(viewModel: container.makeAuthViewModel(selectedUserType: .Traveler))
      case "ai": AIChatScreen(viewModel: container.makeAIChatViewModel())
      default: EmptyView()
      }
    }
    #endif
    .onChange(of: scenePhase) { _, phase in
      // Back from the background (or the network came back): finish an offline session restore.
      if phase == .active { Task { await appViewModel.sceneDidBecomeActive() } }
    }
    // Follow the system while signed out; afterwards the user's saved theme wins.
    .preferredColorScheme(appViewModel.isAuthenticated ? (appViewModel.isDarkModeEnabled ? .dark : .light) : nil)
    .environment(appViewModel)
    .environment(container)
  }

  // MARK: - Main Stack
  private var mainStack: some View {
    @Bindable var appViewModel = appViewModel

    return NavigationStack(path: $appViewModel.router.path) {
      MainScreen()
        .navigationDestination(for: Route.self) { route in
          switch route {
          case .settings:
            SettingsScreen()
          case .bugReport:
            BugReportScreen(viewModel: container.makeBugReportViewModel())
          case .photoCredits:
            PhotoCreditsScreen()
          case .detail(let placeId):
            DetailsScreen(viewModel: container.makeDetailsViewModel(placeId: placeId))
          case .arExperience(let placeId):
            ARExperienceScreen(viewModel: container.makeARExperienceViewModel(placeId: placeId))
          case .profile:
            ProfileScreen(viewModel: container.makeProfileViewModel(), isPushed: true)
          case .addPost:
            AddPostScreen(viewModel: container.makeAddPostViewModel())
          case .aiChat(let placeId, let placeName):
            AIChatScreen(viewModel: container.makeAIChatViewModel(placeId: placeId, placeName: placeName))
          case .product(let id):
            ProductDetailScreen(viewModel: container.makeProductDetailViewModel(productId: id))
          case .sellerStorefront(let sellerId):
            SellerStorefrontScreen(viewModel: container.makeSellerStorefrontViewModel(sellerId: sellerId))
          case .cart:
            CartScreen(viewModel: container.makeCartViewModel())
          case .checkout:
            CheckoutScreen(viewModel: container.makeCheckoutViewModel(defaultFullName: appViewModel.user?.displayName))
          case .orders:
            OrdersScreen(viewModel: container.makeOrdersViewModel())
          case .orderDetail(let orderId):
            OrderDetailScreen(viewModel: container.makeOrderDetailViewModel(orderId: orderId))
          case .sellerHub:
            SellerHubScreen(viewModel: container.makeSellerHubViewModel())
          case .productEditor(let productId):
            AddEditProductScreen(viewModel: container.makeProductEditorViewModel(productId: productId))
          case .sellerOrders:
            SellerOrdersScreen(viewModel: container.makeSellerOrdersViewModel())
          }
        }
    }
  }
}

// MARK: - Previews
#Preview("RootScreen - Dark Mode") {
  RootScreen(container: PreviewContainer.make())
    .preferredColorScheme(.dark)
}

#Preview("RootScreen - Light Mode") {
  RootScreen(container: PreviewContainer.make())
    .preferredColorScheme(.light)
}
