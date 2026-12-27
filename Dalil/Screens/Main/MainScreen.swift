//
//  MainScreen.swift
//  Dalil
//
//  Created by Muath Omarieh on 01/02/2026.
//

import SwiftUI

struct MainScreen: View {

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appVM
  @Environment(AppContainer.self) private var container

  // MARK: - Body
  var body: some View {
    @Bindable var appVM = appVM

    TabView(selection: $appVM.selectedTap) {
      Tab("Explore", systemImage: "house.fill", value: .home) {
        HomeExplorerScreen(viewModel: container.makeHomeViewModel())
      }

      Tab("Community", systemImage: "person.3.fill", value: .community) {
        CommunityScreen(viewModel: container.makeCommunityViewModel())
      }

      // The Store is switched off for now (its code, backend and tests stay). Uncomment to bring it back.
      // Tab("Store", systemImage: "storefront.fill", value: .store) {
      //   StoreScreen(viewModel: container.makeStoreViewModel())
      // }

      Tab("Profile", systemImage: "person.fill", value: .profile) {
        ProfileScreen(viewModel: container.makeProfileViewModel())
      }

      Tab("Ask Dalil", systemImage: "bubble.left.and.text.bubble.right.fill", value: .chat) {
        AIChatScreen(viewModel: container.makeAIChatViewModel(), isTab: true)
      }
    }
    .tint(Color.accentBrand)
    .tabBarMinimizeBehavior(.onScrollDown)
    .toolbar(.hidden, for: .navigationBar)
    #if DEBUG
    .task { openDemoRoutesOnce() }
    #endif
  }

  #if DEBUG
  /// `DALIL_DEMO_ROUTE` (StoreDemoLaunch): pushes the requested screens once, on any tab.
  private func openDemoRoutesOnce() {
    guard !StoreDemoLaunch.didOpenRoutes, appVM.router.path.isEmpty else { return }
    StoreDemoLaunch.didOpenRoutes = true
    for route in StoreDemoLaunch.routes {
      appVM.router.push(route)
    }
  }
  #endif
}

// MARK: - Previews
#Preview {
  MainScreen()
    .previewEnvironment()
}

enum NavTabs: Hashable {
  case home, community, store, profile, chat
}
