//
//  RootScreen.swift
//  CPGAA
//
//  Created by Muath Omarieh on 02/02/2026.
//

import SwiftUI

struct RootScreen: View {
  
  // MARK: - Properties
  let container: AppContainer

  // MARK: - Private Properties
  @State private var appViewModel: AppViewModel

  // MARK: - Init
  init(container: AppContainer) {
    self.container = container
    _appViewModel = State(initialValue: container.makeAppViewModel())
  }
  
  // MARK: - Body
  var body: some View {
    @Bindable var appViewModel: AppViewModel = appViewModel
    Group {
      // TODO: - Restore the auth gate (and WelcomeView below) once the backend is ready
      // if appViewModel.isAuthenticated {
        NavigationStack(path: $appViewModel.router.path) {
          MainScreen()
            .navigationDestination(for: Route.self) { route in
              switch route {
              case .settings:
                SettingsScreen()
              case .detail(let placeId):
                DetailsScreen(placeId: placeId)
              case .arExperience(let placeId):
                ARExperienceScreen(viewModel: container.makeARExperienceViewModel(placeId: placeId))
              case .profile:
                ProfileScreen()
              case .addPost:
                AddPostScreen()
              }
            }
        }
      // } else {
      //   WelcomeView()
      // }
    }
    .preferredColorScheme(appViewModel.isDarkModeEnabled ? .dark : .light)
    .animation(.default, value: appViewModel.isAuthenticated)
    .environment(appViewModel)
    .environment(container)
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
