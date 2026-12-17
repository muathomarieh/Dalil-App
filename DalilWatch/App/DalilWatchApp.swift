//
//  DalilWatchApp.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import SwiftUI

/// Dalil on Apple Watch: the Explore screen (categories, search, places) and the oryx voice guide.
@main
struct DalilWatchApp: App {

  // MARK: - Private Properties
  @State private var container = WatchContainer.live(config: .current)

  // MARK: - Body
  var body: some Scene {
    WindowGroup {
      WatchRootScreen(container: container)
        .task { await container.account.start() }
    }
  }
}
