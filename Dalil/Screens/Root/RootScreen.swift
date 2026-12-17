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
  @State private var voiceAgent: VoiceAgentViewModel
  /// A widget link that arrived before sign-in; opened once signed in.
  @State private var pendingLink: DeepLink?
  /// Emergency from a widget while signed out: shown without the sign-in gate.
  @State private var isEmergencyPresented = false

  // MARK: - Init
  init(container: AppContainer) {
    self.container = container
    _appViewModel = State(initialValue: container.makeAppViewModel())
    _voiceAgent = State(initialValue: container.makeVoiceAgentViewModel())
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
      updateVoiceAgent()
    }
    // The voice guide listens only for a signed-in user with the app in front.
    .onChange(of: appViewModel.isAuthenticated, initial: true) {
      updateVoiceAgent()
      if appViewModel.isAuthenticated, let pendingLink { open(pendingLink) }
    }
    // Widgets keep their own copy of the places; refreshed after sign-in and each launch.
    .task(id: appViewModel.isAuthenticated) {
      guard appViewModel.isAuthenticated else { return }
      await container.widgetSnapshots.refresh()
    }
    .onOpenURL { url in
      if let link = DeepLink(url: url) {
        open(link)
      } else {
        // Google Sign-In finishes its OAuth flow through the reversed-client-id URL scheme (Info.plist).
        container.googleSignIn.handle(url)
      }
    }
    .sheet(isPresented: $isEmergencyPresented) {
      NavigationStack {
        EmergencyScreen(viewModel: container.makeEmergencyViewModel())
          .toolbar {
            ToolbarItem(placement: .cancellationAction) {
              Button("Close", systemImage: "xmark") { isEmergencyPresented = false }
            }
          }
      }
    }
    // The Apple Watch app follows the phone's account (it has no sign-in of its own).
    .task { container.watchLink.activate() }
    .onChange(of: appViewModel.isSessionResolved, initial: true) { updateWatchLink() }
    .onChange(of: appViewModel.user?.id) { updateWatchLink() }
    #if DEBUG
    .task {
      guard let question = StoreDemoLaunch.voiceQuestion else { return }
      try? await Task.sleep(for: .seconds(1))
      voiceAgent.demoAsk(question)
    }
    #endif
    // Follow the system while signed out; afterwards the user's saved theme wins.
    .preferredColorScheme(appViewModel.isAuthenticated ? (appViewModel.isDarkModeEnabled ? .dark : .light) : nil)
    .environment(appViewModel)
    .environment(voiceAgent)
    .environment(container)
  }

  private func updateVoiceAgent() {
    if appViewModel.isAuthenticated && scenePhase == .active {
      voiceAgent.activate()
    } else {
      voiceAgent.deactivate()
    }
  }

  /// Opens a widget's `dalil://` link. Emergency works signed out; the rest wait for sign-in.
  private func open(_ link: DeepLink) {
    guard appViewModel.isAuthenticated else {
      if link == .emergency {
        isEmergencyPresented = true
      } else {
        pendingLink = link
      }
      return
    }
    pendingLink = nil
    switch link {
    case .place(let id):
      appViewModel.selectedTap = .home
      appViewModel.router.popToRoot()
      appViewModel.router.push(.detail(placeId: id))
    case .emergency:
      appViewModel.router.popToRoot()
      appViewModel.router.push(.emergency)
    case .askGuide:
      // With the oryx turned off in Settings, the app just opens.
      if voiceAgent.isOryxVisible, voiceAgent.phase == .idle || voiceAgent.phase == .waitingForWakeWord {
        voiceAgent.oryxTapped()
      }
    }
  }

  private func updateWatchLink() {
    guard appViewModel.isSessionResolved else { return }
    container.watchLink.update(userId: appViewModel.user?.id)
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
          case .emergency:
            EmergencyScreen(viewModel: container.makeEmergencyViewModel())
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
    .overlay {
      if voiceAgent.isOryxVisible {
        VoiceAgentOverlay()
          .transition(.scale(scale: 0.5).combined(with: .opacity))
      }
    }
    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: voiceAgent.isOryxVisible)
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
