//
//  WatchRootScreen.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import SwiftUI

/// Explore with its place pages, and the oryx voice guide on top of whichever is showing.
struct WatchRootScreen: View {

  // MARK: - Properties
  let container: WatchContainer

  // MARK: - Private Properties
  @State private var exploreViewModel: WatchExploreViewModel
  @State private var voiceViewModel: WatchVoiceViewModel
  @State private var isVoicePresented = false

  // MARK: - Init
  init(container: WatchContainer) {
    self.container = container
    _exploreViewModel = State(initialValue: container.makeExploreViewModel())
    _voiceViewModel = State(initialValue: container.makeVoiceViewModel())
  }

  // MARK: - Body
  var body: some View {
    NavigationStack {
      WatchExploreScreen(viewModel: exploreViewModel, askOryx: askOryx)
        .navigationDestination(for: Place.self) { place in
          WatchPlaceScreen(place: place, askOryx: askOryx)
        }
    }
    .tint(Color.accentBrand)
    .sheet(isPresented: $isVoicePresented, onDismiss: voiceViewModel.close) {
      WatchVoiceScreen(viewModel: voiceViewModel)
    }
    #if DEBUG
    .task {
      try? await Task.sleep(for: .seconds(1))
      if let audio = WatchDemoLaunch.audio {
        isVoicePresented = true
        voiceViewModel.demoListen(to: audio)
      } else if let question = WatchDemoLaunch.voiceQuestion {
        isVoicePresented = true
        voiceViewModel.demoAsk(question)
      } else if WatchDemoLaunch.screen == "voice" {
        askOryx(nil)
      }
    }
    #endif
  }

  // MARK: - Private Methods
  /// Opens the voice guide, about `place` when asked from a place page.
  private func askOryx(_ place: Place?) {
    voiceViewModel.open(place: place.map { VoicePlaceContext(id: $0.id, name: $0.name) })
    isVoicePresented = true
  }
}
