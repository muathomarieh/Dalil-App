//
//  VoiceSpeaker.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import AVFoundation

/// The oryx's voice. Takes the guide's reply as it streams in, cuts it into sentences
/// (`SpeechChunker`) and speaks them in order through `ai-voice`, playing each one while it is still
/// downloading. If the server voice fails (offline, daily limit, outage) the rest of the reply is
/// spoken with the on-device voice, so the guide never goes silent.
final class VoiceSpeaker: VoiceSpeakerProtocol {

  // MARK: - Properties
  let updates: AsyncStream<VoiceSpeakerUpdate>

  // MARK: - Dependencies
  private let repository: SpeechSynthesisRepositoryProtocol
  private let engine: VoiceAudioEngine

  // MARK: - Private Properties
  private let continuation: AsyncStream<VoiceSpeakerUpdate>.Continuation
  /// Created when the on-device voice is first needed.
  private lazy var synthesizer = AVSpeechSynthesizer()
  private var chunker = SpeechChunker()
  private var queue: [String] = []
  private var worker: Task<Void, Never>?
  private var language: ContentLanguage = .english
  /// No more text is coming for this reply.
  private var isComplete = true
  private var useOnDeviceVoice = false
  /// Looked up once per reply, the first time the on-device voice is needed.
  private var onDeviceVoice: AVSpeechSynthesisVoice?
  private var buffersPlaying = 0
  private var isTalking = false
  /// `.finished` is reported once per reply; a stopped reply reports nothing.
  private var hasReportedFinish = true
  /// Bumped by `start` / `stop`, so callbacks from an older reply are ignored.
  private var generation = 0

  // MARK: - Init
  init(repository: SpeechSynthesisRepositoryProtocol, engine: VoiceAudioEngine) {
    (updates, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(16))
    self.repository = repository
    self.engine = engine
  }

  isolated deinit {
    worker?.cancel()
    continuation.finish()
  }

  // MARK: - VoiceSpeakerProtocol
  func start(language: ContentLanguage) {
    stop()
    self.language = language
    chunker = SpeechChunker()
    isComplete = false
    useOnDeviceVoice = false
    onDeviceVoice = nil
    hasReportedFinish = false
  }

  func append(_ text: String) {
    guard !isComplete else { return }
    queue += chunker.append(text)
    startWorkerIfNeeded()
  }

  func finish() {
    guard !isComplete else { return }
    if let rest = chunker.flush() { queue.append(rest) }
    isComplete = true
    startWorkerIfNeeded()
    finishIfDone()
  }

  func stop() {
    generation += 1
    worker?.cancel()
    worker = nil
    queue = []
    isComplete = true
    hasReportedFinish = true
    buffersPlaying = 0
    if useOnDeviceVoice { synthesizer.stopSpeaking(at: .immediate) }
    engine.stopPlayback()
    setTalking(false)
  }

  // MARK: - Private Methods
  private func startWorkerIfNeeded() {
    guard worker == nil, !queue.isEmpty else { return }
    let generation = generation
    worker = Task { [weak self] in
      while let self, self.generation == generation, !self.queue.isEmpty {
        let text = self.queue.removeFirst()
        await self.speak(text, generation: generation)
      }
      guard let self, self.generation == generation else { return }
      self.worker = nil
      self.finishIfDone()
    }
  }

  private func speak(_ text: String, generation: Int) async {
    if !useOnDeviceVoice {
      var playedAny = false
      do {
        let request = SpeechRequest(text: String(text.prefix(SpeechRequest.maxTextLength)), language: language.rawValue)
        for try await data in repository.streamSpeech(request) {
          guard self.generation == generation else { return }
          if let buffer = VoiceAudioEngine.playbackBuffer(fromPCM16: data) {
            play(buffer, generation: generation)
            playedAny = true
          }
        }
        return
      } catch {
        guard self.generation == generation, !Task.isCancelled else { return }
        print("VoiceSpeaker: server voice failed, using the on-device voice: \(error)")
        useOnDeviceVoice = true
        // Half a sentence already played: skip the rest of it rather than repeat it.
        if playedAny { return }
      }
    }
    await speakOnDevice(text, generation: generation)
  }

  /// `AVSpeechSynthesizer` rendered into buffers and played through the same engine (same echo
  /// cancellation and the same talking state as the server voice).
  private func speakOnDevice(_ text: String, generation: Int) async {
    let utterance = AVSpeechUtterance(string: text)
    if onDeviceVoice == nil { onDeviceVoice = Self.bestVoice(for: language) }
    utterance.voice = onDeviceVoice
    for await buffer in Self.render(utterance, with: synthesizer) {
      guard self.generation == generation else { return }
      if let converted = VoiceAudioEngine.playbackBuffer(converting: buffer) {
        play(converted, generation: generation)
      }
    }
  }

  /// The synthesizer's buffers as a stream. Nonisolated: the callback runs on the synthesizer's thread.
  private nonisolated static func render(_ utterance: AVSpeechUtterance,
                                         with synthesizer: AVSpeechSynthesizer) -> AsyncStream<AVAudioPCMBuffer> {
    AsyncStream { continuation in
      synthesizer.write(utterance) { buffer in
        // An empty buffer marks the end.
        guard let pcm = buffer as? AVAudioPCMBuffer, pcm.frameLength > 0 else {
          continuation.finish()
          return
        }
        continuation.yield(pcm)
      }
    }
  }

  private func play(_ buffer: AVAudioPCMBuffer, generation: Int) {
    buffersPlaying += 1
    setTalking(true)
    engine.schedule(buffer) { [weak self] in
      Task { @MainActor [weak self] in self?.bufferPlayed(generation: generation) }
    }
  }

  private func bufferPlayed(generation: Int) {
    guard self.generation == generation else { return }
    buffersPlaying = max(buffersPlaying - 1, 0)
    if buffersPlaying == 0 {
      setTalking(false)
      finishIfDone()
    }
  }

  private func finishIfDone() {
    guard isComplete, worker == nil, queue.isEmpty, buffersPlaying == 0, !hasReportedFinish else { return }
    hasReportedFinish = true
    continuation.yield(.finished)
  }

  private func setTalking(_ talking: Bool) {
    guard talking != isTalking else { return }
    isTalking = talking
    continuation.yield(.talking(talking))
  }

  /// The highest-quality installed voice for the language (premium/enhanced when the user has one).
  private static func bestVoice(for language: ContentLanguage) -> AVSpeechSynthesisVoice? {
    let prefix = language == .arabic ? "ar" : "en"
    let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(prefix) }
    return voices.max { $0.quality.rawValue < $1.quality.rawValue }
      ?? AVSpeechSynthesisVoice(language: language == .arabic ? "ar-SA" : "en-US")
  }
}
