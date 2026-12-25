//
//  QuestionRecorder.swift
//  Dalil
//
//  Created by Muath Omarieh on 23/12/2026.
//

import AVFoundation

/// Keeps the current question's audio while the listener's microphone is open, for `ai-transcribe`, and
/// tells from the loudness when the user talks. Between questions it holds only the last moments, so a
/// question that follows the wake word isn't missing its start.
///
/// Fed from the listener's task, started and finished from the main actor.
nonisolated final class QuestionRecorder: @unchecked Sendable {

  /// Resamples one microphone stream to what the server gets: 16 kHz, 16-bit, mono.
  struct Converter {
    private let converter: AVAudioConverter

    init?(from format: AVAudioFormat) {
      guard let output = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: SpeechRecorder.sampleRate,
                                       channels: 1, interleaved: true),
            let converter = AVAudioConverter(from: format, to: output) else { return nil }
      self.converter = converter
    }

    func samples(of buffer: AVAudioPCMBuffer) -> Data? {
      VoiceAudioEngine.convert(buffer, with: converter).flatMap(VoiceAudioEngine.pcm16)
    }
  }

  // MARK: - Private Properties
  private let lock = NSLock()
  private var samples = Data()
  private var detector = VoiceActivityDetector(timing: .question)
  private var isRecording = false
  private var followsWakeWord = false
  private var hasEnded = false

  /// Kept between questions: the wake word and what came right after it, which is recognized a moment late.
  private static let wakeWordTail: TimeInterval = 3
  /// Kept from before a tap, and from before the voice was noticed (it may have started very quietly).
  private static let tapPreRoll: TimeInterval = 0.5
  private static let speechPreRoll: TimeInterval = 1.5
  private static let longest = TranscriptionRequest.maxDuration - 0.5

  // MARK: - Methods
  /// The microphone opened: forget everything, including how loud the room was.
  func reset() {
    lock.withLock {
      samples = Data()
      detector = VoiceActivityDetector(timing: .question)
      isRecording = false
    }
  }

  func start(afterWakeWord: Bool) {
    lock.withLock {
      if !afterWakeWord { keepLast(Self.tapPreRoll) }
      detector.restart(timing: .question)
      isRecording = true
      followsWakeWord = afterWakeWord
      hasEnded = false
    }
  }

  /// - Returns: the question as a WAV at a normal loudness, or `nil` when no question was being recorded.
  func finish() -> Data? {
    let recorded: Data? = lock.withLock {
      guard isRecording else { return nil }
      isRecording = false
      defer { samples = Data() }
      return samples
    }
    guard let recorded, !recorded.isEmpty else { return nil }
    return WAVEncoder.wav(pcm16: SpeechGain.lifted(recorded), sampleRate: Int(SpeechRecorder.sampleRate))
  }

  /// The next microphone buffer.
  /// - Returns: what the guide should know about it; nothing between questions.
  func add(_ buffer: AVAudioPCMBuffer, with converter: Converter) -> [SpeechListenerEvent] {
    let decibels = SpeechRecorder.decibels(of: buffer)
    let duration = Double(buffer.frameLength) / buffer.format.sampleRate
    let converted = converter.samples(of: buffer)
    return lock.withLock {
      let decision = detector.process(decibels: decibels, duration: duration)
      if let converted { samples.append(converted) }
      guard isRecording else {
        keepLast(Self.wakeWordTail)
        return []
      }
      if samples.count > Self.bytes(Self.longest) { samples = Data(samples.prefix(Self.bytes(Self.longest))) }

      var events: [SpeechListenerEvent] = [.level(VoiceActivityDetector.displayLevel(decibels: decibels))]
      switch decision {
      case .speechStarted:
        if !followsWakeWord { keepLast(Self.speechPreRoll) }
        events.append(.speechStarted)
      case .finished where !hasEnded:
        hasEnded = true
        events.append(.speechEnded)
      default:
        break
      }
      return events
    }
  }

  // MARK: - Private Methods
  private static func bytes(_ duration: TimeInterval) -> Int {
    Int(duration * SpeechRecorder.sampleRate) * 2
  }

  /// Call with `lock` held.
  private func keepLast(_ duration: TimeInterval) {
    samples = Data(samples.suffix(Self.bytes(duration)))
  }
}
