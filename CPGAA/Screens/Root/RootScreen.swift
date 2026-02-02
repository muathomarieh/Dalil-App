//
//  RootScreen.swift
//  CPGAA
//
//  Created by Muath Omarieh on 02/02/2026.
//

import SwiftUI

struct RootScreen: View {
  
  @State private var router = AppRouter()

  var body: some View {
    NavigationStack(path: $router.path) {
      MainScreen()
//        .navigationDestination(for: Route.self) { route in
//          switch route {
//          case .detail(let id):
//          case .settings:
//          }
//        }
    }
  }
}

// MARK: - Previews
#Preview("RootScreen - Dark Mode") {
  RootScreen()
    .preferredColorScheme(.dark)
}

#Preview("RootScreen - Light Mode") {
  RootScreen()
    .preferredColorScheme(.light)
}
