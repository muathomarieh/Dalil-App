//
//  MainScreen.swift
//  CPGAA
//
//  Created by Muath Omarieh on 01/02/2026.
//

import SwiftUI

struct MainScreen: View {
  
  @Environment(AppViewModel.self) private var appVM
  @Environment(AppContainer.self) private var container
  
  // MARK: - Body
  var body: some View {
    @Bindable var appVM = appVM
    
    TabView(selection: $appVM.selectedTap) {
      
      Tab(value: .home) {
        HomeExplorerScreen(viewModel: container.makeHomeViewModel())
      } label: {
        Image(systemName: "house.fill")
        
      }
      
      Tab(value: .community) {
        CommunityScreen()
      } label: {
        Image(systemName: "person.3.fill")
      }
      
      Tab(value: .store) {
        StoreScreen(viewModel: container.makeStoreViewModel())
      } label: {
        Image(systemName: "storefront.fill")
      }
      
      Tab(value: .profile) {
        ProfileScreen()
      } label: {
        Image(systemName: "person.fill")
      }
      
    }
    .tint(.orangePrime)
    .tabBarMinimizeBehavior(.onScrollDown)
    
  }
}

// MARK: - Previews
#Preview {
  MainScreen()
    .previewEnvironment()
}

enum NavTabs: Hashable {
  case home, community, store, profile, search
}

