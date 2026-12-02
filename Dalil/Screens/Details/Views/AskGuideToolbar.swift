//
//  AskGuideToolbar.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import SwiftUI

/// "Ask the guide" toolbar button: opens the AI chat focused on this place.
struct AskGuideToolbar: ViewModifier {

  // MARK: - Properties
  let place: Place?

  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel

  // MARK: - Body
  func body(content: Content) -> some View {
    content.toolbar {
      if let place {
        ToolbarItem(placement: .topBarTrailing) {
          Button {
            appViewModel.router.push(.aiChat(placeId: place.id, placeName: place.name))
          } label: {
            Label("Ask the guide", systemImage: "bubble.left.and.text.bubble.right.fill")
          }
          .accessibilityHint("Chat with Dalil's guide about this place")
        }
      }
    }
  }
}

extension View {
  /// Adds the "Ask the guide" toolbar button once `place` has loaded.
  func askGuideToolbar(place: Place?) -> some View {
    modifier(AskGuideToolbar(place: place))
  }
}
