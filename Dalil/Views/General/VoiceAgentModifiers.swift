//
//  VoiceAgentModifiers.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import SwiftUI

extension View {
  /// Hides the floating oryx while this screen is on top (AR, the AI chat with its own oryx…).
  func hidesVoiceAgent() -> some View {
    modifier(HidesVoiceAgent())
  }

  /// Focuses voice questions on `place` while this screen is on top.
  func voiceAgentPlace(_ place: Place?) -> some View {
    modifier(VoiceAgentPlace(place: place))
  }
}

// MARK: - Modifiers
private struct HidesVoiceAgent: ViewModifier {
  /// Optional: previews and tests may not provide the voice guide.
  @Environment(VoiceAgentViewModel.self) private var voiceAgent: VoiceAgentViewModel?

  func body(content: Content) -> some View {
    content
      .onAppear { voiceAgent?.hideOryx() }
      .onDisappear { voiceAgent?.showOryx() }
  }
}

private struct VoiceAgentPlace: ViewModifier {
  let place: Place?
  @Environment(VoiceAgentViewModel.self) private var voiceAgent: VoiceAgentViewModel?

  func body(content: Content) -> some View {
    content
      .onAppear(perform: apply)
      .onChange(of: place?.id) { apply() }
      .onDisappear {
        if let place { voiceAgent?.clearPlace(id: place.id) }
      }
  }

  private func apply() {
    guard let place else { return }
    voiceAgent?.setPlace(VoicePlaceContext(id: place.id, name: place.name))
  }
}
