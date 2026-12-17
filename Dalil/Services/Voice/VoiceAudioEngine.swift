//
//  VoiceAudioEngine.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import AVFoundation

/// One `AVAudioEngine` for the voice guide: the microphone (for the listener) and a player node (for
/// the voice). Both go through the same voice-processing I/O unit, so iOS cancels the oryx's own
/// voice from the microphone and the user can interrupt it by speaking.
///
/// Called from the main actor (the voice) and from the listener's or recorder's task (the
/// microphone), so `start`, `stop`, `schedule` and `stopPlayback` run one at a time; the microphone
/// tap runs on an audio thread and only touches the stream, behind its own lock.
nonisolated final class VoiceAudioEngine: @unchecked Sendable {

  // MARK: - Properties
  /// What the player node plays: Float32 mono 24 kHz (the `ai-voice` rate). The mixer converts to the output rate.
  static let playbackFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24_000, channels: 1, interleaved: false)!

  // MARK: - Private Properties
  private var engine = AVAudioEngine()
  private var player = AVAudioPlayerNode()
  private let audioSession: AVAudioSession
  private let lock = NSLock()
  /// Serializes the public methods: `start` can replace `engine` and `player`.
  private let operations = NSRecursiveLock()
  private var microphone: AsyncStream<AVAudioPCMBuffer>.Continuation?
  private var isConfigured = false
  /// The engine ran without the microphone (`startForPlayback`); a fresh one takes the microphone.
  private var isPlaybackOnly = false

  // MARK: - Init
  init(audioSession: AVAudioSession = .sharedInstance()) {
    self.audioSession = audioSession
  }

  // MARK: - Methods
  /// Opens the microphone and starts the engine. The stream ends when `stop()` is called.
  /// - Returns: the microphone buffers and their format.
  func start() throws -> (buffers: AsyncStream<AVAudioPCMBuffer>, format: AVAudioFormat) {
    operations.lock()
    defer { operations.unlock() }
    // The session stays active between the voice and the microphone: switching it off and on
    // again leaves the audio device reconfiguring, with no input format yet.
    halt()
    if isPlaybackOnly { rebuild() }
    try activateSession()
    configureIfNeeded()

    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else { throw VoiceAgentError.audioUnavailable }

    let (buffers, continuation) = AsyncStream.makeStream(of: AVAudioPCMBuffer.self, bufferingPolicy: .bufferingNewest(64))
    lock.withLock { microphone = continuation }
    input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
      self?.deliver(buffer)
    }

    engine.prepare()
    do {
      try engine.start()
    } catch {
      input.removeTap(onBus: 0)
      lock.withLock { microphone = nil }
      continuation.finish()
      throw VoiceAgentError.audioUnavailable
    }
    player.play()
    return (buffers, format)
  }

  /// Closes the microphone, drops queued speech and gives the audio session back to other apps.
  func stop() {
    operations.lock()
    defer { operations.unlock() }
    guard halt() else { return }
    try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
  }

  /// Queues `buffer` (in `playbackFormat`) after what is already playing; `played` runs on an audio
  /// thread once it has been heard (or dropped by `stopPlayback()`). Starts the engine when the
  /// microphone is closed (Apple Watch speaks between recordings).
  func schedule(_ buffer: AVAudioPCMBuffer, played: @escaping @Sendable () -> Void) {
    operations.lock()
    defer { operations.unlock() }
    guard engine.isRunning || startForPlayback() else {
      played()
      return
    }
    if !player.isPlaying { player.play() }
    player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in played() }
  }

  /// Drops everything queued for the voice; the microphone keeps running.
  func stopPlayback() {
    operations.lock()
    defer { operations.unlock() }
    player.stop()
    if engine.isRunning { player.play() }
  }

  // MARK: - Private Methods
  private func activateSession() throws {
    do {
      #if os(watchOS)
      try audioSession.setCategory(.playAndRecord, mode: .default, options: [.duckOthers])
      #else
      try audioSession.setCategory(.playAndRecord, mode: .default,
                                   options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP, .duckOthers])
      #endif
      try audioSession.setActive(true)
    } catch {
      throw VoiceAgentError.audioUnavailable
    }
  }

  private func configureIfNeeded() {
    guard !isConfigured else { return }
    #if !os(watchOS)
    // Echo cancellation; the simulator and some routes don't support it, which only costs barge-in
    // quality. The watch never listens while it speaks, so it doesn't need it.
    try? engine.inputNode.setVoiceProcessingEnabled(true)
    #endif
    engine.attach(player)
    engine.connect(player, to: engine.mainMixerNode, format: Self.playbackFormat)
    isConfigured = true
  }

  /// The engine without the microphone tap, just to play the voice. `false` when audio is unavailable.
  private func startForPlayback() -> Bool {
    do {
      try activateSession()
      configureIfNeeded()
      engine.prepare()
      try engine.start()
      player.play()
      isPlaybackOnly = true
      return true
    } catch {
      return false
    }
  }

  /// Stops the engine and the microphone stream, leaving the audio session as it is.
  /// - Returns: `false` when nothing was running.
  @discardableResult
  private func halt() -> Bool {
    let continuation = lock.withLock {
      defer { microphone = nil }
      return microphone
    }
    guard continuation != nil || engine.isRunning else { return false }
    if !isPlaybackOnly { engine.inputNode.removeTap(onBus: 0) }
    player.stop()
    engine.stop()
    continuation?.finish()
    return true
  }

  /// A new engine and player, for the microphone after a playback-only run.
  private func rebuild() {
    engine = AVAudioEngine()
    player = AVAudioPlayerNode()
    isConfigured = false
    isPlaybackOnly = false
  }

  private func deliver(_ buffer: AVAudioPCMBuffer) {
    let continuation = lock.withLock { microphone }
    continuation?.yield(buffer)
  }
}

// MARK: - PCM Conversion
extension VoiceAudioEngine {

  /// Raw signed 16-bit little-endian mono samples as a `playbackFormat` buffer.
  static func playbackBuffer(fromPCM16 data: Data) -> AVAudioPCMBuffer? {
    let frames = data.count / 2
    guard frames > 0,
          let buffer = AVAudioPCMBuffer(pcmFormat: playbackFormat, frameCapacity: AVAudioFrameCount(frames)),
          let channel = buffer.floatChannelData?[0] else { return nil }
    data.withUnsafeBytes { raw in
      for frame in 0..<frames {
        let sample = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: frame * 2, as: Int16.self))
        channel[frame] = Float(sample) / 32_768
      }
    }
    buffer.frameLength = AVAudioFrameCount(frames)
    return buffer
  }

  /// Any PCM buffer (e.g. from `AVSpeechSynthesizer`) converted to `playbackFormat`.
  static func playbackBuffer(converting buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
    guard buffer.frameLength > 0 else { return nil }
    if buffer.format == playbackFormat { return buffer }
    guard let converter = AVAudioConverter(from: buffer.format, to: playbackFormat) else { return nil }
    let ratio = playbackFormat.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 32
    guard let output = AVAudioPCMBuffer(pcmFormat: playbackFormat, frameCapacity: capacity) else { return nil }
    var consumed = false
    var error: NSError?
    converter.convert(to: output, error: &error) { _, status in
      if consumed {
        status.pointee = .endOfStream
        return nil
      }
      consumed = true
      status.pointee = .haveData
      return buffer
    }
    return error == nil && output.frameLength > 0 ? output : nil
  }
}
