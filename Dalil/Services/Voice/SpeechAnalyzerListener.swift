//
//  SpeechAnalyzerListener.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import AVFoundation
import Speech
import Synchronization

/// `SpeechListenerProtocol` over Apple's on-device `SpeechAnalyzer`: nothing the user says leaves the
/// phone until the guide is asked a question. Uses `SpeechTranscriber` where the device and language
/// support it, otherwise `DictationTranscriber`; the language model downloads on first use. Where
/// `SpeechAnalyzer` can't run, falls back to on-device `SFSpeechRecognizer`.
final class SpeechAnalyzerListener: SpeechListenerProtocol {

  // MARK: - Dependencies
  private let engine: VoiceAudioEngine

  // MARK: - Init
  init(engine: VoiceAudioEngine) {
    self.engine = engine
  }

  // MARK: - SpeechListenerProtocol
  func listen(language: ContentLanguage) -> AsyncThrowingStream<SpeechListenerEvent, Error> {
    let engine = engine
    return AsyncThrowingStream { continuation in
      let task = Task.detached {
        do {
          try await Self.run(language: language, engine: engine) { continuation.yield($0) }
          continuation.finish()
        } catch is CancellationError {
          continuation.finish()
        } catch {
          continuation.finish(throwing: error)
        }
        engine.stop()
      }
      continuation.onTermination = { _ in
        task.cancel()
        engine.stop()
      }
    }
  }

  // MARK: - Private Methods
  /// Names the recognizer should expect, so "Dalil" and the places aren't heard as other words.
  private nonisolated static let vocabulary = [
    "Dalil", "Hey Dalil", "يا دليل", "دليل", "Petra", "البترا", "Qusayr Amra", "قصير عمرة",
    "Qasr Kharana", "قصر الحرانة", "Wadi Rum", "وادي رم", "Jordan", "الأردن"
  ]

  private nonisolated static func locale(for language: ContentLanguage) -> Locale {
    Locale(identifier: language == .arabic ? "ar_JO" : "en_US")
  }

  /// Set once `SpeechAnalyzer` turns out to be unusable here (the Simulator, some devices), so later
  /// listens go straight to `SFSpeechRecognizer`.
  private nonisolated static let analyzerUnusable = Mutex(false)

  private nonisolated static func run(
    language: ContentLanguage,
    engine: VoiceAudioEngine,
    yield: @escaping @Sendable (SpeechListenerEvent) -> Void
  ) async throws {
    let locale = locale(for: language)
    if !analyzerUnusable.withLock({ $0 }),
       try await runAnalyzer(locale: locale, engine: engine, yield: yield) {
      return
    }
    analyzerUnusable.withLock { $0 = true }
    try await runRecognizer(locale: locale, engine: engine, yield: yield)
  }

  /// - Returns: `false` when `SpeechAnalyzer` can't serve this locale on this device.
  private nonisolated static func runAnalyzer(
    locale: Locale,
    engine: VoiceAudioEngine,
    yield: @escaping @Sendable (SpeechListenerEvent) -> Void
  ) async throws -> Bool {
    let transcript = TranscriptAccumulator()
    let module: any SpeechModule
    let results: Task<Void, Error>

    // Results are consumed in their own task; both result types carry `text` and `isFinal`.
    if SpeechTranscriber.isAvailable, let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
      let transcriber = SpeechTranscriber(locale: supported, transcriptionOptions: [],
                                          reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
      module = transcriber
      results = Task {
        for try await result in transcriber.results {
          yield(.transcript(transcript.add(String(result.text.characters), isFinal: result.isFinal)))
        }
      }
    } else if let supported = await DictationTranscriber.supportedLocale(equivalentTo: locale) {
      let transcriber = DictationTranscriber(locale: supported, contentHints: [.shortForm], transcriptionOptions: [],
                                             reportingOptions: [.volatileResults], attributeOptions: [])
      module = transcriber
      results = Task {
        for try await result in transcriber.results {
          yield(.transcript(transcript.add(String(result.text.characters), isFinal: result.isFinal)))
        }
      }
    } else {
      return false
    }
    defer { results.cancel() }

    if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
      yield(.preparing)
      try await request.downloadAndInstall()
    }
    try Task.checkCancellation()

    // The Simulator downloads the model but offers no audio format for it.
    guard let analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else {
      return false
    }
    let context = AnalysisContext()
    context.contextualStrings[.general] = vocabulary
    let analyzer = SpeechAnalyzer(modules: [module])
    try await analyzer.setContext(context)
    try await analyzer.prepareToAnalyze(in: analyzerFormat)

    let microphone = try engine.start()
    guard let converter = AVAudioConverter(from: microphone.format, to: analyzerFormat) else {
      throw VoiceAgentError.audioUnavailable
    }
    let (input, inputBuilder) = AsyncStream.makeStream(of: AnalyzerInput.self)
    try await analyzer.start(inputSequence: input)
    yield(.ready)

    // Feed the microphone until the stream ends (stop/cancel), then let the results drain.
    await withTaskCancellationHandler {
      for await buffer in microphone.buffers {
        if let converted = convert(buffer, with: converter, to: analyzerFormat) {
          inputBuilder.yield(AnalyzerInput(buffer: converted))
        }
      }
    } onCancel: {
      engine.stop()
    }
    inputBuilder.finish()
    await analyzer.cancelAndFinishNow()
    try Task.checkCancellation()
    return true
  }

  /// The older on-device recognizer. It needs Speech Recognition permission and ends each request after
  /// a pause or about a minute, so `RecognizerSession` chains requests while the microphone stays open.
  private nonisolated static func runRecognizer(
    locale: Locale,
    engine: VoiceAudioEngine,
    yield: @escaping @Sendable (SpeechListenerEvent) -> Void
  ) async throws {
    guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable,
          recognizer.supportsOnDeviceRecognition else {
      throw VoiceAgentError.languageUnavailable
    }
    guard await authorizeRecognizer() else { throw VoiceAgentError.speechRecognitionDenied }
    try Task.checkCancellation()

    let microphone = try engine.start()
    let session = RecognizerSession(recognizer: recognizer, vocabulary: vocabulary, yield: yield)
    session.begin()
    yield(.ready)

    await withTaskCancellationHandler {
      for await buffer in microphone.buffers {
        session.append(buffer)
      }
    } onCancel: {
      engine.stop()
    }
    session.end()
    try Task.checkCancellation()
  }

  private nonisolated static func authorizeRecognizer() async -> Bool {
    switch SFSpeechRecognizer.authorizationStatus() {
    case .authorized:
      return true
    case .notDetermined:
      return await withCheckedContinuation { continuation in
        SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
      }
    default:
      return false
    }
  }

  private nonisolated static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter,
                                          to format: AVAudioFormat) -> AVAudioPCMBuffer? {
    if buffer.format == format { return buffer }
    let ratio = format.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 32
    guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
    var consumed = false
    var error: NSError?
    // Not `.endOfStream`: the converter keeps its resampling state between microphone buffers.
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
}

/// Chains `SFSpeechAudioBufferRecognitionRequest`s: when one finishes (a pause, the time limit) its text
/// is kept and a new request takes the following audio.
private nonisolated final class RecognizerSession: @unchecked Sendable {
  private let recognizer: SFSpeechRecognizer
  private let vocabulary: [String]
  private let yield: @Sendable (SpeechListenerEvent) -> Void
  private let transcript = TranscriptAccumulator()
  private let lock = NSLock()
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var task: SFSpeechRecognitionTask?
  private var generation = 0
  private var isEnded = false

  init(recognizer: SFSpeechRecognizer, vocabulary: [String], yield: @escaping @Sendable (SpeechListenerEvent) -> Void) {
    self.recognizer = recognizer
    self.vocabulary = vocabulary
    self.yield = yield
  }

  func begin() {
    let request = SFSpeechAudioBufferRecognitionRequest()
    request.shouldReportPartialResults = true
    request.requiresOnDeviceRecognition = true
    request.addsPunctuation = true
    request.contextualStrings = vocabulary
    let current: Int? = lock.withLock {
      guard !isEnded else { return nil }
      generation += 1
      self.request = request
      return generation
    }
    guard let current else { return }
    let task = recognizer.recognitionTask(with: request) { [weak self] result, error in
      self?.receive(result, error: error, generation: current)
    }
    lock.withLock { self.task = task }
  }

  func append(_ buffer: AVAudioPCMBuffer) {
    lock.withLock { request }?.append(buffer)
  }

  func end() {
    let (request, task) = lock.withLock {
      isEnded = true
      return (self.request, self.task)
    }
    request?.endAudio()
    task?.cancel()
  }

  private func receive(_ result: SFSpeechRecognitionResult?, error: Error?, generation current: Int) {
    guard lock.withLock({ current == generation && !isEnded }) else { return }
    if let result {
      yield(.transcript(transcript.add(result.bestTranscription.formattedString, isFinal: result.isFinal)))
    }
    // A finished or failed request (silence, the time limit): keep listening with a new one.
    if result?.isFinal == true || error != nil {
      lock.withLock { request }?.endAudio()
      begin()
    }
  }
}

/// Finished phrases plus the one still being recognized (volatile results replace each other).
private nonisolated final class TranscriptAccumulator: @unchecked Sendable {
  private let lock = NSLock()
  private var finalized = ""
  private var volatile = ""

  func add(_ text: String, isFinal: Bool) -> String {
    lock.withLock {
      if isFinal {
        finalized = Self.join(finalized, text)
        volatile = ""
      } else {
        volatile = text
      }
      return Self.join(finalized, volatile)
    }
  }

  private static func join(_ a: String, _ b: String) -> String {
    let b = b.trimmingCharacters(in: .whitespaces)
    if a.isEmpty { return b }
    if b.isEmpty { return a }
    return a + " " + b
  }
}
