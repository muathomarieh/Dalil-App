//
//  NarrationViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation

/// The "Listen" control of a place's description: play / pause one narration and show its progress.
@MainActor
@Observable
final class NarrationViewModel {

  enum State: Equatable {
    case idle
    /// Asked to play, waiting for the stream (or re-buffering).
    case loading
    case playing
    case paused
    case failed
  }

  // MARK: - Properties
  private(set) var state: State = .idle
  private(set) var elapsed: TimeInterval = 0
  private(set) var duration: TimeInterval = 0

  /// Already picked for the app's language (English fallback) by the mapper.
  let url: URL?

  /// No URL → the control is hidden.
  var isAvailable: Bool { url != nil }
  /// Playing or about to: the button shows Pause.
  var isActive: Bool { state == .playing || state == .loading }
  /// 0…1, 0 while the length is unknown.
  var progress: Double { duration > 0 ? min(max(elapsed / duration, 0), 1) : 0 }
  var errorMessage: String? { state == .failed ? String(localized: "Couldn't play the narration.") : nil }

  // MARK: - Dependencies
  private let player: NarrationPlayerProtocol

  // MARK: - Init
  init(url: URL?, player: NarrationPlayerProtocol) {
    self.url = url
    self.player = player
    // One listener for the view model's life: the stream ends when the player is released.
    let updates = player.updates
    Task { [weak self] in
      for await update in updates {
        self?.receive(update)
      }
    }
  }

  // MARK: - Actions
  func togglePlayback() {
    isActive ? pause() : play()
  }

  func play() {
    guard let url, !isActive else { return }
    state = .loading
    player.play(url: url)
  }

  func pause() {
    guard isActive else { return }
    player.pause()
    state = .paused
  }

  /// Leaving the screen: stop and rewind.
  func stop() {
    player.stop()
    state = .idle
    elapsed = 0
  }

  // MARK: - Player Updates
  func receive(_ update: NarrationPlayerUpdate) {
    switch update {
    case .playing:
      // A late "playing" must not undo a pause or stop the user already made.
      if state == .loading { state = .playing }
    case .buffering:
      if state == .playing { state = .loading }
    case .progress(let elapsed, let duration):
      guard state != .idle else { return }
      self.elapsed = elapsed
      if duration > 0 { self.duration = duration }
    case .finished:
      state = .idle
      elapsed = 0
    case .failed:
      state = .failed
    }
  }
}
