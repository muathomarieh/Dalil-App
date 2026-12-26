//
//  SharedMicrophoneTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 25/12/2026.
//

import AVFoundation
import Testing
@testable import Dalil

/// The oryx's microphone and a place's narration use the same audio session. These run the real audio
/// hardware, so they need a microphone (`simctl privacy <id> grant microphone com.eightbitbiss.Dalil`).
@MainActor
@Suite("Shared microphone", .serialized, .enabled(if: AVAudioApplication.shared.recordPermission == .granted))
struct SharedMicrophoneTests {

  @Test("The microphone doesn't hear a narration, and is back after a pause and after leaving the place")
  func narrationStops() async throws {
    let engine = VoiceAudioEngine()
    let user = UUID()
    let ears = Ears(try await engine.start(user))
    defer { engine.stop(user) }
    #expect(await ears.hearSomething())

    let narration = AVNarrationPlayer()
    narration.play(url: try Self.silentWAV())
    #expect(await ears.hearNothing())
    narration.pause()
    #expect(await ears.hearSomething())
    narration.play(url: try Self.silentWAV())
    #expect(await ears.hearNothing())
    narration.stop()
    #expect(await ears.hearSomething())
  }

  @Test("The microphone is back once a narration is over")
  func narrationEnds() async throws {
    let engine = VoiceAudioEngine()
    let user = UUID()
    let ears = Ears(try await engine.start(user))
    defer { engine.stop(user) }
    #expect(await ears.hearSomething())

    let narration = AVNarrationPlayer()
    narration.play(url: try Self.silentWAV(seconds: 3))
    #expect(await ears.hearNothing())
    for await update in narration.updates where update == .finished { break }
    #expect(await ears.hearSomething())
  }

  @Test("Closing the microphone doesn't stop the narration")
  func microphoneCloses() async throws {
    let engine = VoiceAudioEngine()
    let user = UUID()
    let ears = Ears(try await engine.start(user))
    #expect(await ears.hearSomething())

    let narration = AVNarrationPlayer()
    var updates = narration.updates.makeAsyncIterator()
    narration.play(url: try Self.silentWAV())
    engine.stop(user)
    try await Task.sleep(for: .seconds(1))
    var progress: [TimeInterval] = []
    while progress.count < 12, let update = await updates.next() {
      if case .progress(let elapsed, _) = update { progress.append(elapsed) }
    }
    #expect((progress.last ?? 0) > 2)
    narration.stop()
  }

  @Test("The microphone comes back when the session is switched off behind its back")
  func sessionSwitchedOff() async throws {
    let engine = VoiceAudioEngine()
    let user = UUID()
    let ears = Ears(try await engine.start(user))
    defer { engine.stop(user) }
    #expect(await ears.hearSomething())

    try? AVAudioSession.sharedInstance().setActive(false)
    #expect(await ears.hearSomething())
  }

  @Test("An old narration player can't stop a newer one")
  func narrationsOverlap() async throws {
    var old: AVNarrationPlayer? = AVNarrationPlayer()
    old?.play(url: try Self.silentWAV())
    let narration = AVNarrationPlayer()
    var updates = narration.updates.makeAsyncIterator()
    narration.play(url: try Self.silentWAV())
    old?.stop()
    old = nil
    var elapsed: TimeInterval = 0
    while elapsed < 2, let update = await updates.next() {
      if case .progress(let time, _) = update { elapsed = time }
    }
    #expect(elapsed >= 2)
    narration.stop()
  }

  // MARK: - Helpers
  /// Counts the microphone's buffers.
  private final class Ears {
    private var count = 0
    private var task: Task<Void, Never>?

    init(_ microphone: VoiceAudioEngine.Microphone) {
      task = Task { [weak self] in
        for await _ in microphone.buffers { self?.count += 1 }
      }
    }

    /// Whether the microphone is ignored, once what was on its way has arrived.
    func hearNothing() async -> Bool {
      try? await Task.sleep(for: .milliseconds(300))
      let start = count
      try? await Task.sleep(for: .seconds(1.5))
      return count == start
    }

    /// Whether new audio keeps arriving, given a few seconds to come back.
    func hearSomething() async -> Bool {
      try? await Task.sleep(for: .seconds(1))
      let start = count
      for _ in 0..<60 where count < start + 5 { try? await Task.sleep(for: .milliseconds(100)) }
      return count >= start + 5
    }
  }

  private static func silentWAV(seconds: Int = 20) throws -> URL {
    let url = URL.temporaryDirectory.appending(path: "silence-\(seconds).wav")
    try WAVEncoder.wav(pcm16: Data(count: 16_000 * 2 * seconds), sampleRate: 16_000).write(to: url)
    return url
  }
}
