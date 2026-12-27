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

  @Test func everydayWordsDontWakeIt() {
    for talk in ["Hi Daniel, how are you?", "okay Delhi is hot", "Yeah, the little one", "yeah Dalia", "okay the lil one is mine", "Hey Dalia, come here", "hey darling",
                 "Hey daddy look", "Okay, that will be ten", "delete it", "okay, delete it", "Hi Dale", "Hi Delilah", "Hey Jaleel", "hey delete it", "Hey, delete the photo", "Hey Khalil", "يا داليا تعالي", "هي دليل واضح", "هل عندك أي دليل على هذا", "اي دليل تقصد"] {
      #expect(WakeWordMatcher.command(afterWakeWordIn: talk) == nil, "\(talk)")
    }
  }

  @Test func ignoresTheInvisibleMarksOfTheArabicRecognizer() {
    #expect(WakeWordMatcher.command(afterWakeWordIn: "\u{200F}يا دليل") == "")
    #expect(WakeWordMatcher.command(afterWakeWordIn: "\u{200F}يا دليل شو هي البترا") == "شو هي البترا")
    #expect(WakeWordMatcher.command(afterWakeWordIn: "رحنا امبارح \u{200F}هاي دليل") == "")
    #expect(WakeWordMatcher.command(afterWakeWordIn: "يَا دَلِيل") == "")
  }

  @Test func acceptsWhatTheEnglishRecognizerMakesOfTheName() {
    for heard in ["Hey, Daliel, what is Petra?", "Hey Dalel what is Petra", "Hey, Dalo. what is Petra", "Hey-Dalil what is Petra",
                  "Hey, Dallo, what is Petra", "Hey, Dali. what is Petra", "Hey, Dalu, what is Petra", "Hey, Dalilian what is Petra"] {
      #expect(WakeWordMatcher.command(afterWakeWordIn: heard) == "what is Petra", "\(heard)")
    }
    // From an iPhone, and "يا دليل" in English letters.
    for heard in ["Hey, Dalid.", "Hey, Delhi.", "Yeah, Dalil.", "Ya Dalil", "Yeah Daleel", "Yeah, Dalilian", "Yeah the Lilian",
                  "Hey, delete.", "hey Dil", "hey Dale", "hey Delilah", "hey Naheel", "Hey Nelil,"] {
      #expect(WakeWordMatcher.command(afterWakeWordIn: heard) == "", "\(heard)")
    }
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

  @Test func takesTheVoiceFromTheFirstMicrophoneChannel() throws {
    // Some routes turn the microphone into five channels, with the voice in the first.
    let layout = try #require(AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | 5))
    let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channelLayout: layout)
    let mono = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 3))
    buffer.frameLength = 3
    for channel in 0..<5 {
      for frame in 0..<3 { buffer.floatChannelData![channel][frame] = channel == 0 ? Float(frame + 1) / 4 : 0 }
    }

    let voice = try #require(VoiceAudioEngine.firstChannel(of: buffer, format: mono))
    #expect(voice.format.channelCount == 1)
    #expect(Array(UnsafeBufferPointer(start: voice.floatChannelData![0], count: Int(voice.frameLength))) == [0.25, 0.5, 0.75])

    buffer.frameLength = 0
    #expect(VoiceAudioEngine.firstChannel(of: buffer, format: mono) == nil)
  }
}

// MARK: - Question Recorder

struct QuestionRecorderTests {

  private let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!

  /// `seconds` of a 200 Hz tone at `decibels` (dBFS), in microphone-sized buffers.
  private func feed(_ recorder: QuestionRecorder, _ converter: QuestionRecorder.Converter,
                    decibels: Float, seconds: Double) -> [SpeechListenerEvent] {
    let amplitude = pow(10, decibels / 20) * Float(2).squareRoot()
    return (0..<Int(seconds * 48_000 / 2_400)).flatMap { _ -> [SpeechListenerEvent] in
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2_400)!
      buffer.frameLength = 2_400
      for frame in 0..<2_400 {
        buffer.floatChannelData![0][frame] = amplitude * sin(2 * .pi * 200 * Float(frame) / 48_000)
      }
      return recorder.add(buffer, with: converter)
    }
  }

  private func peak(_ wav: Data) -> Int {
    wav.dropFirst(44).withUnsafeBytes { raw in
      (0..<raw.count / 2).map { abs(Int(raw.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self))) }.max() ?? 0
    }
  }

  @Test func hearsQuietSpeechAndBringsItToANormalLevel() throws {
    let recorder = QuestionRecorder()
    let converter = try #require(QuestionRecorder.Converter(from: format))
    recorder.reset()
    #expect(feed(recorder, converter, decibels: -66, seconds: 1).isEmpty, "nothing to report between questions")

    recorder.start(afterWakeWord: false)
    #expect(!feed(recorder, converter, decibels: -66, seconds: 1).contains(.speechStarted))
    let speech = feed(recorder, converter, decibels: -50, seconds: 1.5)
    #expect(speech.contains(.speechStarted))
    let pause = feed(recorder, converter, decibels: -66, seconds: 2)
    #expect(pause.count { $0 == .speechEnded } == 1)

    let wav = try #require(recorder.finish())
    #expect(peak(wav) > 4_000, "-50 dB is a peak of about 150 before the gain")
    #expect(recorder.finish() == nil)
  }

  @Test func neverMakesNormalSpeechQuieterAndSurvivesSilence() {
    let loud = [Int16](repeating: 20_000, count: 1_000).withUnsafeBytes { Data($0) }
    #expect(SpeechGain.lifted(loud) == loud)
    #expect(SpeechGain.lifted(Data()) == Data())
    #expect(SpeechGain.lifted(Data(count: 2_000)) == Data(count: 2_000))
  }

  @Test func aQuestionStaysWithinWhatTheServerAccepts() throws {
    let recorder = QuestionRecorder()
    let converter = try #require(QuestionRecorder.Converter(from: format))
    recorder.reset()
    recorder.start(afterWakeWord: true)
    _ = feed(recorder, converter, decibels: -20, seconds: 33)
    let wav = try #require(recorder.finish())
    #expect(Double(wav.count - 44) / 32_000 <= TranscriptionRequest.maxDuration)
  }
}

// MARK: - Word Feed

struct WordFeedTests {

  private func seconds(_ start: Double, _ end: Double) -> CMTimeRange {
    CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), end: CMTime(seconds: end, preferredTimescale: 600))
  }

  @Test func joinsFinishedPhrasesWithTheCurrentOne() {
    let words = WordFeed()
    _ = words.open()
    #expect(words.add("What", range: nil, isFinal: false) == "What")
    #expect(words.add("What is Petra?", range: nil, isFinal: true) == "What is Petra?")
    #expect(words.add("Is it", range: nil, isFinal: false) == "What is Petra? Is it")
  }

  @Test func lateResultsOfTheLastQuestionDoNotLeakIntoTheNext() {
    let words = WordFeed()
    _ = words.open()
    _ = words.add("Tell me about Petra's health", range: seconds(0, 2), isFinal: false)
    words.forget()
    #expect(words.add("health, please", range: seconds(0, 2.2), isFinal: true) == nil, "before the recognizer got there")
    words.begin(1, at: CMTime(seconds: 2.5, preferredTimescale: 600))
    #expect(words.add("health, please", range: seconds(0, 2.4), isFinal: true) == nil, "after, but spoken before")
    #expect(words.add("About mansaf", range: seconds(2.5, 4), isFinal: false) == "About mansaf")
  }

  @Test func keepsTheTwoRecognizersApart() {
    let words = WordFeed()
    _ = words.open()
    #expect(words.add("Yeah, Dalilin", range: seconds(0, 1), isFinal: false) == "Yeah, Dalilin")
    #expect(words.add("يا دليل", range: seconds(0, 1), isFinal: true, fromSecond: true) == "يا دليل")
    #expect(words.add("شو", range: seconds(1, 2), isFinal: false, fromSecond: true) == "يا دليل شو")
    words.forget()
    words.begin(1, at: CMTime(seconds: 2, preferredTimescale: 600))
    #expect(words.add("Hey", range: seconds(2, 3), isFinal: false) == "Hey", "doesn't wait for the other one")
    #expect(words.add("دليل", range: seconds(0.5, 1), isFinal: true, fromSecond: true) == nil)
    // Its audio began a second later, so its clock is behind.
    words.begin(1, at: CMTime(seconds: 1, preferredTimescale: 600), fromSecond: true)
    #expect(words.add("يا", range: seconds(1, 2), isFinal: false, fromSecond: true) == "يا")
  }

  @Test func aNewRecognizerStartsItsOwnClock() {
    let words = WordFeed()
    _ = words.open()
    words.forget()
    words.begin(1, at: CMTime(seconds: 60, preferredTimescale: 600))
    words.restart()
    #expect(words.add("Hey Dalil", range: seconds(1, 2), isFinal: false) == "Hey Dalil")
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
    recognition: FakeRecognition? = nil,
    wakeWord: Bool = false,
    problemHold: Duration = .seconds(5)
  ) -> (VoiceAgentViewModel, FakeListener, FakeSpeaker) {
    let defaults = UserDefaults(suiteName: "VoiceAgentTests-\(UUID().uuidString)")!
    defaults.set(true, forKey: "voiceGuide.introShown")
    defaults.set(wakeWord, forKey: "voiceGuide.wakeWord")
    let listener = FakeListener()
    let speaker = FakeSpeaker()
    var timing = Self.timing
    timing.problemHold = problemHold
    let viewModel = VoiceAgentViewModel(chatService: chat, listener: listener, speaker: speaker,
                                        microphone: microphone, recognition: recognition, defaults: defaults, timing: timing)
    return (viewModel, listener, speaker)
  }

  /// Short enough to keep tests fast, long enough that steps don't race each other.
  private static let timing = VoiceAgentViewModel.Timing(
    endOfSpeech: .milliseconds(60), noSpeech: .seconds(5),
    linger: .seconds(5), problemHold: .seconds(5), preparing: .milliseconds(150)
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
    await waitUntil { viewModel.phase != .speaking }
    #expect(viewModel.phase == .idle, "it listens again only when asked to")
    #expect(viewModel.mascotEmotion == .happy)
    await waitUntil { !listener.isListening }
    #expect(!listener.isListening)
    #expect(viewModel.isPanelVisible, "the answer stays on screen")
  }

  @Test func talkAfterAnAnswerIsNotAQuestion() async {
    let chat = ScriptedAIChatService([
      .events([.started(conversationId: "c-1"), .text("Petra is pink."), .finished(emotion: .happy)]),
      .hang
    ])
    let recognition = FakeRecognition(.success("Hey Dalil, what is Petra?"))
    let (viewModel, listener, speaker) = await listening(chat, recognition, wakeWord: true)
    listener.send(.transcript("Hey Dalil what is Petra"))
    await waitUntil { speaker.isComplete }
    speaker.emit(.finished)
    await waitUntil { viewModel.phase == .waitingForWakeWord }
    #expect(viewModel.phase == .waitingForWakeWord)

    // People go on talking to each other.
    listener.send(.speechStarted)
    listener.send(.transcript("so what changed is the build"))
    listener.send(.speechEnded)
    try? await Task.sleep(for: .milliseconds(150))
    #expect(viewModel.phase == .waitingForWakeWord)
    #expect(recognition.requests.count == 1)
    #expect(chat.requests.count == 1)
    #expect(viewModel.reply == "Petra is pink.")

    listener.send(.transcript("so what changed is the build hey Dalil is it old"))
    await waitUntil { chat.requests.count == 2 }
    #expect(chat.requests.last?.conversationId == "c-1", "the wake word continues the conversation")
  }

  @Test func wakesByTheSecondRecognizerAndKeepsItsWords() async {
    let chat = ScriptedAIChatService([.hang])
    let (viewModel, listener, _) = makeViewModel(chat: chat, wakeWord: true)
    viewModel.activate()
    await waitUntil { listener.isListening }
    listener.send(.ready)
    await waitUntil { viewModel.phase == .waitingForWakeWord }

    listener.send(.transcript("Yeah, Dalilin"))
    listener.send(.secondTranscript("\u{200F}يا دليل شو"))
    listener.send(.transcript("Yeah, Dalilin, show he al better up"))
    listener.send(.secondTranscript("\u{200F}يا دليل شو هي البترا"))
    await waitUntil { viewModel.phase == .thinking }
    #expect(chat.requests.first?.message == "شو هي البترا")
  }

  @Test func theAppLanguageWinsWhenBothHearTheWakeWord() async {
    let chat = ScriptedAIChatService([.hang])
    let (viewModel, listener, _) = makeViewModel(chat: chat, wakeWord: true)
    viewModel.activate()
    await waitUntil { listener.isListening }
    listener.send(.ready)
    await waitUntil { viewModel.phase == .waitingForWakeWord }

    listener.send(.secondTranscript("هاي دليل وات"))
    listener.send(.transcript("Hey Dalil what is Petra"))
    listener.send(.secondTranscript("هاي دليل وات از بترا"))
    await waitUntil { viewModel.phase == .thinking }
    #expect(chat.requests.first?.message == "what is Petra")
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

  @Test func theNextTapKeepsTheConversation() async {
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
    await waitUntil { viewModel.phase == .idle && !listener.isListening }

    viewModel.oryxTapped()
    await waitUntil { listener.isListening }
    listener.send(.ready)
    await waitUntil { viewModel.phase == .listening }
    listener.send(.transcript("Is it old"))
    await waitUntil { chat.requests.count == 2 }
    #expect(chat.requests[1].message == "Is it old", "the first question's words are forgotten")
    #expect(listener.finishCount == 2)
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

  // MARK: Getting ready

  @Test func tapWorksWhileTheWakeWordModelGetsReady() async {
    let (viewModel, listener, _) = makeViewModel(recognition: FakeRecognition(.success("")), wakeWord: true)
    viewModel.activate()
    #expect(viewModel.phase == .idle, "nothing looks busy while the model loads")
    listener.send(.microphoneOpen)
    listener.send(.preparing)
    await waitUntil { viewModel.isDownloadingModel }
    #expect(viewModel.phase == .idle, "no green dot before the wake word is heard")
    viewModel.oryxTapped()
    #expect(viewModel.phase == .listening)
    #expect(listener.listenCount == 1)
    viewModel.closePanel()
    #expect(viewModel.phase == .idle)
    listener.send(.ready)
    await waitUntil { viewModel.phase == .waitingForWakeWord }
    #expect(viewModel.phase == .waitingForWakeWord)
  }

  @Test func tapBeforeTheMicrophoneIsOpenListensOnceItIs() async {
    let (viewModel, listener, _) = makeViewModel(recognition: FakeRecognition(.success("")), wakeWord: true)
    viewModel.activate()
    viewModel.oryxTapped()
    #expect(viewModel.phase == .preparing)
    #expect(viewModel.isPanelVisible)
    listener.send(.microphoneOpen)
    await waitUntil { viewModel.phase == .listening }
    #expect(viewModel.phase == .listening)
    #expect(listener.listenCount == 1)
  }

  @Test func closingWhileGettingReadyCancelsTheQuestion() async {
    let (viewModel, listener, _) = makeViewModel(recognition: FakeRecognition(.success("")), wakeWord: true)
    viewModel.activate()
    viewModel.oryxTapped()
    viewModel.closePanel()
    #expect(viewModel.phase == .idle)
    listener.send(.ready)
    await waitUntil { viewModel.phase == .waitingForWakeWord }
    #expect(viewModel.phase == .waitingForWakeWord, "the wake word goes on, the question doesn't")
    #expect(!viewModel.isPanelVisible)
  }

  @Test func aMicrophoneThatNeverOpensIsReported() async {
    let (viewModel, listener, _) = makeViewModel(recognition: FakeRecognition(.success("")))
    viewModel.activate()
    viewModel.oryxTapped()
    await waitUntil { viewModel.phase != .preparing }
    #expect(viewModel.phase == .problem(VoiceAgentViewModel.message(for: VoiceAgentError.audioUnavailable)))
    viewModel.oryxTapped()
    #expect(listener.listenCount == 2, "the next tap starts afresh")
  }

  @Test func theWakeWordTriesAgainAfterAMicrophoneThatDidNotOpen() async {
    let (viewModel, listener, _) = makeViewModel(recognition: FakeRecognition(.success("")), wakeWord: true,
                                                 problemHold: .milliseconds(20))
    viewModel.activate()
    viewModel.oryxTapped()
    await waitUntil { listener.listenCount == 2 }
    #expect(listener.listenCount == 2)
    #expect(listener.neededWords)
    listener.send(.ready)
    await waitUntil { viewModel.phase == .waitingForWakeWord }
    #expect(viewModel.phase == .waitingForWakeWord)
  }

  @Test func theWakeWordDoesNotRepeatAnError() async {
    let (viewModel, listener, _) = makeViewModel(recognition: FakeRecognition(.success("")), wakeWord: true,
                                                 problemHold: .milliseconds(20))
    viewModel.activate()
    listener.send(.microphoneOpen)
    listener.fail(VoiceAgentError.languageUnavailable)
    await waitUntil { viewModel.isPanelVisible }
    await waitUntil { !viewModel.isPanelVisible }
    #expect(viewModel.phase == .idle)
    #expect(listener.listenCount == 1, "the same message would come up again and again")
  }

  @Test func withoutTheServerAQuestionWaitsForTheWords() async {
    let (viewModel, listener, _) = makeViewModel()
    viewModel.activate()
    viewModel.oryxTapped()
    listener.send(.microphoneOpen)
    listener.send(.preparing)
    await waitUntil { viewModel.isDownloadingModel }
    #expect(viewModel.phase == .preparing)
    listener.send(.ready)
    await waitUntil { viewModel.phase == .listening }
    #expect(viewModel.phase == .listening)
  }

  // MARK: Server transcription

  private func listening(
    _ chat: ScriptedAIChatService, _ recognition: FakeRecognition, wakeWord: Bool = false
  ) async -> (VoiceAgentViewModel, FakeListener, FakeSpeaker) {
    let (viewModel, listener, speaker) = makeViewModel(chat: chat, recognition: recognition, wakeWord: wakeWord)
    viewModel.activate()
    if !wakeWord { viewModel.oryxTapped() }
    await waitUntil { listener.isListening }
    listener.send(.ready)
    await waitUntil { viewModel.phase == (wakeWord ? .waitingForWakeWord : .listening) }
    return (viewModel, listener, speaker)
  }

  @Test func asksWhatTheServerHeardInsteadOfTheMisheardPreview() async {
    let chat = ScriptedAIChatService([.hang])
    let recognition = FakeRecognition(.success("Make a post about mansaf"))
    let (viewModel, listener, _) = await listening(chat, recognition)
    #expect(!listener.neededWords, "the server hears the question, so the phone's recognizer is optional")

    listener.send(.speechStarted)
    listener.send(.level(0.4))
    listener.send(.transcript("Make a bust"))
    await waitUntil { viewModel.heard == "Make a bust" }
    #expect(viewModel.microphoneLevel == 0.4)
    listener.send(.speechEnded)
    await waitUntil { !chat.requests.isEmpty }
    #expect(viewModel.heard == "Make a post about mansaf")
    #expect(chat.requests.first?.message == "Make a post about mansaf")
    #expect(chat.requests.first?.isSpoken == true)
    #expect(recognition.requests.first?.audio == listener.recording)
  }

  @Test func arabicIsHeardAndAnsweredInArabicWithoutOnDeviceWords() async {
    let chat = ScriptedAIChatService([.hang])
    let (viewModel, listener, speaker) = await listening(chat, FakeRecognition(.success("افتح البترا")))
    listener.send(.speechStarted)
    listener.send(.speechEnded)
    await waitUntil { !chat.requests.isEmpty }
    #expect(chat.requests.first?.message == "افتح البترا")
    #expect(viewModel.heard == "افتح البترا")
    #expect(speaker.language == .arabic)
  }

  @Test func asksTheOnDeviceWordsWhenTheServerCannotBeReached() async {
    let chat = ScriptedAIChatService([.hang])
    let (viewModel, listener, _) = await listening(chat, FakeRecognition(.failure(.network)))
    listener.send(.transcript("What is Petra"))
    await waitUntil { !chat.requests.isEmpty }
    #expect(chat.requests.first?.message == "What is Petra")
    #expect(viewModel.phase == .thinking)
  }

  @Test func waitsWhileTheVoiceGoesOnWithoutNewWords() async {
    let chat = ScriptedAIChatService([.hang])
    let recognition = FakeRecognition(.success("What is Petra"))
    let (viewModel, listener, _) = await listening(chat, recognition)
    listener.send(.speechStarted)
    listener.send(.transcript("What"))
    try? await Task.sleep(for: .milliseconds(100))
    #expect(viewModel.phase == .listening, "one pause in the words is not the end")
    await waitUntil { !chat.requests.isEmpty }
    #expect(chat.requests.count == 1, "but a noisy room doesn't keep it waiting forever")
  }

  @Test func aNoiseAfterATapGetsASecondChanceThenAMessage() async {
    let recognition = FakeRecognition(.failure(.validation(reason: "Not caught.")))
    let (viewModel, listener, _) = await listening(ScriptedAIChatService([]), recognition)
    listener.send(.speechStarted)
    listener.send(.speechEnded)
    await waitUntil { recognition.requests.count == 1 && viewModel.phase == .listening }
    #expect(viewModel.phase == .listening)
    listener.send(.speechStarted)
    listener.send(.speechEnded)
    await waitUntil { viewModel.phase == .problem("Not caught.") }
    #expect(viewModel.phase == .problem("Not caught."))
  }

  @Test func aNoiseAfterTheWakeWordDoesNotListenAgain() async {
    let recognition = FakeRecognition(.failure(.validation(reason: "Not caught.")))
    let (viewModel, listener, _) = await listening(ScriptedAIChatService([]), recognition, wakeWord: true)
    listener.send(.transcript("Hey Dalil"))
    await waitUntil { viewModel.phase == .listening }
    listener.send(.speechStarted)
    listener.send(.speechEnded)
    listener.send(.speechStarted)
    listener.send(.speechEnded)
    await waitUntil { viewModel.phase == .problem("Not caught.") }
    #expect(viewModel.phase == .problem("Not caught."))
    #expect(recognition.requests.count == 1)
  }

  @Test func aTapSendsSpeechTooQuietToNotice() async {
    let chat = ScriptedAIChatService([.hang])
    let (viewModel, _, _) = await listening(chat, FakeRecognition(.success("Open settings")))
    viewModel.oryxTapped()
    await waitUntil { !chat.requests.isEmpty }
    #expect(chat.requests.first?.message == "Open settings")
  }

  @Test func theWakeWordAloneKeepsListeningForTheQuestion() async {
    let chat = ScriptedAIChatService([.hang])
    let recognition = FakeRecognition(.success("Hey Dalil, how old is it?"))
    let (viewModel, listener, _) = await listening(chat, recognition, wakeWord: true)
    #expect(listener.neededWords)
    listener.send(.transcript("Hey Dalil"))
    await waitUntil { viewModel.phase == .listening }
    listener.send(.speechStarted)
    listener.send(.speechEnded)
    try? await Task.sleep(for: .milliseconds(40))
    #expect(viewModel.phase == .listening)
    #expect(recognition.requests.isEmpty)

    listener.send(.transcript("how old is"))
    await waitUntil { !chat.requests.isEmpty }
    #expect(chat.requests.first?.message == "how old is it", "without the wake word")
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

  @Test func closingThePanelStopsListening() async {
    let (viewModel, listener, _) = makeViewModel()
    viewModel.activate()
    viewModel.oryxTapped()
    await waitUntil { listener.isListening }
    listener.send(.ready)
    await waitUntil { viewModel.phase == .listening }

    viewModel.closePanel()
    #expect(!viewModel.isPanelVisible)
    #expect(viewModel.phase == .idle)
    await waitUntil { !listener.isListening }
    #expect(!listener.isListening)
  }

  @Test func aNarrationIsNotTheUsersQuestion() async {
    let chat = ScriptedAIChatService([
      .events([.started(conversationId: "c-1"), .text("Petra is pink."), .finished(emotion: .happy)]),
      .hang
    ])
    let recognition = FakeRecognition(.success("What is Petra"))
    let (viewModel, listener, speaker) = await listening(chat, recognition, wakeWord: true)
    viewModel.narrationStarted()
    #expect(viewModel.phase == .waitingForWakeWord, "nothing to end: the wake word goes on")
    #expect(listener.finishCount == 0)

    viewModel.oryxTapped()
    listener.send(.speechStarted)
    listener.send(.speechEnded)
    await waitUntil { speaker.isComplete }
    speaker.emit(.finished)
    await waitUntil { viewModel.phase == .waitingForWakeWord }
    #expect(!viewModel.isInConversation)

    // While it listens to the next question, the user plays the place's narration.
    viewModel.oryxTapped()
    #expect(viewModel.isInConversation)
    let finished = listener.finishCount
    viewModel.narrationStarted()
    #expect(viewModel.phase == .waitingForWakeWord)
    #expect(!viewModel.isInConversation)
    #expect(!viewModel.isPanelVisible)
    #expect(listener.finishCount == finished + 1, "what was heard so far is forgotten")
    listener.send(.speechStarted)
    listener.send(.speechEnded)
    try? await Task.sleep(for: .milliseconds(150))
    #expect(recognition.requests.count == 1)
    #expect(chat.requests.count == 1)

    viewModel.oryxTapped()
    listener.send(.speechStarted)
    listener.send(.speechEnded)
    await waitUntil { chat.requests.count == 2 }
    #expect(chat.requests.last?.conversationId == "c-1", "the conversation goes on afterwards")
  }

  @Test func aNarrationStopsTheAnswer() async {
    let chat = ScriptedAIChatService([.hang])
    let (viewModel, listener, speaker) = await listening(chat, FakeRecognition(.success("What is Petra")))
    listener.send(.speechStarted)
    listener.send(.speechEnded)
    await waitUntil { !chat.requests.isEmpty }
    let stopsBefore = speaker.stopCount
    viewModel.narrationStarted()
    #expect(viewModel.phase == .idle)
    #expect(speaker.stopCount > stopsBefore)
    await waitUntil { chat.cancelled }
    #expect(chat.cancelled)
  }

  @Test func closingThePanelStopsTheAnswer() async {
    let chat = ScriptedAIChatService([.hang])
    let (viewModel, listener, speaker) = makeViewModel(chat: chat)
    viewModel.activate()
    viewModel.oryxTapped()
    await waitUntil { listener.isListening }
    listener.send(.ready)
    listener.send(.transcript("Tell me everything"))
    await waitUntil { viewModel.phase == .thinking }

    let stopsBefore = speaker.stopCount
    viewModel.closePanel()
    #expect(!viewModel.isPanelVisible)
    #expect(viewModel.phase == .idle)
    #expect(viewModel.reply.isEmpty)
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
  private(set) var neededWords = false
  private(set) var finishCount = 0
  let recording = Data([1, 2, 3])

  func startQuestion(afterWakeWord: Bool) {}
  func forgetWords() {}
  func finishQuestion() -> Data? {
    finishCount += 1
    return recording
  }

  func listen(language: ContentLanguage, needsWords: Bool) -> AsyncThrowingStream<SpeechListenerEvent, Error> {
    listenCount += 1
    neededWords = needsWords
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

  func fail(_ error: Error) {
    continuation?.finish(throwing: error)
  }
}

@MainActor
private final class FakeSpeaker: VoiceSpeakerProtocol {
  let updates: AsyncStream<VoiceSpeakerUpdate>
  private let continuation: AsyncStream<VoiceSpeakerUpdate>.Continuation
  private(set) var text = ""
  private(set) var isComplete = false
  private(set) var stopCount = 0
  private(set) var language: ContentLanguage?

  init() {
    (updates, continuation) = AsyncStream.makeStream()
  }

  func start(language: ContentLanguage) {
    self.language = language
    text = ""
    isComplete = false
  }

  func append(_ text: String) { self.text += text }
  func finish() { isComplete = true }
  func stop() { stopCount += 1 }
  func emit(_ update: VoiceSpeakerUpdate) { continuation.yield(update) }
}

private final class FakeRecognition: SpeechRecognitionServiceProtocol, @unchecked Sendable {
  private let result: Result<String, DataError>
  private let lock = NSLock()
  private var received: [TranscriptionRequest] = []
  var requests: [TranscriptionRequest] { lock.withLock { received } }

  init(_ result: Result<String, DataError>) {
    self.result = result
  }

  func transcribe(_ request: TranscriptionRequest) async throws -> String {
    lock.withLock { received.append(request) }
    return try result.get()
  }
}

private struct FakeMicrophone: MicrophonePermissionProviding {
  var status: MicrophonePermission
  func request() async -> Bool { status == .granted }
}
