//
//  AVNarrationPlayer.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import AVFoundation

/// `NarrationPlayerProtocol` over `AVPlayer`: streams the MP3 straight from its URL (no download
/// first), even with the silent switch on. It shares the audio session with the oryx (`SharedAudioSession`).
final class AVNarrationPlayer: NarrationPlayerProtocol {

  // MARK: - Properties
  let updates: AsyncStream<NarrationPlayerUpdate>

  // MARK: - Private Properties
  private let continuation: AsyncStream<NarrationPlayerUpdate>.Continuation
  private let audioSession: SharedAudioSession
  private var player: AVPlayer?
  private var loadedURL: URL?
  private var timeObserver: Any?
  private var observations: [NSKeyValueObservation] = []
  private var endObserver: (any NSObjectProtocol)?

  // MARK: - Init
  init(audioSession: SharedAudioSession = .shared) {
    (updates, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(8))
    self.audioSession = audioSession
  }

  isolated deinit {
    stop()
    continuation.finish()
  }

  // MARK: - NarrationPlayerProtocol
  func play(url: URL) {
    if loadedURL != url { load(url) }
    // Before its first word, so the oryx doesn't hear that either.
    audioSession.narrationIsHeard(true, by: self)
    try? audioSession.begin(.narration, by: self)
    player?.play()
  }

  func pause() {
    player?.pause()
    audioSession.narrationIsHeard(false, by: self)
  }

  func stop() {
    unload()
    audioSession.end(by: self)
  }

  // MARK: - Helpers
  private func load(_ url: URL) {
    unload()
    let item = AVPlayerItem(url: url)
    let player = AVPlayer(playerItem: item)

    timeObserver = player.addPeriodicTimeObserver(
      forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main
    ) { [weak self] time in
      MainActor.assumeIsolated { self?.reportProgress(at: time) }
    }
    observations = [
      item.observe(\.status) { [weak self] item, _ in
        let status = item.status
        Task { @MainActor [weak self] in self?.itemStatusChanged(status) }
      },
      player.observe(\.timeControlStatus) { [weak self] player, _ in
        let status = player.timeControlStatus
        Task { @MainActor [weak self] in self?.timeControlStatusChanged(status) }
      }
    ]
    endObserver = NotificationCenter.default.addObserver(
      forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.didPlayToEnd() }
    }

    self.player = player
    loadedURL = url
  }

  private func unload() {
    if let timeObserver { player?.removeTimeObserver(timeObserver) }
    if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    observations.forEach { $0.invalidate() }
    player?.pause()
    audioSession.narrationIsHeard(false, by: self)
    timeObserver = nil
    endObserver = nil
    observations = []
    player = nil
    loadedURL = nil
  }

  private func reportProgress(at time: CMTime) {
    let duration = player?.currentItem?.duration.seconds ?? 0
    continuation.yield(.progress(elapsed: time.seconds.finiteOrZero, duration: duration.finiteOrZero))
  }

  private func itemStatusChanged(_ status: AVPlayerItem.Status) {
    guard status == .failed else { return }
    unload()
    continuation.yield(.failed)
  }

  private func timeControlStatusChanged(_ status: AVPlayer.TimeControlStatus) {
    switch status {
    case .playing: continuation.yield(.playing)
    case .waitingToPlayAtSpecifiedRate: continuation.yield(.buffering)
    case .paused:
      // Also when iOS paused it (a call, headphones pulled out), unless it plays again by now.
      if player?.timeControlStatus == .paused { audioSession.narrationIsHeard(false, by: self) }
    @unknown default: break
    }
  }

  /// Rewinds, so the next play starts over.
  private func didPlayToEnd() {
    pause()
    player?.seek(to: .zero)
    continuation.yield(.finished)
  }
}

private extension Double {
  /// `CMTime.seconds` is NaN / infinite until a live stream knows its length.
  nonisolated var finiteOrZero: Double { isFinite ? self : 0 }
}
