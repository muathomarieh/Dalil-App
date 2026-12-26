//
//  SharedAudioSession.swift
//  Dalil
//
//  Created by Muath Omarieh on 25/12/2026.
//

import AVFoundation
import Synchronization

/// The app has one `AVAudioSession`, and switching it off stops every sound and microphone in the app.
/// So the oryx and the narration say here when they use it: it is only switched off once nobody does, and
/// the narration doesn't take the microphone away from the oryx. The narration also says when it is heard,
/// so the oryx doesn't take the narrator for the user.
nonisolated final class SharedAudioSession: Sendable {

  enum Use: Sendable {
    /// The oryx: its microphone and its voice.
    case voice
    /// A place's narration.
    case narration
  }

  static let shared = SharedAudioSession()

  /// How long the room still echoes the last word.
  static let echoTail: TimeInterval = 0.3

  // MARK: - Private Properties
  /// Never locked while the session changes: that can take seconds, and the main actor asks too.
  private let uses = Mutex([ObjectIdentifier: Use]())

  private struct Narration {
    var players: Set<ObjectIdentifier> = []
    /// The room is quiet again from this moment (system uptime).
    var echoEnd: TimeInterval = 0
  }
  private let narration = Mutex(Narration())

  // MARK: - Properties
  /// A narration plays, or its last word still echoes.
  var isNarrationHeard: Bool {
    narration.withLock { !$0.players.isEmpty || ProcessInfo.processInfo.systemUptime < $0.echoEnd }
  }

  // MARK: - Methods
  func begin(_ use: Use, by owner: AnyObject) throws {
    let id = ObjectIdentifier(owner)
    let isVoiceOn = uses.withLock {
      $0[id] = use
      return $0.values.contains(.voice)
    }
    try configure(forVoice: isVoiceOn)
    try AVAudioSession.sharedInstance().setActive(true)
  }

  /// Does nothing when `owner` hasn't begun, so it can't end somebody else's use.
  func end(by owner: AnyObject) {
    let id = ObjectIdentifier(owner)
    let remaining: [Use]? = uses.withLock { $0.removeValue(forKey: id) == nil ? nil : Array($0.values) }
    guard let remaining else { return }
    guard remaining.isEmpty else {
      try? configure(forVoice: remaining.contains(.voice))
      return
    }
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    // Somebody may have begun while it was switching off.
    if uses.withLock({ !$0.isEmpty }) { try? AVAudioSession.sharedInstance().setActive(true) }
  }

  /// The narration of `owner` starts, or falls silent (paused, over, failed).
  func narrationIsHeard(_ isHeard: Bool, by owner: AnyObject) {
    let id = ObjectIdentifier(owner)
    narration.withLock {
      if isHeard {
        $0.players.insert(id)
      } else if $0.players.remove(id) != nil {
        $0.echoEnd = ProcessInfo.processInfo.systemUptime + Self.echoTail
      }
    }
  }

  /// Drops the use of an `owner` that hangs, without touching the session.
  func forget(_ owner: AnyObject) {
    let id = ObjectIdentifier(owner)
    uses.withLock { $0[id] = nil }
  }

  // MARK: - Private Methods
  private func configure(forVoice: Bool) throws {
    let session = AVAudioSession.sharedInstance()
    guard forVoice else { return try session.setCategory(.playback, mode: .spokenAudio) }
    #if os(watchOS)
    try session.setCategory(.playAndRecord, mode: .default, options: [.duckOthers])
    #else
    // Not a chat mode: those turn the microphone down and filter it for calls.
    try session.setCategory(.playAndRecord, mode: .default,
                            options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP, .duckOthers])
    #endif
  }
}
