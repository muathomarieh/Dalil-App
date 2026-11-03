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
  @State private var appViewModel: AppViewModel
  @State private var isSignInPresented = false

  // MARK: - Init
  init(container: AppContainer) {
    self.container = container
    _appViewModel = State(initialValue: container.makeAppViewModel())
  }

  // MARK: - Body
  var body: some View {
    @Bindable var appViewModel = appViewModel

    // Browsing works signed out; account features ask for sign-in through `requestSignIn`.
    NavigationStack(path: $appViewModel.router.path) {
      MainScreen()
        .navigationDestination(for: Route.self) { route in
          switch route {
          case .settings:
            SettingsScreen()
          case .detail(let placeId):
            DetailsScreen(viewModel: container.makeDetailsViewModel(placeId: placeId))
          case .arExperience(let placeId):
            ARExperienceScreen(viewModel: container.makeARExperienceViewModel(placeId: placeId))
          case .profile:
            ProfileScreen(viewModel: container.makeProfileViewModel())
          case .addPost:
            AddPostScreen(viewModel: container.makeAddPostViewModel())
          }
        }
    }
    .fullScreenCover(isPresented: $isSignInPresented) {
      WelcomeView()
    }
    .onChange(of: appViewModel.isAuthenticated) { _, isAuthenticated in
      if isAuthenticated { isSignInPresented = false }
    }
    // Follow the system while signed out; afterwards the user's saved theme wins.
    .preferredColorScheme(appViewModel.isAuthenticated ? (appViewModel.isDarkModeEnabled ? .dark : .light) : nil)
    .environment(\.requestSignIn, SignInAction { isSignInPresented = true })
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
