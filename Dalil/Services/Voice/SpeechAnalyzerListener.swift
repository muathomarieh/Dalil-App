//
//  SpeechAnalyzerListener.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import AVFoundation
import OSLog
import Speech
import Synchronization

/// `SpeechListenerProtocol` for the iPhone. The microphone feeds two things at once: `QuestionRecorder`,
/// which keeps the current question for the server to transcribe, and Apple's on-device recognizer, for
/// the wake word and the words shown while the user talks. The recorder starts right away and doesn't
/// depend on the recognizer, which may still be downloading or not know the language.
///
/// The recognizer is `SpeechTranscriber` where the device and language support it, otherwise
/// `DictationTranscriber`; where `SpeechAnalyzer` can't run, on-device `SFSpeechRecognizer`.
final class SpeechAnalyzerListener: SpeechListenerProtocol {

  // MARK: - Dependencies
  private let engine: VoiceAudioEngine

  // MARK: - Private Properties
  private let recorder = QuestionRecorder()
  private let words = WordFeed()

  // MARK: - Init
  init(engine: VoiceAudioEngine) {
    self.engine = engine
  }

  // MARK: - SpeechListenerProtocol
  func listen(language: ContentLanguage, needsWords: Bool) -> AsyncThrowingStream<SpeechListenerEvent, Error> {
    let (engine, recorder, words) = (engine, recorder, words)
    recorder.reset()
    let user = UUID()
    return AsyncThrowingStream { continuation in
      let task = Task.detached {
        do {
          try await Self.run(language: language, needsWords: needsWords, engine: engine, user: user,
                             recorder: recorder, words: words) { continuation.yield($0) }
          continuation.finish()
        } catch is CancellationError {
          continuation.finish()
        } catch {
          continuation.finish(throwing: error)
        }
        engine.stop(user)
      }
      continuation.onTermination = { _ in
        task.cancel()
        engine.stop(user)
      }
    }
  }

  func startQuestion(afterWakeWord: Bool) {
    recorder.start(afterWakeWord: afterWakeWord)
    engine.wakeMicrophone()
    if !afterWakeWord { words.forget() }
  }

  func finishQuestion() -> Data? {
    words.forget()
    return recorder.finish()
  }

  func forgetWords() {
    words.forget()
  }

  // MARK: - Private Methods
  private nonisolated static let logger = Logger(subsystem: "com.eightbitbiss.Dalil", category: "voice")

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
    needsWords: Bool,
    engine: VoiceAudioEngine,
    user: UUID,
    recorder: QuestionRecorder,
    words: WordFeed,
    yield: @escaping @Sendable (SpeechListenerEvent) -> Void
  ) async throws {
    let microphone = try await engine.start(user)
    let audio = words.open()
    yield(.microphoneOpen)

    try await withTaskCancellationHandler {
      try await withThrowingTaskGroup(of: Void.self) { group in
        group.addTask {
          guard let recording = QuestionRecorder.Converter(from: microphone.format) else {
            throw VoiceAgentError.audioUnavailable
          }
          for await buffer in microphone.buffers {
            for event in recorder.add(buffer, with: recording) { yield(event) }
            words.add(buffer)
          }
          words.close()
        }
        group.addTask {
          do {
            try await recognize(audio, format: microphone.format, locale: locale(for: language), words: words,
                                mayAsk: needsWords) { event in
              // Without the need for words, nobody waits for the model.
              if needsWords || event != .preparing { yield(event) }
            }
          } catch where !needsWords && !(error is CancellationError) {
            logger.notice("No on-device words: \(String(describing: error), privacy: .public)")
          }
        }
        do {
          try await group.waitForAll()
        } catch {
          engine.stop(user)
          throw error
        }
      }
    } onCancel: {
      engine.stop(user)
    }
    try Task.checkCancellation()
  }

  /// Recognizes `audio` until it ends, reporting `.ready` once words will follow.
  private nonisolated static func recognize(
    _ audio: AsyncStream<WordFeed.Element>,
    format: AVAudioFormat,
    locale: Locale,
    words: WordFeed,
    mayAsk: Bool,
    yield: @escaping @Sendable (SpeechListenerEvent) -> Void
  ) async throws {
    var quickDeaths = 0
    while !analyzerUnusable.withLock({ $0 }) {
      let start = ContinuousClock.now
      switch try await runAnalyzer(audio, format: format, locale: locale, words: words, yield: yield) {
      case .finished:
        return
      case .died:
        // Without a new one the wake word would stay deaf while the microphone is open.
        quickDeaths = start.duration(to: .now) < .seconds(10) ? quickDeaths + 1 : 1
        if quickDeaths == 3 { analyzerUnusable.withLock { $0 = true } }
        words.restart()
        try await Task.sleep(for: .seconds(1))
      case .unavailable:
        analyzerUnusable.withLock { $0 = true }
      }
    }
    try await runRecognizer(audio, locale: locale, words: words, mayAsk: mayAsk, yield: yield)
  }

  private enum AnalyzerOutcome {
    /// The audio ended.
    case finished
    /// It stopped giving words while the audio went on.
    case died
    /// `SpeechAnalyzer` can't serve this locale on this device.
    case unavailable
  }

  private nonisolated static func runAnalyzer(
    _ audio: AsyncStream<WordFeed.Element>,
    format: AVAudioFormat,
    locale: Locale,
    words: WordFeed,
    yield: @escaping @Sendable (SpeechListenerEvent) -> Void
  ) async throws -> AnalyzerOutcome {
    let module: any SpeechModule
    let results: Task<Void, Error>

    // Results are consumed in their own task; both result types carry `text` and `isFinal`.
    if SpeechTranscriber.isAvailable, let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
      let transcriber = SpeechTranscriber(locale: supported, transcriptionOptions: [],
                                          reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
      module = transcriber
      results = Task {
        for try await result in transcriber.results {
          if let text = words.add(String(result.text.characters), range: result.range, isFinal: result.isFinal) {
            yield(.transcript(text))
          }
        }
      }
    } else if let supported = await DictationTranscriber.supportedLocale(equivalentTo: locale) {
      let transcriber = DictationTranscriber(locale: supported, contentHints: [.shortForm], transcriptionOptions: [],
                                             reportingOptions: [.volatileResults], attributeOptions: [])
      module = transcriber
      results = Task {
        for try await result in transcriber.results {
          if let text = words.add(String(result.text.characters), range: result.range, isFinal: result.isFinal) {
            yield(.transcript(text))
          }
        }
      }
    } else {
      return .unavailable
    }
    defer { results.cancel() }
    let hasDied = OSAllocatedUnfairLock(initialState: false)
    Task {
      let result = await results.result
      hasDied.withLock { $0 = true }
      if case .failure(let error) = result, !(error is CancellationError) {
        logger.error("The recognizer stopped: \(String(describing: error), privacy: .public)")
      }
    }

    if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
      yield(.preparing)
      try await request.downloadAndInstall()
    }
    try Task.checkCancellation()

    // The Simulator downloads the model but offers no audio format for it.
    guard let analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else {
      return .unavailable
    }
    let context = AnalysisContext()
    context.contextualStrings[.general] = vocabulary
    let analyzer = SpeechAnalyzer(modules: [module])
    try await analyzer.setContext(context)
    try await analyzer.prepareToAnalyze(in: analyzerFormat)

    guard let converter = AVAudioConverter(from: format, to: analyzerFormat) else {
      throw VoiceAgentError.audioUnavailable
    }
    let (input, inputBuilder) = AsyncStream.makeStream(of: AnalyzerInput.self)
    try await analyzer.start(inputSequence: input)
    yield(.ready)

    // Feed the microphone until the stream ends (stop/cancel).
    var fed = CMTime.zero
    for await element in audio {
      if hasDied.withLock({ $0 }) {
        inputBuilder.finish()
        await analyzer.cancelAndFinishNow()
        return .died
      }
      switch element {
      case .audio(let buffer):
        guard let converted = VoiceAudioEngine.convert(buffer, with: converter) else { continue }
        inputBuilder.yield(AnalyzerInput(buffer: converted))
        fed = fed + CMTime(value: CMTimeValue(converted.frameLength), timescale: CMTimeScale(analyzerFormat.sampleRate))
      case .newWords(let number):
        // Closes the phrase here, so the next words come in a result of their own.
        words.begin(number, at: fed)
        let end = fed
        Task { try? await analyzer.finalize(through: end) }
      }
    }
    inputBuilder.finish()
    await analyzer.cancelAndFinishNow()
    try Task.checkCancellation()
    return .finished
  }

  /// The older on-device recognizer. It needs Speech Recognition permission and ends each request after
  /// a pause or about a minute, so `RecognizerSession` chains requests while the microphone stays open.
  private nonisolated static func runRecognizer(
    _ audio: AsyncStream<WordFeed.Element>,
    locale: Locale,
    words: WordFeed,
    mayAsk: Bool,
    yield: @escaping @Sendable (SpeechListenerEvent) -> Void
  ) async throws {
    guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable,
          recognizer.supportsOnDeviceRecognition else {
      throw VoiceAgentError.languageUnavailable
    }
    // The permission alert would interrupt a question that can do without the words.
    guard mayAsk || SFSpeechRecognizer.authorizationStatus() == .authorized,
          await authorizeRecognizer() else { throw VoiceAgentError.speechRecognitionDenied }
    try Task.checkCancellation()

    let session = RecognizerSession(recognizer: recognizer, vocabulary: vocabulary, words: words, yield: yield)
    session.begin()
    yield(.ready)
    for await element in audio {
      switch element {
      case .audio(let buffer): session.append(buffer)
      case .newWords(let number):
        words.begin(number, at: nil)
        session.restart()
      }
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
}

/// Chains `SFSpeechAudioBufferRecognitionRequest`s: when one finishes (a pause, the time limit) its text
/// is kept and a new request takes the following audio.
private nonisolated final class RecognizerSession: @unchecked Sendable {
  private let recognizer: SFSpeechRecognizer
  private let vocabulary: [String]
  private let yield: @Sendable (SpeechListenerEvent) -> Void
  private let words: WordFeed
  private let lock = NSLock()
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var task: SFSpeechRecognitionTask?
  private var generation = 0
  private var isEnded = false

  init(recognizer: SFSpeechRecognizer, vocabulary: [String], words: WordFeed,
       yield: @escaping @Sendable (SpeechListenerEvent) -> Void) {
    self.recognizer = recognizer
    self.vocabulary = vocabulary
    self.words = words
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

  /// Drops the current phrase and starts a new one.
  func restart() {
    let (request, task) = lock.withLock { (self.request, self.task) }
    begin()
    request?.endAudio()
    task?.cancel()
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
    if let result,
       let text = words.add(result.bestTranscription.formattedString, range: nil, isFinal: result.isFinal) {
      yield(.transcript(text))
    }
    // A finished or failed request (silence, the time limit): keep listening with a new one.
    if result?.isFinal == true || error != nil {
      lock.withLock { request }?.endAudio()
      begin()
    }
  }
}

/// The microphone on its way to the recognizer, and the words on their way back: finished phrases plus
/// the one still being recognized (volatile results replace each other). `forget()` starts afresh, so an
/// earlier question can't leak into the next one even when the recognizer rewrites its words late.
nonisolated final class WordFeed: @unchecked Sendable {

  enum Element {
    case audio(AVAudioPCMBuffer)
    /// Everything after this belongs to new words.
    case newWords(Int)
  }

  // MARK: - Private Properties
  private let lock = NSLock()
  private var audio: AsyncStream<Element>.Continuation?
  private var finalized = ""
  private var volatile = ""
  /// The last `forget()`, and the one the recognizer has reached; results in between are old words.
  private var requested = 0
  private var reached = 0
  /// Where in the audio the current words start.
  private var start: CMTime?

  // MARK: - Methods
  /// A new stream of microphone audio. It keeps the last seconds while the recognizer gets ready.
  func open() -> AsyncStream<Element> {
    let (stream, continuation) = AsyncStream.makeStream(of: Element.self, bufferingPolicy: .bufferingNewest(400))
    lock.withLock {
      audio?.finish()
      audio = continuation
      finalized = ""
      volatile = ""
      reached = requested
      start = nil
    }
    return stream
  }

  func add(_ buffer: AVAudioPCMBuffer) {
    guard let audio = lock.withLock({ audio }) else { return }
    // A full buffer (the model is still downloading) drops its oldest element, which mustn't be a marker.
    var next = Element.audio(buffer)
    while case .dropped(let dropped) = audio.yield(next), case .newWords = dropped { next = dropped }
  }

  func close() {
    lock.withLock { audio }?.finish()
  }

  func forget() {
    lock.withLock {
      finalized = ""
      volatile = ""
      requested += 1
      guard let audio else { return }
      audio.yield(.newWords(requested))
    }
  }

  /// The recognizer got as far as `forget()` number `number`, `time` into the audio.
  func begin(_ number: Int, at time: CMTime?) {
    lock.withLock {
      reached = number
      start = time
    }
  }

  /// A new recognizer takes over: its clock starts at zero, and it knows no earlier words.
  func restart() {
    lock.withLock {
      reached = requested
      start = nil
    }
  }

  /// - Parameter range: the audio the words were spoken in, when the recognizer knows it.
  /// - Returns: all current words, or `nil` when `text` belongs to earlier ones.
  func add(_ text: String, range: CMTimeRange?, isFinal: Bool) -> String? {
    lock.withLock {
      guard reached == requested else { return nil }
      if let start, let range, range.start + CMTime(value: 1, timescale: 20) < start { return nil }
      if isFinal {
        finalized = Self.join(finalized, text)
        volatile = ""
      } else {
        volatile = text
      }
      return Self.join(finalized, volatile)
    }
  }

  // MARK: - Private Methods
  private static func join(_ a: String, _ b: String) -> String {
    let b = b.trimmingCharacters(in: .whitespaces)
    if a.isEmpty { return b }
    if b.isEmpty { return a }
    return a + " " + b
  }
}
