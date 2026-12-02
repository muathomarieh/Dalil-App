//
//  AVNarrationPlayer.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import AVFoundation

/// `NarrationPlayerProtocol` over `AVPlayer`: streams the MP3 straight from its URL (no download
/// first) in the `.playback` / `.spokenAudio` session, so it plays even with the silent switch on.
final class AVNarrationPlayer: NarrationPlayerProtocol {

  // MARK: - Properties
  let updates: AsyncStream<NarrationPlayerUpdate>

  // MARK: - Private Properties
  private let continuation: AsyncStream<NarrationPlayerUpdate>.Continuation
  private let audioSession: AVAudioSession
  private var player: AVPlayer?
  private var loadedURL: URL?
  private var timeObserver: Any?
  private var observations: [NSKeyValueObservation] = []
  private var endObserver: (any NSObjectProtocol)?

  // MARK: - Init
  init(audioSession: AVAudioSession = .sharedInstance()) {
    (updates, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(8))
    self.audioSession = audioSession
  }

  isolated deinit {
    unload()
    continuation.finish()
  }

  // MARK: - NarrationPlayerProtocol
  func play(url: URL) {
    if loadedURL != url { load(url) }
    try? audioSession.setCategory(.playback, mode: .spokenAudio)
    try? audioSession.setActive(true)
    player?.play()
  }

  func pause() {
    player?.pause()
  }

  func stop() {
    guard player != nil else { return }
    unload()
    try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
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
    case .paused: break
    @unknown default: break
    }
  }

  /// Rewinds, so the next play starts over.
  private func didPlayToEnd() {
    player?.pause()
    player?.seek(to: .zero)
    continuation.yield(.finished)
  }
}

private extension Double {
  /// `CMTime.seconds` is NaN / infinite until a live stream knows its length.
  nonisolated var finiteOrZero: Double { isFinite ? self : 0 }
}
