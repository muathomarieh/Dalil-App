//
//  MainScreen.swift
//  CPGAA
//
//  Created by Muath Omarieh on 01/02/2026.
//

import SwiftUI

struct MainScreen: View {
  
  @Environment(AppViewModel.self) private var appVM
  
  // MARK: - Body
  var body: some View {
    @Bindable var appVM = appVM
    
    TabView(selection: $appVM.selectedTap) {
      
      Tab(value: .home) {
        HomeExplorerScreen()
      } label: {
        Image(systemName: "house.fill")
        
      }
      
      Tab(value: .community) {
        CommunityScreen()
      } label: {
        Image(systemName: "person.3.fill")
      }
      
      Tab(value: .store) {
        StoreScreen()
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
    .environment(DependencyContainer.shared.makeAppViewModel())
}

enum NavTabs: Hashable {
  case home, community, store, profile, search
}

