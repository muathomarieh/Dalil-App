//
//  DalilApp.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/01/2026.
//

import SwiftUI

@main
struct DalilApp: App {

  // MARK: - Properties
  /// Built once for the app's lifetime; everything else receives dependencies from it.
  @State private var container = AppContainer.live(config: .current)

  // MARK: - Body
  var body: some Scene {
    WindowGroup {
      RootScreen(container: container)
        .appAccessibility()
    }
  }
}
