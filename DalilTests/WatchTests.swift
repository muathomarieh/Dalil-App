//
//  WatchTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 15/12/2026.
//

import AVFoundation
import Foundation
import Testing
@testable import Dalil

// The Apple Watch app's shared pieces (docs/AI_PLAN.md §12): the iPhone ↔ watch messages, the
// recorder's speech detection and WAV writer, and server transcription. The watch target compiles
// these same files.

// MARK: - Watch Link

struct WatchLinkTests {

  @Test func messagesRoundTripThroughPropertyLists() {
    let messages: [WatchLinkMessage] = [
      .watchStatus(userId: "user-1"),
      .watchStatus(userId: nil),
      .signIn(WatchSignInToken(tokenHash: "hash-1", userId: "user-1")),
      .signOut,
      .unavailable(reason: "Open Dalil on your iPhone and try again.")
    ]
    for message in messages {
      #expect(WatchLinkMessage(dictionary: message.dictionary) == message)
    }
  }

  @Test func ignoresUnknownOrIncompleteMessages() {
    #expect(WatchLinkMessage(dictionary: [:]) == nil)
    #expect(WatchLinkMessage(dictionary: ["kind": "hello"]) == nil)
    #expect(WatchLinkMessage(dictionary: ["kind": "signIn", "tokenHash": "hash-1"]) == nil)
    #expect(WatchLinkMessage(dictionary: ["kind": "signIn", "tokenHash": "", "userId": "user-1"]) == nil)
    #expect(WatchLinkMessage(dictionary: ["kind": "watchStatus", "userId": ""]) == .watchStatus(userId: nil))
  }

  @Test func phoneSendsATokenOnlyWhenTheWatchHasAnotherAccountOrNone() {
    #expect(WatchLinkDecision.decide(phoneUserId: "a", watchUserId: nil) == .sendSignIn)
    #expect(WatchLinkDecision.decide(phoneUserId: "a", watchUserId: "b") == .sendSignIn)
    #expect(WatchLinkDecision.decide(phoneUserId: "a", watchUserId: "a") == .nothing)
    #expect(WatchLinkDecision.decide(phoneUserId: nil, watchUserId: "a") == .sendSignOut)
    #expect(WatchLinkDecision.decide(phoneUserId: nil, watchUserId: nil) == .nothing)
  }
}

// MARK: - Voice Activity

struct VoiceActivityDetectorTests {

  /// Feeds `seconds` of audio at `decibels` in 50 ms steps and returns every decision that isn't `.keepListening`.
  private func feed(_ detector: inout VoiceActivityDetector, _ decibels: Float, for seconds: TimeInterval) -> [VoiceActivityDetector.Decision] {
    var decisions: [VoiceActivityDetector.Decision] = []
    for _ in 0..<Int(seconds / 0.05) {
      let decision = detector.process(decibels: decibels, duration: 0.05)
      if decision != .keepListening { decisions.append(decision) }
    }
    return decisions
  }

  @Test func aQuestionStartsAboveTheRoomAndEndsAfterAPause() {
    var detector = VoiceActivityDetector(timing: .question)
    #expect(feed(&detector, -62, for: 1).isEmpty)
    #expect(feed(&detector, -22, for: 1.5) == [.speechStarted])
    #expect(feed(&detector, -60, for: 1).isEmpty)
    #expect(feed(&detector, -60, for: 0.5).first == .finished)
  }

  @Test func shortPausesInsideTheQuestionDontEndIt() {
    var detector = VoiceActivityDetector(timing: .question)
    _ = feed(&detector, -60, for: 0.5)
    #expect(feed(&detector, -20, for: 1) == [.speechStarted])
    #expect(feed(&detector, -58, for: 0.6).isEmpty)
    #expect(feed(&detector, -20, for: 1).isEmpty)
    #expect(feed(&detector, -58, for: 1.3).first == .finished)
  }

  @Test func aTapOrClickIsNotSpeechAndSilenceRunsOut() {
    var detector = VoiceActivityDetector(timing: .followUp)
    _ = feed(&detector, -60, for: 1)
    #expect(feed(&detector, -15, for: 0.1).isEmpty, "too short to be speech")
    #expect(feed(&detector, -60, for: 4).first == .noSpeech)
    #expect(!detector.hasSpeech)
  }

  @Test func aNoisyRoomNeedsLouderSpeech() {
    var detector = VoiceActivityDetector(timing: .question)
    _ = feed(&detector, -35, for: 1)
    #expect(feed(&detector, -30, for: 1).isEmpty, "barely above the noise")
    #expect(feed(&detector, -15, for: 0.5) == [.speechStarted])
  }

  @Test func endsAtTheTimeLimitWhileStillTalking() {
    var detector = VoiceActivityDetector(timing: .init(noSpeech: 7, endOfSpeech: 1.2, minSpeech: 0.25, maxDuration: 3))
    _ = feed(&detector, -60, for: 0.5)
    #expect(Array(feed(&detector, -20, for: 3).prefix(2)) == [.speechStarted, .finished])
  }

  @Test func displayLevelMapsDecibelsToZeroThroughOne() {
    #expect(VoiceActivityDetector.displayLevel(decibels: -80) == 0)
    #expect(VoiceActivityDetector.displayLevel(decibels: -35) == 0.5)
    #expect(VoiceActivityDetector.displayLevel(decibels: 0) == 1)
  }
}

// MARK: - Recording

struct SpeechRecordingTests {

  @Test func wavHeaderDescribes16BitMonoPCM() {
    let samples = Data((0..<3200).map { UInt8($0 % 256) })
    let wav = WAVEncoder.wav(pcm16: samples, sampleRate: 16_000)
    #expect(wav.count == 44 + samples.count)
    #expect(String(decoding: wav[0..<4], as: UTF8.self) == "RIFF")
    #expect(String(decoding: wav[8..<12], as: UTF8.self) == "WAVE")
    #expect(String(decoding: wav[36..<40], as: UTF8.self) == "data")
    func uint32(_ offset: Int) -> UInt32 { wav[offset..<offset + 4].reversed().reduce(0) { $0 << 8 | UInt32($1) } }
    func uint16(_ offset: Int) -> UInt16 { UInt16(wav[offset]) | UInt16(wav[offset + 1]) << 8 }
    #expect(uint32(4) == UInt32(36 + samples.count))
    #expect(uint16(20) == 1, "PCM")
    #expect(uint16(22) == 1, "mono")
    #expect(uint32(24) == 16_000)
    #expect(uint32(28) == 32_000, "byte rate")
    #expect(uint16(34) == 16)
    #expect(uint32(40) == UInt32(samples.count))
    #expect(wav[44...] == samples)
  }

  @Test func decibelsOfSilenceAndAFullScaleTone() throws {
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1600))
    buffer.frameLength = 1600
    #expect(SpeechRecorder.decibels(of: buffer) == -160)
    let channel = try #require(buffer.floatChannelData?[0])
    for frame in 0..<1600 { channel[frame] = sin(Float(frame) * 2 * .pi * 440 / 16_000) }
    // A full-scale sine has an RMS of 1/√2: about -3 dBFS.
    #expect(abs(SpeechRecorder.decibels(of: buffer) + 3.01) < 0.1)
  }
}

// MARK: - Transcription

struct SpeechRecognitionServiceTests {

  private final class FakeRepository: SpeechRecognitionRepositoryProtocol, @unchecked Sendable {
    var answer = "When was Petra built?"
    var received: TranscriptionRequest?

    func transcribe(_ request: TranscriptionRequest) async throws -> String {
      received = request
      return answer
    }
  }

  private func audio(seconds: Double) -> Data {
    WAVEncoder.wav(pcm16: Data(count: Int(seconds * SpeechRecorder.sampleRate) * 2), sampleRate: Int(SpeechRecorder.sampleRate))
  }

  @Test func sendsTheRecordingAndReturnsTheWords() async throws {
    let repository = FakeRepository()
    let text = try await SpeechRecognitionService(repository: repository)
      .transcribe(TranscriptionRequest(audio: audio(seconds: 2), language: "ar"))
    #expect(text == "When was Petra built?")
    #expect(repository.received?.language == "ar")
  }

  @Test func refusesEmptyAndTooLongRecordingsBeforeTheServer() async {
    let repository = FakeRepository()
    let service = SpeechRecognitionService(repository: repository)
    await #expect(throws: DataError.self) { try await service.transcribe(TranscriptionRequest(audio: audio(seconds: 0.02))) }
    await #expect(throws: DataError.self) { try await service.transcribe(TranscriptionRequest(audio: audio(seconds: 31))) }
    #expect(repository.received == nil)
  }

  @Test func nothingUnderstoodIsAFriendlyError() async {
    let repository = FakeRepository()
    repository.answer = ""
    await #expect(throws: DataError.validation(reason: "I didn't catch that. Tap me and try again.")) {
      try await SpeechRecognitionService(repository: repository).transcribe(TranscriptionRequest(audio: audio(seconds: 1)))
    }
  }

  @Test func inMemoryRepositoryHearsTheSampleQuestionInTheAppLanguage() async throws {
    let repository = InMemoryTranscriptionRepository()
    #expect(try await repository.transcribe(TranscriptionRequest(audio: Data(), language: "en")) == "When was Petra built?")
    #expect(try await repository.transcribe(TranscriptionRequest(audio: Data(), language: "ar")) == "متى بُنيت البترا؟")
  }
}

struct SupabaseTranscriptionRepositoryTests {

  private func makeRepository(_ handler: @escaping StubURLProtocol.Handler) -> SupabaseTranscriptionRepository {
    let (session, baseURL) = StubURLProtocol.make(handler: handler)
    let client = SupabaseClientFactory.make(
      SupabaseConfig(url: baseURL, publishableKey: "publishable-key"),
      authStorage: InMemoryAuthStorage(), session: session, autoRefreshToken: false
    )
    return SupabaseTranscriptionRepository(client: client)
  }

  @Test func postsTheWAVWithTheLanguageAndReturnsTrimmedText() async throws {
    let wav = WAVEncoder.wav(pcm16: Data(count: 3200), sampleRate: 16_000)
    let repository = makeRepository { request in
      #expect(request.httpMethod == "POST")
      #expect(request.url?.path() == "/functions/v1/ai-transcribe")
      #expect(request.url?.query() == "language=ar")
      #expect(request.value(forHTTPHeaderField: "Content-Type") == "audio/wav")
      #expect(request.bodyData == wav)
      return .json(200, #"{"text":"  متى بنيت البترا؟ "}"#)
    }
    #expect(try await repository.transcribe(TranscriptionRequest(audio: wav, language: "ar")) == "متى بنيت البترا؟")
  }

  @Test func mapsTheDailyAllowanceToAValidationError() async {
    let repository = makeRepository { _ in
      .json(429, #"{"error":true,"code":"rate_limited","reason":"The guide has listened a lot today. Come back tomorrow!"}"#)
    }
    await #expect(throws: DataError.validation(reason: "The guide has listened a lot today. Come back tomorrow!")) {
      _ = try await repository.transcribe(TranscriptionRequest(audio: Data(count: 100)))
    }
  }
}
