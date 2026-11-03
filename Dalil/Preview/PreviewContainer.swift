//
//  PreviewContainer.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// `AppContainer` for `#Preview`: in-memory repositories, sample traveler signed in, no network.
enum PreviewContainer {
  static func make() -> AppContainer {
    .preview()
  }
}

extension View {
  /// Injects a preview `AppContainer` and its `AppViewModel` into the environment. For `#Preview` only.
  func previewEnvironment(_ container: AppContainer = PreviewContainer.make()) -> some View {
    environment(container)
      .environment(container.makeAppViewModel())
  }
}
