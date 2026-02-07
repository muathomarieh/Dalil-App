//
//  MainScreen.swift
//  CPGAA
//
//  Created by Muath Omarieh on 01/02/2026.
//

import SwiftUI

struct MainScreen: View {
  var body: some View {
    TabView {
      Tab {
        AuthenticationScreen()
      } label: {
        Image(systemName: "house.fill")
      }
      
      Tab {
        CitiesExplorerScreen()
      } label: {
        Image(systemName: "house.fill")
      }
      
      Tab {
        CommunityScreen()
      } label: {
        Image(systemName: "house.fill")
      }

      Tab {
        ProfileView()
      } label: {
        Image(systemName: "house.fill")
      }
      Tab {
        WelcomeView()
      } label: {
        Image(systemName: "house.fill")
      }
    }
    .tint(.orangePrime)
    
  }
}

#Preview {
  MainScreen()
}
