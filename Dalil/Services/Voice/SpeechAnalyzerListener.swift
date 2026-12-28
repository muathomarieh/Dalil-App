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
/// `DictationTranscriber`; where `SpeechAnalyzer` can't run, on-device `SFSpeechRecognizer`. While waiting
/// for the wake word, a second one listens for nothing else (`WakeWordRecognizer`).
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
    "Qasr Kharana", "قصر الحرانة", "Wadi Rum", "وادي رم", "Jordan", "الأردن",
    "Jordan Museum", "متحف الأردن", "King Abdullah Mosque", "مسجد الملك عبدالله",
    "Automobile Museum", "متحف السيارات", "Hashem", "مطعم هاشم", "Souk Jara", "سوق جارا"
  ]

  private nonisolated static func locale(for language: ContentLanguage) -> Locale {
    Locale(identifier: language == .arabic ? "ar_JO" : "en_US")
  }

  /// Set once `SpeechAnalyzer` turns out to be unusable here (the Simulator, some devices), so later
  /// listens go straight to `SFSpeechRecognizer`.
  private nonisolated static let analyzerUnusable = Mutex(false)
  /// Set once this device turns out not to run two recognizers at once.
  private nonisolated static let secondUnusable = Mutex(false)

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
            try await recognize(audio, format: microphone.format, locale: locale(for: language),
                                forWakeWord: needsWords, words: words) { event in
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
    forWakeWord: Bool,
    words: WordFeed,
    yield: @escaping @Sendable (SpeechListenerEvent) -> Void
  ) async throws {
    var quickDeaths = 0
    while !analyzerUnusable.withLock({ $0 }) {
      let start = ContinuousClock.now
      switch try await runAnalyzer(audio, format: format, words: words,
                                   withSecond: forWakeWord && !secondUnusable.withLock { $0 },
                                   makeRecognizer: { await makeRecognizer(for: locale) }, yield: yield) {
      case .finished:
        return
      case .diedBesideSecond:
        // After working for a while, both may work again.
        if start.duration(to: .now) < .seconds(10) { secondUnusable.withLock { $0 = true } }
        words.restart()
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
    try await runRecognizer(audio, locale: locale, words: words, mayAsk: forWakeWord, yield: yield)
  }

  private enum AnalyzerOutcome {
    /// The audio ended.
    case finished
    /// It stopped giving words while the audio went on.
    case died
    /// It died while a second one was listening too: alone it may live.
    case diedBesideSecond
    /// `SpeechAnalyzer` can't serve this locale on this device.
    case unavailable
  }

  /// One of Apple's recognizers, and how to follow what it hears.
  private nonisolated struct Recognizer: Sendable {
    let module: any SpeechModule
    var vocabulary = SpeechAnalyzerListener.vocabulary
    /// Calls back with the text, where in the audio it was spoken and whether it is final, until it ends.
    let hear: @Sendable (_ heard: @Sendable (String, CMTimeRange, Bool) -> Void) async throws -> Void
  }

  private nonisolated static func makeRecognizer(for locale: Locale) async -> Recognizer? {
    if SpeechTranscriber.isAvailable, let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
      let transcriber = SpeechTranscriber(locale: supported, transcriptionOptions: [],
                                          reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
      return Recognizer(module: transcriber) { heard in
        for try await result in transcriber.results {
          heard(String(result.text.characters), result.range, result.isFinal)
        }
      }
    }
    return await makeDictationRecognizer(for: locale)
  }

  private nonisolated static func makeDictationRecognizer(for locale: Locale) async -> Recognizer? {
    guard let supported = await DictationTranscriber.supportedLocale(equivalentTo: locale) else { return nil }
    let transcriber = DictationTranscriber(locale: supported, contentHints: [.shortForm], transcriptionOptions: [],
                                           reportingOptions: [.volatileResults], attributeOptions: [])
    return Recognizer(module: transcriber) { heard in
      for try await result in transcriber.results {
        heard(String(result.text.characters), result.range, result.isFinal)
      }
    }
  }

  /// The model is on the device and kept for this app.
  private nonisolated static func isInstalled(_ module: any SpeechModule) async -> Bool {
    guard await AssetInventory.status(forModules: [module]) == .installed,
          let locales = (module as? any LocaleDependentSpeechModule)?.selectedLocales else { return false }
    let reserved = await AssetInventory.reservedLocales.map { $0.identifier(.bcp47) }
    return locales.allSatisfy { reserved.contains($0.identifier(.bcp47)) }
  }

  /// - Parameter isSecond: this is the one that listens for the wake word beside the main one.
  /// - Parameter withSecond: start that one too, once this one works.
  private nonisolated static func runAnalyzer(
    _ audio: AsyncStream<WordFeed.Element>,
    format: AVAudioFormat,
    words: WordFeed,
    isSecond: Bool = false,
    withSecond: Bool = false,
    makeRecognizer: @Sendable () async -> Recognizer?,
    yield: @escaping @Sendable (SpeechListenerEvent) -> Void
  ) async throws -> AnalyzerOutcome {
    guard let recognizer = await makeRecognizer() else { return .unavailable }
    let results = Task {
      try await recognizer.hear { text, range, isFinal in
        guard let text = words.add(text, range: range, isFinal: isFinal, fromSecond: isSecond) else { return }
        yield(isSecond ? .secondTranscript(text) : .transcript(text))
      }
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

    // Asking for a model that is already here takes seconds on an iPhone.
    if await !isInstalled(recognizer.module),
       let request = try await AssetInventory.assetInstallationRequest(supporting: [recognizer.module]) {
      yield(.preparing)
      try await request.downloadAndInstall()
    }
    try Task.checkCancellation()

    // The Simulator downloads the model but offers no audio format for it.
    guard let analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [recognizer.module]) else {
      return .unavailable
    }
    let context = AnalysisContext()
    context.contextualStrings[.general] = recognizer.vocabulary
    // Loading the model takes seconds too, and the listener starts again whenever the app comes back.
    let analyzer = SpeechAnalyzer(modules: [recognizer.module],
                                  options: .init(priority: .userInitiated, modelRetention: .processLifetime))
    guard let converter = AVAudioConverter(from: format, to: analyzerFormat) else {
      throw VoiceAgentError.audioUnavailable
    }
    let (input, inputBuilder) = AsyncStream.makeStream(of: AnalyzerInput.self)
    try await analyzer.setContext(context)
    try await analyzer.prepareToAnalyze(in: analyzerFormat)
    try await analyzer.start(inputSequence: input)
    yield(.ready)
    let second = withSecond ? WakeWordRecognizer(format: format, words: words, yield: yield) : nil
    defer { second?.stop() }

    // Feed the microphone until the stream ends (stop/cancel).
    var fed = CMTime.zero
    for await element in audio {
      if hasDied.withLock({ $0 }) {
        inputBuilder.finish()
        await analyzer.cancelAndFinishNow()
        return second?.isListening == true ? .diedBesideSecond : .died
      }
      second?.add(element)
      switch element {
      case .audio(let buffer):
        guard let converted = VoiceAudioEngine.convert(buffer, with: converter) else { continue }
        inputBuilder.yield(AnalyzerInput(buffer: converted))
        fed = fed + CMTime(value: CMTimeValue(converted.frameLength), timescale: CMTimeScale(analyzerFormat.sampleRate))
      case .newWords(let number):
        // Closes the phrase here, so the next words come in a result of their own.
        words.begin(number, at: fed, fromSecond: isSecond)
        let end = fed
        Task { try? await analyzer.finalize(through: end) }
      }
    }
    inputBuilder.finish()
    await analyzer.cancelAndFinishNow()
    try Task.checkCancellation()
    return .finished
  }

  /// Listens for the wake word only, beside the main recognizer, which goes on whether this one starts, fails
  /// or hangs. `SpeechTranscriber` can't be told which names to expect and hears "Dalid" or "Delhi" in "Hey
  /// Dalil"; the English `DictationTranscriber` can, and with these two it catches "يا دليل" as well.
  private nonisolated final class WakeWordRecognizer: Sendable {
    private let audio: AsyncStream<WordFeed.Element>.Continuation
    private let task: Task<Void, Never>
    private let hasStarted: OSAllocatedUnfairLock<Bool>

    /// It may be to blame when the main recognizer dies.
    var isListening: Bool { hasStarted.withLock { $0 } }

    init(format: AVAudioFormat, words: WordFeed, yield: @escaping @Sendable (SpeechListenerEvent) -> Void) {
      let (stream, continuation) = AsyncStream.makeStream(of: WordFeed.Element.self)
      let hasStarted = OSAllocatedUnfairLock(initialState: false)
      audio = continuation
      self.hasStarted = hasStarted
      task = Task {
        for _ in 1...3 {
          do {
            // The first time, the model downloads here and joins in when it's done.
            let outcome = try await SpeechAnalyzerListener.runAnalyzer(
              stream, format: format, words: words, isSecond: true,
              makeRecognizer: {
                var recognizer = await SpeechAnalyzerListener.makeDictationRecognizer(for: Locale(identifier: "en_US"))
                recognizer?.vocabulary = ["Hey Dalil", "Ya Dalil"]
                return recognizer
              }
            ) { event in
              switch event {
              case .ready:
                hasStarted.withLock { $0 = true }
                words.restart(fromSecond: true)
              case .secondTranscript:
                yield(event)
              default:
                // Whether the microphone is ready is up to the main recognizer.
                break
              }
            }
            guard case .died = outcome else { return }
          } catch {
            guard !Task.isCancelled else { return }
            SpeechAnalyzerListener.logger.error("No wake word recognizer: \(String(describing: error), privacy: .public)")
          }
          hasStarted.withLock { $0 = false }
          try? await Task.sleep(for: .seconds(2))
        }
      }
    }

    /// What is said before it works is left to the main recognizer.
    func add(_ element: WordFeed.Element) {
      if isListening { audio.yield(element) }
    }

    func stop() {
      audio.finish()
      task.cancel()
    }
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

  /// What one recognizer heard.
  private struct Words {
    var finalized = ""
    var volatile = ""
    /// The `forget()` this recognizer has reached; until it reaches the last one, its results are old words.
    var reached = 0
    /// Where in its audio the current words start.
    var start: CMTime?

    mutating func forget() {
      finalized = ""
      volatile = ""
    }

    mutating func add(_ text: String, isFinal: Bool) -> String {
      if isFinal {
        finalized = WordFeed.join(finalized, text)
        volatile = ""
      } else {
        volatile = text
      }
      return WordFeed.join(finalized, volatile)
    }
  }

  // MARK: - Private Properties
  private let lock = NSLock()
  private var audio: AsyncStream<Element>.Continuation?
  private var words = Words()
  private var secondWords = Words()
  /// The last `forget()`.
  private var requested = 0

  // MARK: - Methods
  /// A new stream of microphone audio. It keeps the last seconds while the recognizer gets ready.
  func open() -> AsyncStream<Element> {
    let (stream, continuation) = AsyncStream.makeStream(of: Element.self, bufferingPolicy: .bufferingNewest(400))
    lock.withLock {
      audio?.finish()
      audio = continuation
      words = Words(reached: requested)
      secondWords = Words(reached: requested)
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
      words.forget()
      secondWords.forget()
      requested += 1
      guard let audio else { return }
      audio.yield(.newWords(requested))
    }
  }

  /// The recognizer got as far as `forget()` number `number`, `time` into the audio.
  func begin(_ number: Int, at time: CMTime?, fromSecond: Bool = false) {
    lock.withLock {
      update(fromSecond) {
        $0.reached = number
        $0.start = time
      }
    }
  }

  /// A new recognizer takes over: its clock starts at zero, and it knows no earlier words.
  func restart(fromSecond: Bool = false) {
    lock.withLock {
      update(fromSecond) {
        $0.reached = requested
        $0.start = nil
      }
    }
  }

  /// - Parameter range: the audio the words were spoken in, when the recognizer knows it.
  /// - Parameter fromSecond: heard by the wake word's recognizer, whose words are kept apart.
  /// - Returns: all current words, or `nil` when `text` belongs to earlier ones.
  func add(_ text: String, range: CMTimeRange?, isFinal: Bool, fromSecond: Bool = false) -> String? {
    lock.withLock {
      update(fromSecond) { words in
        guard words.reached == requested else { return nil }
        if let start = words.start, let range, range.start + CMTime(value: 1, timescale: 20) < start { return nil }
        return words.add(text, isFinal: isFinal)
      }
    }
  }

  // MARK: - Private Methods
  /// Behind `lock`.
  private func update<T>(_ fromSecond: Bool, _ change: (inout Words) -> T) -> T {
    fromSecond ? change(&secondWords) : change(&words)
  }

  private static func join(_ a: String, _ b: String) -> String {
    let b = b.trimmingCharacters(in: .whitespaces)
    if a.isEmpty { return b }
    if b.isEmpty { return a }
    return a + " " + b
  }
}
