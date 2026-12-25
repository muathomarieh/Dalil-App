//
//  VoiceAudioEngine.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import AVFoundation
import Synchronization

/// One `AVAudioEngine` for the voice guide: the microphone (for the listener) and a player node (for
/// the voice). The microphone is used as it is, without iOS's voice processing for calls: that
/// removes quiet speech as background noise, so people had to raise their voice. Instead of cancelling
/// the oryx's own voice, the microphone is ignored while the loudspeaker plays it (tapping interrupts
/// it; with headphones the wake word does too).
///
/// When the audio hardware changes (headphones, a call that ended), iOS stops the engine; it starts
/// again by itself and the microphone stream goes on.
///
/// The audio hardware sometimes hangs instead of answering. Then everything after it would wait forever,
/// so a fresh `AudioHardware` takes its place.
nonisolated final class VoiceAudioEngine: @unchecked Sendable {

  // MARK: - Properties
  /// What the player node plays: Float32 mono 24 kHz (the `ai-voice` rate). The mixer converts to the output rate.
  static let playbackFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 24_000, channels: 1, interleaved: false)!

  /// The open microphone: its buffers (one channel) and their format.
  struct Microphone: @unchecked Sendable {
    let buffers: AsyncStream<AVAudioPCMBuffer>
    let format: AVAudioFormat
  }

  // MARK: - Private Properties
  private let hardware = Mutex(AudioHardware())
  private var current: AudioHardware { hardware.withLock { $0 } }
  /// Opening the microphone takes a second or two at most, unless it hangs.
  private static let patience: Duration = .seconds(5)

  // MARK: - Methods
  /// Opens the microphone for `user` and starts the engine. The buffers end when `stop(_:)` is called
  /// with the same `user`, or when somebody else starts.
  func start(_ user: UUID) async throws -> Microphone {
    let first = current
    if let microphone = try await open(first, for: user) { return microphone }
    let second = replace(first)
    if let microphone = try await open(second, for: user) { return microphone }
    _ = replace(second)
    throw VoiceAgentError.audioUnavailable
  }

  /// Closes the microphone, drops queued speech and gives the audio session back to other apps.
  /// Does nothing when `user` isn't the one using the microphone (anymore).
  func stop(_ user: UUID) {
    current.stop(user)
  }

  /// Queues `buffer` (in `playbackFormat`) after what is already playing; `played` runs on another
  /// thread once it has been heard (or dropped by `stopPlayback()`). Starts the engine when the
  /// microphone is closed (Apple Watch speaks between recordings).
  func schedule(_ buffer: AVAudioPCMBuffer, played: @escaping @Sendable () -> Void) {
    current.schedule(buffer, played: played)
  }

  /// Drops everything queued for the voice; the microphone keeps running.
  func stopPlayback() {
    current.stopPlayback()
  }

  // MARK: - Private Methods
  /// - Returns: `nil` when `hardware` didn't answer in time.
  private func open(_ hardware: AudioHardware, for user: UUID) async throws -> Microphone? {
    let (answers, answer) = AsyncStream.makeStream(of: Result<Microphone, Error>.self)
    hardware.start(user) {
      answer.yield($0)
      answer.finish()
    }
    let timeout = Task {
      try await Task.sleep(for: Self.patience)
      answer.finish()
    }
    defer { timeout.cancel() }
    for await result in answers { return try result.get() }
    // Cancelling ends the wait too; that says nothing about the hardware.
    try Task.checkCancellation()
    return nil
  }

  /// A fresh one instead of `stuck`, unless somebody already replaced it.
  private func replace(_ stuck: AudioHardware) -> AudioHardware {
    stuck.abandon()
    return hardware.withLock {
      if $0 === stuck { $0 = AudioHardware() }
      return $0
    }
  }
}

// MARK: - Audio Hardware
/// The engine, its player and the audio session.
///
/// Opening, closing and changing the audio hardware can take a second or more on a real iPhone, so
/// all of it happens on `queue`, one step at a time and in order. No caller waits for it: the main
/// actor (the voice, the panel's close button) must never freeze. The microphone tap runs on an audio
/// thread and only touches the stream, behind its own lock.
private nonisolated final class AudioHardware: @unchecked Sendable {

  // MARK: - Private Properties
  /// Everything below that isn't behind `lock` is only touched here.
  private let queue = DispatchQueue(label: "com.eightbitbiss.Dalil.voice-audio", qos: .userInitiated)
  private var engine = AVAudioEngine()
  private var player = AVAudioPlayerNode()
  private let audioSession: AVAudioSession
  private let lock = NSLock()
  /// Who opened the microphone, so a listener that ends late can't close it for the next one.
  private var microphoneUser: UUID?
  private var microphone: AsyncStream<AVAudioPCMBuffer>.Continuation?
  private var isConfigured = false
  /// The engine ran without the microphone (`startForPlayback`); a fresh one takes the microphone.
  private var isPlaybackOnly = false
  /// Buffers scheduled and not heard yet, behind `lock`.
  private var queuedBuffers = 0
  /// Counts how often the queue was dropped, so late callbacks don't touch the new one. Behind `lock`.
  private var queueNumber = 0
  /// The microphone hears the loudspeaker until this moment (system uptime), behind `lock`.
  private var echoEnd: TimeInterval = 0
  /// The voice plays into the user's ears, not into the microphone, behind `lock`.
  private var usesHeadphones = false
  /// Behind `lock`.
  private var isAbandoned = false
  /// What the microphone stream carries, whatever the hardware changes to later.
  private var microphoneFormat: AVAudioFormat?
  private var observers: [NSObjectProtocol] = []
  /// How long the room still echoes the last word.
  private static let echoTail: TimeInterval = 0.3

  // MARK: - Init
  init(audioSession: AVAudioSession = .sharedInstance()) {
    self.audioSession = audioSession
    observeAudioChanges()
  }

  deinit {
    observers.forEach { NotificationCenter.default.removeObserver($0) }
  }

  // MARK: - Methods
  /// `opened` runs on `queue`, unless the hardware hangs.
  func start(_ user: UUID, opened: @escaping @Sendable (Result<VoiceAudioEngine.Microphone, Error>) -> Void) {
    queue.async { opened(Result { try self.open(for: user) }) }
  }

  /// It hangs and another one took over: if it ever comes back, it lets go without touching the session.
  func abandon() {
    lock.withLock { isAbandoned = true }
    queue.async { [self] in
      microphoneUser = nil
      halt()
    }
  }

  func stop(_ user: UUID) {
    queue.async { [self] in
      guard microphoneUser == user else { return }
      microphoneUser = nil
      guard halt() else { return }
      try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
    }
  }

  func schedule(_ buffer: AVAudioPCMBuffer, played: @escaping @Sendable () -> Void) {
    nonisolated(unsafe) let buffer = buffer
    queue.async { self.play(buffer, played: played) }
  }

  func stopPlayback() {
    queue.async { [self] in
      dropPlayback()
      if engine.isRunning { player.play() }
    }
  }

  // MARK: - Private Methods
  private func open(for user: UUID) throws -> VoiceAudioEngine.Microphone {
    guard !lock.withLock({ isAbandoned }) else { throw VoiceAgentError.audioUnavailable }
    microphoneUser = user
    // The session stays active between the voice and the microphone: switching it off and on
    // again leaves the audio device reconfiguring, with no input format yet.
    halt()
    if isPlaybackOnly { rebuild() }
    try activateSession()

    let (buffers, continuation) = AsyncStream.makeStream(of: AVAudioPCMBuffer.self, bufferingPolicy: .bufferingNewest(64))
    microphoneFormat = nil
    lock.withLock { microphone = continuation }
    do {
      try openMicrophone()
    } catch {
      lock.withLock { microphone = nil }
      continuation.finish()
      throw error
    }
    guard let microphoneFormat else { throw VoiceAgentError.audioUnavailable }
    return VoiceAudioEngine.Microphone(buffers: buffers, format: microphoneFormat)
  }

  private func play(_ buffer: AVAudioPCMBuffer, played: @escaping @Sendable () -> Void) {
    guard !lock.withLock({ isAbandoned }), engine.isRunning || startForPlayback() else {
      played()
      return
    }
    if !player.isPlaying { player.play() }
    let number = lock.withLock {
      queuedBuffers += 1
      return queueNumber
    }
    player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
      self?.bufferPlayed(queueNumber: number)
      played()
    }
  }

  private func activateSession() throws {
    do {
      #if os(watchOS)
      try audioSession.setCategory(.playAndRecord, mode: .default, options: [.duckOthers])
      #else
      // Not a chat mode: those turn the microphone down and filter it for calls.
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
    engine.attach(player)
    engine.connect(player, to: engine.mainMixerNode, format: VoiceAudioEngine.playbackFormat)
    isConfigured = true
  }

  /// Taps the microphone into the current stream and starts the engine. The first call decides the
  /// stream's format; later ones (after a hardware change) resample to it.
  private func openMicrophone() throws {
    configureIfNeeded()
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0,
          let monoFormat = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 1) else {
      throw VoiceAgentError.audioUnavailable
    }
    let streamFormat = microphoneFormat ?? monoFormat
    microphoneFormat = streamFormat
    let resampler = streamFormat == monoFormat ? nil : AVAudioConverter(from: monoFormat, to: streamFormat)
    updateRoute()

    input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
      guard let mono = VoiceAudioEngine.firstChannel(of: buffer, format: monoFormat) else { return }
      if let resampler {
        if let resampled = VoiceAudioEngine.convert(mono, with: resampler) { self?.deliver(resampled) }
      } else {
        self?.deliver(mono)
      }
    }
    engine.prepare()
    do {
      try engine.start()
    } catch {
      input.removeTap(onBus: 0)
      throw VoiceAgentError.audioUnavailable
    }
    player.play()
  }

  private func observeAudioChanges() {
    let names = [Notification.Name.AVAudioEngineConfigurationChange,
                 AVAudioSession.interruptionNotification,
                 AVAudioSession.mediaServicesWereResetNotification]
    observers = names.map { name in
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] notification in
        // While another app or a call holds the audio there is nothing to do yet.
        if let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
           type == AVAudioSession.InterruptionType.began.rawValue { return }
        // Later: the engine must not be replaced from inside its own notification.
        self?.queue.async { self?.recover() }
      }
    }
  }

  /// iOS stopped the engine while the microphone was in use: start a fresh one on the same stream. During
  /// a call that fails, and the end of the interruption tries again.
  private func recover() {
    guard lock.withLock({ microphone != nil && !isAbandoned }) else { return }
    guard !engine.isRunning else { return updateRoute() }
    // Speech that was queued counts as heard, so the voice doesn't wait for it forever.
    dropPlayback()
    let old = engine
    rebuild()
    do {
      try activateSession()
      try openMicrophone()
    } catch {
      // Still interrupted.
    }
    withExtendedLifetime(old) {}
  }

  private func updateRoute() {
    let headphones: Set<AVAudioSession.Port> = [.headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .usbAudio]
    let outputs = audioSession.currentRoute.outputs
    lock.withLock { usesHeadphones = !outputs.isEmpty && outputs.allSatisfy { headphones.contains($0.portType) } }
  }

  /// Silences the player; its queued buffers report as played.
  private func dropPlayback() {
    if player.engine != nil { player.stop() }
    lock.withLock {
      if queuedBuffers > 0 { echoEnd = ProcessInfo.processInfo.systemUptime + Self.echoTail }
      queuedBuffers = 0
      queueNumber += 1
    }
  }

  /// Runs on an audio thread.
  private func bufferPlayed(queueNumber number: Int) {
    lock.withLock {
      guard number == queueNumber else { return }
      queuedBuffers -= 1
      echoEnd = ProcessInfo.processInfo.systemUptime + Self.echoTail
    }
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
    if !isPlaybackOnly && isConfigured { engine.inputNode.removeTap(onBus: 0) }
    dropPlayback()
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

  /// Passes a microphone buffer on, unless it carries the oryx's own voice.
  private func deliver(_ buffer: AVAudioPCMBuffer) {
    let continuation = lock.withLock {
      let hearsItself = queuedBuffers > 0 || ProcessInfo.processInfo.systemUptime < echoEnd
      return hearsItself && !usesHeadphones ? nil : microphone
    }
    continuation?.yield(buffer)
  }
}

// MARK: - PCM Conversion
extension VoiceAudioEngine {

  /// The first channel of a microphone buffer. Some routes deliver several channels, and
  /// `AVAudioConverter` turns more than two of them into silence when it mixes them to one.
  static func firstChannel(of buffer: AVAudioPCMBuffer, format: AVAudioFormat) -> AVAudioPCMBuffer? {
    guard let source = buffer.floatChannelData?[0], buffer.frameLength > 0,
          let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: buffer.frameLength),
          let target = output.floatChannelData?[0] else { return nil }
    let stride = buffer.stride
    for frame in 0..<Int(buffer.frameLength) { target[frame] = source[frame * stride] }
    output.frameLength = buffer.frameLength
    return output
  }

  /// The next microphone buffer in the converter's output format. The converter keeps its resampling
  /// state between buffers, so use one converter per stream.
  nonisolated static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter) -> AVAudioPCMBuffer? {
    let format = converter.outputFormat
    if buffer.format == format { return buffer }
    let ratio = format.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 32
    guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
    var consumed = false
    var error: NSError?
    // Not `.endOfStream`, which would end the converter's stream.
    converter.convert(to: output, error: &error) { _, status in
      if consumed {
        status.pointee = .noDataNow
        return nil
      }
      consumed = true
      status.pointee = .haveData
      return buffer
    }
    return error == nil && output.frameLength > 0 ? output : nil
  }

  /// 16-bit samples of a mono Int16 buffer as little-endian bytes.
  nonisolated static func pcm16(_ buffer: AVAudioPCMBuffer) -> Data? {
    guard let channel = buffer.int16ChannelData?[0], buffer.frameLength > 0 else { return nil }
    return Data(bytes: channel, count: Int(buffer.frameLength) * 2)
  }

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
