//
//  VoiceAudioEngine.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import AVFoundation
import os
import Synchronization

/// One `AVAudioEngine` for the voice guide: the microphone (for the listener) and a player node (for
/// the voice). The microphone is used as it is, without iOS's voice processing for calls: that
/// removes quiet speech as background noise, so people had to raise their voice. Instead of cancelling
/// the oryx's own voice, the microphone is ignored while the loudspeaker plays it (tapping interrupts
/// it; with headphones the wake word does too). The same goes for a place's narration.
///
/// When the audio hardware changes (headphones, a call that ended), iOS stops the engine; it starts
/// again by itself and the microphone stream goes on. It does the same when the microphone falls silent
/// without a word from iOS.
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

  /// Somebody is about to speak: a microphone that has fallen silent starts again right away.
  func wakeMicrophone() {
    current.wakeMicrophone()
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
  private static let logger = Logger(subsystem: "com.eightbitbiss.Dalil", category: "voice")
  /// Everything below that isn't behind `lock` is only touched here.
  private let queue = DispatchQueue(label: "com.eightbitbiss.Dalil.voice-audio", qos: .userInitiated)
  private var engine = AVAudioEngine()
  private var player = AVAudioPlayerNode()
  private let audioSession: SharedAudioSession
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
  /// When the open microphone last delivered anything (system uptime), behind `lock`.
  private var lastSound: TimeInterval = 0
  /// Looks after the open microphone.
  private var watchdog: DispatchSourceTimer?
  /// An open microphone always delivers, however quiet the room: after this long it has died.
  private var patience = AudioHardware.shortestPatience
  /// What the microphone stream carries, whatever the hardware changes to later.
  private var microphoneFormat: AVAudioFormat?
  private var observers: [NSObjectProtocol] = []
  private static let echoTail = SharedAudioSession.echoTail
  private static let pauseBetweenPieces: TimeInterval = 3
  /// Doubles with every failed restart (a call can hold the microphone for long).
  private static let shortestPatience: TimeInterval = 2
  private static let longestPatience: TimeInterval = 10

  // MARK: - Init
  init(audioSession: SharedAudioSession = .shared) {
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
    audioSession.forget(self)
    queue.async { [self] in
      microphoneUser = nil
      halt()
      audioSession.forget(self)
    }
  }

  func stop(_ user: UUID) {
    queue.async { [self] in
      guard microphoneUser == user else { return }
      microphoneUser = nil
      halt()
      audioSession.end(by: self)
    }
  }

  func wakeMicrophone() {
    queue.async { self.restartIfSilent(for: 1) }
  }

  func schedule(_ buffer: AVAudioPCMBuffer, played: @escaping @Sendable () -> Void) {
    nonisolated(unsafe) let buffer = buffer
    queue.async { self.play(buffer, played: played) }
  }

  func stopPlayback() {
    queue.async { [self] in
      // The next piece of speech starts the player again. Not here: this also runs while the app leaves
      // the screen, and a player that starts after iOS paused the audio crashes the app.
      dropPlayback()
      letGoWhenQuiet()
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
    patience = Self.shortestPatience
    watchMicrophone()
    return VoiceAudioEngine.Microphone(buffers: buffers, format: microphoneFormat)
  }

  private func play(_ buffer: AVAudioPCMBuffer, played: @escaping @Sendable () -> Void) {
    // With the microphone open, only `recover()` may start the engine: it brings the microphone back too.
    if !engine.isRunning { recover() }
    // An engine can claim to run without doing so, and starting the player on it crashes the app.
    if !player.isPlaying { restartIfSilent(for: 1) }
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
      try audioSession.begin(.voice, by: self)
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
    lock.withLock { lastSound = ProcessInfo.processInfo.systemUptime }

    input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
      self?.microphoneDelivered()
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
    restart()
  }

  /// A fresh engine on the same microphone stream.
  private func restart() {
    // Speech that was queued counts as heard, so the voice doesn't wait for it forever.
    dropPlayback()
    let old = engine
    if isConfigured && !isPlaybackOnly { old.inputNode.removeTap(onBus: 0) }
    old.stop()
    rebuild()
    do {
      try activateSession()
      try openMicrophone()
    } catch {
      // Still interrupted.
    }
    withExtendedLifetime(old) {}
  }

  /// iOS doesn't always tell when it takes the microphone away; the silence does.
  private func watchMicrophone() {
    let timer = DispatchSource.makeTimerSource(queue: queue)
    timer.schedule(deadline: .now() + 1, repeating: 1)
    timer.setEventHandler { [weak self] in
      guard let self else { return }
      restartIfSilent(for: patience)
    }
    watchdog = timer
    timer.resume()
  }

  private func restartIfSilent(for limit: TimeInterval) {
    let silence: TimeInterval? = lock.withLock {
      guard microphone != nil, !isAbandoned else { return nil }
      return ProcessInfo.processInfo.systemUptime - lastSound
    }
    guard let silence else { return }
    guard silence > limit else {
      if silence < 0.5 { patience = Self.shortestPatience }
      return
    }
    Self.logger.notice("The microphone fell silent; starting it again")
    patience = min(patience * 2, Self.longestPatience)
    restart()
    // Also when it failed: the next try waits.
    lock.withLock { lastSound = ProcessInfo.processInfo.systemUptime }
  }

  private func updateRoute() {
    let headphones: Set<AVAudioSession.Port> = [.headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .usbAudio]
    let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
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
    let isLast = lock.withLock {
      guard number == queueNumber else { return false }
      queuedBuffers -= 1
      echoEnd = ProcessInfo.processInfo.systemUptime + Self.echoTail
      return queuedBuffers == 0
    }
    if isLast { letGoWhenQuiet() }
  }

  /// A voice that spoke with the microphone closed gives the audio session back once it is done. Not
  /// right away: the next piece of the reply may still be on its way.
  private func letGoWhenQuiet() {
    queue.asyncAfter(deadline: .now() + Self.pauseBetweenPieces + Self.echoTail) { [weak self] in
      self?.letGoIfQuiet()
    }
  }

  private func letGoIfQuiet() {
    let isQuiet = lock.withLock {
      microphone == nil && queuedBuffers == 0
        && ProcessInfo.processInfo.systemUptime >= echoEnd + Self.pauseBetweenPieces - 0.1
    }
    guard isQuiet, isPlaybackOnly, engine.isRunning else { return }
    halt()
    audioSession.end(by: self)
  }

  /// The engine without the microphone tap, just to play the voice. `false` when audio is unavailable.
  private func startForPlayback() -> Bool {
    do {
      try activateSession()
      configureIfNeeded()
      engine.prepare()
      try engine.start()
      isPlaybackOnly = true
      return true
    } catch {
      return false
    }
  }

  /// Stops the engine and the microphone stream, leaving the audio session as it is.
  private func halt() {
    watchdog?.cancel()
    watchdog = nil
    let continuation = lock.withLock {
      defer { microphone = nil }
      return microphone
    }
    guard continuation != nil || engine.isRunning else { return }
    if !isPlaybackOnly && isConfigured { engine.inputNode.removeTap(onBus: 0) }
    dropPlayback()
    engine.stop()
    continuation?.finish()
  }

  /// A new engine and player, for the microphone after a playback-only run.
  private func rebuild() {
    engine = AVAudioEngine()
    player = AVAudioPlayerNode()
    isConfigured = false
    isPlaybackOnly = false
  }

  /// Runs on an audio thread, also while the oryx's own voice is kept out.
  private func microphoneDelivered() {
    lock.withLock { lastSound = ProcessInfo.processInfo.systemUptime }
  }

  /// Passes a microphone buffer on, unless it carries the oryx's own voice or a narration.
  private func deliver(_ buffer: AVAudioPCMBuffer) {
    let isNarrationHeard = audioSession.isNarrationHeard
    let continuation = lock.withLock {
      let hearsItself = queuedBuffers > 0 || ProcessInfo.processInfo.systemUptime < echoEnd
      return (hearsItself || isNarrationHeard) && !usesHeadphones ? nil : microphone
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
