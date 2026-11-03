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

      Tab("Store", systemImage: "storefront.fill", value: .store) {
        StoreScreen(viewModel: container.makeStoreViewModel())
      }

      Tab("Profile", systemImage: "person.fill", value: .profile) {
        ProfileScreen(viewModel: container.makeProfileViewModel())
      }
    }
    .tint(Color.accentBrand)
    .tabBarMinimizeBehavior(.onScrollDown)
    .toolbar(.hidden, for: .navigationBar)
  }
}

// MARK: - Previews
#Preview {
  MainScreen()
    .previewEnvironment()
}

enum NavTabs: Hashable {
  case home, community, store, profile
}
