//
//  VoiceAgentTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 08/12/2026.
//

import AVFoundation
import Foundation
import Testing
@testable import Dalil

// MARK: - Wake Word

struct WakeWordMatcherTests {

  @Test func findsTheArabicAndEnglishWakePhrasesAndReturnsWhatFollows() {
    #expect(WakeWordMatcher.command(afterWakeWordIn: "يا دليل، شو هي البترا؟") == "شو هي البترا")
    #expect(WakeWordMatcher.command(afterWakeWordIn: "يادليل متى بنيت البترا") == "متى بنيت البترا")
    #expect(WakeWordMatcher.command(afterWakeWordIn: "Hey Dalil, when was Petra built?") == "when was Petra built")
    #expect(WakeWordMatcher.command(afterWakeWordIn: "hey daleel tell me about Wadi Rum") == "tell me about Wadi Rum")
    #expect(WakeWordMatcher.command(afterWakeWordIn: "OK Dalil") == "")
  }

  @Test func needsAGreetingBeforeTheName() {
    #expect(WakeWordMatcher.command(afterWakeWordIn: "Dalil is a great app") == nil)
    #expect(WakeWordMatcher.command(afterWakeWordIn: "هذا دليل سياحي") == nil)
    #expect(WakeWordMatcher.command(afterWakeWordIn: "they dalil") == nil, "\"hey\" inside another word doesn't count")
    #expect(WakeWordMatcher.command(afterWakeWordIn: "") == nil)
  }

  @Test func usesTheLastWakePhrase() {
    #expect(WakeWordMatcher.command(afterWakeWordIn: "hey dalil stop. Hey Dalil what about Amra") == "what about Amra")
  }
}

// MARK: - Speech Chunker

struct SpeechChunkerTests {

  @Test func startsWithTheFirstSentenceThenGroupsLongerPieces() {
    var chunker = SpeechChunker()
    var pieces: [String] = []
    for word in "Petra is a famous city in Jordan. It was carved by the Nabataeans. It is pink. They traded spices and incense across the desert. ".split(separator: " ") {
      pieces += chunker.append(word + " ")
    }
    if let rest = chunker.flush() { pieces.append(rest) }
    #expect(pieces.first == "Petra is a famous city in Jordan.")
    #expect(pieces.count == 2)
    #expect(pieces.joined(separator: " ") == "Petra is a famous city in Jordan. It was carved by the Nabataeans. It is pink. They traded spices and incense across the desert.")
  }

  @Test func doesNotCutInsideNumbersOrBeforeTheSpaceArrives() {
    var chunker = SpeechChunker(firstMinLength: 5)
    #expect(chunker.append("It costs 3.5 dinars today.").isEmpty, "no space after the final period yet")
    #expect(chunker.append(" More") == ["It costs 3.5 dinars today."])
  }

  @Test func cutsArabicSentencesAndLongTextWithoutPunctuation() {
    var chunker = SpeechChunker(firstMinLength: 5)
    #expect(chunker.append("البترا مدينة وردية؟ ") == ["البترا مدينة وردية؟"])

    var long = SpeechChunker(maxLength: 20)
    let pieces = long.append("one two three four five six seven eight")
    #expect(pieces.first == "one two three four")
  }

  @Test func cleansMarkdownLinksAndURLs() {
    #expect(SpeechChunker.cleaned("**Petra** is in [Jordan](https://x.y). See https://visitjordan.com") == "Petra is in Jordan. See")
    #expect(SpeechChunker.cleaned("- one\n- two") == "one\ntwo")
  }
}

// MARK: - PCM

struct VoicePCMTests {

  @Test func convertsLittleEndianPCM16ToFloatSamples() throws {
    let data = Data([0x00, 0x00, 0xFF, 0x7F, 0x00, 0x80, 0x00, 0x40])
    let buffer = try #require(VoiceAudioEngine.playbackBuffer(fromPCM16: data))
    #expect(buffer.frameLength == 4)
    #expect(buffer.format.sampleRate == 24_000)
    let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: 4))
    #expect(samples[0] == 0)
    #expect(abs(samples[1] - 1) < 0.001)
    #expect(samples[2] == -1)
    #expect(samples[3] == 0.5)
  }

  @Test func ignoresEmptyAudio() {
    #expect(VoiceAudioEngine.playbackBuffer(fromPCM16: Data()) == nil)
    #expect(VoiceAudioEngine.playbackBuffer(fromPCM16: Data([0x01])) == nil)
  }
}

// MARK: - Supabase Repository

struct SupabaseSpeechRepositoryTests {

  private func makeRepository(_ handler: @escaping StubURLProtocol.Handler) -> SupabaseSpeechRepository {
    let (session, baseURL) = StubURLProtocol.make(handler: handler)
    return SupabaseSpeechRepository(
      functionURL: baseURL.appending(path: "functions/v1/ai-voice"),
      headers: ["apikey": "publishable-key", "Authorization": "Bearer publishable-key"],
      accessToken: { "access-1" },
      session: session
    )
  }

  private func collect(_ stream: AsyncThrowingStream<Data, Error>) async throws -> [Data] {
    var chunks: [Data] = []
    for try await chunk in stream { chunks.append(chunk) }
    return chunks
  }

  @Test func postsTheTextWithTheUserTokenAndStreamsTheAudioInEvenChunks() async throws {
    let audio = Data((0..<(SupabaseSpeechRepository.chunkSize + 101)).map { UInt8($0 % 251) })
    let repository = makeRepository { request in
      #expect(request.httpMethod == "POST")
      #expect(request.url?.path() == "/functions/v1/ai-voice")
      #expect(request.bearerToken == "access-1")
      #expect(request.value(forHTTPHeaderField: "apikey") == "publishable-key")
      let body = (try? JSONSerialization.jsonObject(with: request.bodyData ?? Data())) as? [String: Any] ?? [:]
      #expect(body["text"] as? String == "Petra is pink.")
      #expect(body["language"] as? String == "en")
      return StubURLProtocol.Response(status: 200, body: audio)
    }
    let chunks = try await collect(repository.streamSpeech(SpeechRequest(text: "Petra is pink.", language: "en")))
    #expect(chunks.first?.count == SupabaseSpeechRepository.chunkSize)
    #expect(chunks.allSatisfy { $0.count % 2 == 0 })
    #expect(chunks.reduce(0) { $0 + $1.count } == audio.count - 1, "the odd last byte is dropped")
  }

  @Test func mapsTheDailyLimitToAValidationError() async {
    let repository = makeRepository { _ in
      .json(429, #"{"error":true,"code":"rate_limited","reason":"The guide's voice is resting for today."}"#)
    }
    await #expect(throws: DataError.validation(reason: "The guide's voice is resting for today.")) {
      _ = try await collect(repository.streamSpeech(SpeechRequest(text: "Hi", language: "en")))
    }
  }

  @Test func inMemoryRepositoryAlwaysFallsBackToTheDeviceVoice() async {
    await #expect(throws: DataError.network) {
      for try await _ in InMemorySpeechRepository().streamSpeech(SpeechRequest(text: "Hi")) {}
    }
  }
}

// MARK: - View Model

@MainActor
struct VoiceAgentViewModelTests {

  private func makeViewModel(
    chat: ScriptedAIChatService = ScriptedAIChatService([]),
    microphone: FakeMicrophone = FakeMicrophone(status: .granted),
    wakeWord: Bool = false
  ) -> (VoiceAgentViewModel, FakeListener, FakeSpeaker) {
    let defaults = UserDefaults(suiteName: "VoiceAgentTests-\(UUID().uuidString)")!
    defaults.set(true, forKey: "voiceGuide.introShown")
    defaults.set(wakeWord, forKey: "voiceGuide.wakeWord")
    let listener = FakeListener()
    let speaker = FakeSpeaker()
    let viewModel = VoiceAgentViewModel(chatService: chat, listener: listener, speaker: speaker,
                                        microphone: microphone, defaults: defaults, timing: Self.timing)
    return (viewModel, listener, speaker)
  }

  /// Short enough to keep tests fast, long enough that steps don't race each other.
  private static let timing = VoiceAgentViewModel.Timing(
    endOfSpeech: .milliseconds(60), noSpeech: .seconds(5), followUp: .milliseconds(80),
    linger: .seconds(5), problemHold: .seconds(5)
  )

  /// Lets the tasks run until `condition` holds (or gives up after ~2 s).
  private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<400 where !condition() {
      try? await Task.sleep(for: .milliseconds(5))
    }
  }

  @Test func tapListensAsksTheGuideSpeaksTheReplyThenClosesTheMicrophone() async {
    let chat = ScriptedAIChatService([
      .events([.started(conversationId: "c-1"), .text("Around "), .text("312 BCE."), .finished(emotion: .happy)])
    ])
    let (viewModel, listener, speaker) = makeViewModel(chat: chat)
    viewModel.activate()
    #expect(viewModel.phase == .idle, "no wake word: the microphone stays closed")

    viewModel.oryxTapped()
    #expect(viewModel.isPanelVisible)
    await waitUntil { listener.isListening }
    listener.send(.ready)
    await waitUntil { viewModel.phase == .listening }
    #expect(viewModel.mascotEmotion == .listening)

    listener.send(.transcript("When was"))
    listener.send(.transcript("When was Petra built"))
    await waitUntil { viewModel.phase == .thinking }
    #expect(viewModel.heard == "When was Petra built")
    #expect(chat.requests.first?.message == "When was Petra built")

    await waitUntil { speaker.isComplete }
    #expect(speaker.text == "Around 312 BCE.")
    #expect(viewModel.reply == "Around 312 BCE.")

    speaker.emit(.talking(true))
    await waitUntil { viewModel.phase == .speaking }
    #expect(viewModel.isMascotTalking)

    speaker.emit(.talking(false))
    speaker.emit(.finished)
    await waitUntil { viewModel.isFollowUp }
    #expect(viewModel.phase == .listening, "listens for a follow-up without the wake word")
    #expect(viewModel.mascotEmotion == .happy)

    // Nobody follows up: back to rest, microphone closed, answer still on screen.
    await waitUntil { viewModel.phase == .idle }
    await waitUntil { !listener.isListening }
    #expect(!listener.isListening)
    #expect(viewModel.isPanelVisible)
  }

  @Test func handsOverAnActionWhileTheVoiceKeepsReading() async {
    let chat = ScriptedAIChatService([
      .events([.started(conversationId: "c-1"), .action(.openScreen(.settings)), .text("Opening settings."), .finished(emotion: .happy)]),
    ])
    let (viewModel, listener, speaker) = makeViewModel(chat: chat)
    viewModel.activate()
    viewModel.oryxTapped()
    await waitUntil { listener.isListening }
    listener.send(.ready)
    listener.send(.transcript("Open settings"))
    await waitUntil { viewModel.requestedAction != nil }
    #expect(chat.requests.first?.supportsActions == true)
    #expect(speaker.isComplete)
    #expect(speaker.text == "Opening settings.")
    #expect(viewModel.takeAction() == .openScreen(.settings))
    #expect(viewModel.takeAction() == nil)
  }

  @Test func followUpKeepsTheConversation() async {
    let chat = ScriptedAIChatService([
      .events([.started(conversationId: "c-1"), .text("Petra is pink."), .finished(emotion: .happy)]),
      .events([.started(conversationId: "c-1"), .text("Yes."), .finished(emotion: .happy)])
    ])
    let (viewModel, listener, speaker) = makeViewModel(chat: chat)
    viewModel.activate()
    viewModel.oryxTapped()
    await waitUntil { listener.isListening }
    listener.send(.ready)
    listener.send(.transcript("What is Petra"))
    await waitUntil { speaker.isComplete }
    speaker.emit(.finished)
    await waitUntil { viewModel.isFollowUp }

    listener.send(.transcript("What is Petra Is it old"))
    await waitUntil { chat.requests.count == 2 }
    #expect(chat.requests[1].message == "Is it old", "only the new words, not the first question again")
    #expect(chat.requests[1].conversationId == "c-1")
  }

  @Test func wakeWordWaitsThenHearsTheQuestionAfterIt() async {
    let chat = ScriptedAIChatService([.hang])
    let (viewModel, listener, _) = makeViewModel(chat: chat, wakeWord: true)
    viewModel.setPlace(VoicePlaceContext(id: "petra", name: "Petra"))
    viewModel.activate()
    await waitUntil { listener.isListening }
    listener.send(.ready)
    await waitUntil { viewModel.phase == .waitingForWakeWord }
    #expect(!viewModel.isPanelVisible)

    listener.send(.transcript("so we went there yesterday"))
    try? await Task.sleep(for: .milliseconds(30))
    #expect(viewModel.phase == .waitingForWakeWord)

    listener.send(.transcript("so we went there yesterday hey Dalil how old is it"))
    await waitUntil { viewModel.phase != .waitingForWakeWord }
    #expect(viewModel.isPanelVisible)
    #expect(viewModel.heard == "how old is it")
    await waitUntil { viewModel.phase == .thinking }
    #expect(chat.requests.first?.message == "how old is it")
    #expect(chat.requests.first?.placeId == "petra", "questions focus on the open place")
  }

  @Test func tappingWhileItTalksInterruptsAndListensAgain() async {
    let chat = ScriptedAIChatService([.hang])
    let (viewModel, listener, speaker) = makeViewModel(chat: chat)
    viewModel.activate()
    viewModel.oryxTapped()
    await waitUntil { listener.isListening }
    listener.send(.ready)
    listener.send(.transcript("Tell me everything"))
    await waitUntil { viewModel.phase == .thinking }

    let stopsBefore = speaker.stopCount
    viewModel.oryxTapped()
    #expect(viewModel.phase == .listening)
    #expect(speaker.stopCount > stopsBefore)
    await waitUntil { chat.cancelled }
    #expect(chat.cancelled)
  }

  @Test func refusedMicrophoneShowsTheSettingsButton() async {
    let (viewModel, listener, _) = makeViewModel(microphone: FakeMicrophone(status: .denied))
    viewModel.activate()
    viewModel.oryxTapped()
    guard case .problem = viewModel.phase else {
      Issue.record("expected a problem, got \(viewModel.phase)")
      return
    }
    #expect(viewModel.needsMicrophoneSettings)
    #expect(viewModel.mascotEmotion == .sad)
    #expect(!listener.isListening)
  }

  @Test func chatErrorsAreShownAndTheVoiceStops() async {
    let chat = ScriptedAIChatService([.failure(DataError.network, after: [])])
    let (viewModel, listener, speaker) = makeViewModel(chat: chat)
    viewModel.activate()
    viewModel.oryxTapped()
    await waitUntil { listener.isListening }
    listener.send(.ready)
    listener.send(.transcript("Hello"))
    await waitUntil {
      if case .problem = viewModel.phase { return true } else { return false }
    }
    #expect(viewModel.phase == .problem(AIChatViewModel.friendlyMessage(for: DataError.network)))
    #expect(speaker.stopCount > 0)
  }

  @Test func hidingTheOryxClosesTheWakeWordMicrophone() async {
    let (viewModel, listener, _) = makeViewModel(wakeWord: true)
    viewModel.activate()
    await waitUntil { listener.isListening }
    listener.send(.ready)
    await waitUntil { viewModel.phase == .waitingForWakeWord }

    viewModel.hideOryx()
    #expect(viewModel.phase == .idle)
    await waitUntil { !listener.isListening }
    #expect(!listener.isListening)

    viewModel.showOryx()
    await waitUntil { listener.isListening }
    #expect(listener.listenCount == 2)
  }

  @Test func deactivateGoesQuiet() async {
    let (viewModel, listener, speaker) = makeViewModel(wakeWord: true)
    viewModel.activate()
    await waitUntil { listener.isListening }
    viewModel.deactivate()
    #expect(viewModel.phase == .idle)
    #expect(!viewModel.isPanelVisible)
    #expect(speaker.stopCount > 0)
    await waitUntil { !listener.isListening }
    #expect(!listener.isListening)
  }
}

// MARK: - Test Doubles

@MainActor
private final class FakeListener: SpeechListenerProtocol {
  private var continuation: AsyncThrowingStream<SpeechListenerEvent, Error>.Continuation?
  private(set) var isListening = false
  private(set) var listenCount = 0

  func listen(language: ContentLanguage) -> AsyncThrowingStream<SpeechListenerEvent, Error> {
    listenCount += 1
    let (stream, continuation) = AsyncThrowingStream.makeStream(of: SpeechListenerEvent.self)
    self.continuation = continuation
    isListening = true
    continuation.onTermination = { [weak self] _ in
      Task { @MainActor in self?.isListening = false }
    }
    return stream
  }

  func send(_ event: SpeechListenerEvent) {
    continuation?.yield(event)
  }
}

@MainActor
private final class FakeSpeaker: VoiceSpeakerProtocol {
  let updates: AsyncStream<VoiceSpeakerUpdate>
  private let continuation: AsyncStream<VoiceSpeakerUpdate>.Continuation
  private(set) var text = ""
  private(set) var isComplete = false
  private(set) var stopCount = 0

  init() {
    (updates, continuation) = AsyncStream.makeStream()
  }

  func start(language: ContentLanguage) {
    text = ""
    isComplete = false
  }

  func append(_ text: String) { self.text += text }
  func finish() { isComplete = true }
  func stop() { stopCount += 1 }
  func emit(_ update: VoiceSpeakerUpdate) { continuation.yield(update) }
}

private struct FakeMicrophone: MicrophonePermissionProviding {
  var status: MicrophonePermission
  func request() async -> Bool { status == .granted }
}
