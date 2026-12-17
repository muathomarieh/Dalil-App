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

  /// Signed in as the sample Business seller (owner of "Nabataean Silver House"), for seller hub previews.
  static func makeSeller() -> AppContainer {
    let store = SampleData.makeStore(signedIn: false)
    store.currentUserId = CommerceSampleData.businessUser.id
    return .inMemory(store: store)
  }
}

extension View {
  /// Injects a preview `AppContainer` and its `AppViewModel` into the environment. For `#Preview` only.
  func previewEnvironment(_ container: AppContainer = PreviewContainer.make()) -> some View {
    environment(container)
      .environment(container.makeAppViewModel())
      .environment(container.makeVoiceAgentViewModel())
  }
}
