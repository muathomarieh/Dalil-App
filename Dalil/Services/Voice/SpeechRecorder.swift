//
//  SpeechRecorder.swift
//  Dalil
//
//  Created by Muath Omarieh on 15/12/2026.
//

import AVFoundation
import Synchronization

/// `SpeechRecorderProtocol` for devices without on-device speech recognition (Apple Watch): records
/// one question from the shared `VoiceAudioEngine`, stops by itself after a pause
/// (`VoiceActivityDetector`) and hands back 16 kHz mono WAV for `ai-transcribe`.
final class SpeechRecorder: SpeechRecorderProtocol {

  // MARK: - Properties
  /// What the recording is resampled to: plenty for speech, a third of the microphone's data.
  nonisolated static let sampleRate: Double = 16_000

  // MARK: - Dependencies
  private let engine: VoiceAudioEngine

  // MARK: - Private Properties
  /// Set by `finishNow()`, read by the recording loop.
  private let finishRequested = FinishRequest()

  // MARK: - Init
  init(engine: VoiceAudioEngine) {
    self.engine = engine
  }

  // MARK: - SpeechRecorderProtocol
  func record(timing: VoiceActivityDetector.Timing) -> AsyncThrowingStream<SpeechRecorderEvent, Error> {
    let engine = engine
    let finishRequested = finishRequested
    finishRequested.set(false)
    return AsyncThrowingStream { continuation in
      let task = Task.detached {
        do {
          try await Self.run(timing: timing, engine: engine, finishRequested: finishRequested) { continuation.yield($0) }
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

  func finishNow() {
    finishRequested.set(true)
  }

  // MARK: - Private Methods
  /// Audio kept from before the speech started, so the first syllable isn't cut off.
  private nonisolated static let preRoll: TimeInterval = 0.4

  private nonisolated static func run(
    timing: VoiceActivityDetector.Timing,
    engine: VoiceAudioEngine,
    finishRequested: FinishRequest,
    yield: @escaping @Sendable (SpeechRecorderEvent) -> Void
  ) async throws {
    let microphone = try engine.start()
    guard let outputFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: sampleRate, channels: 1, interleaved: true),
          let converter = AVAudioConverter(from: microphone.format, to: outputFormat) else {
      throw VoiceAgentError.audioUnavailable
    }
    yield(.ready)

    var detector = VoiceActivityDetector(timing: timing)
    var samples = Data()
    let preRollBytes = Int(preRoll * sampleRate) * 2

    let outcome: SpeechRecorderEvent? = await withTaskCancellationHandler {
      for await buffer in microphone.buffers {
        let duration = Double(buffer.frameLength) / buffer.format.sampleRate
        let decibels = Self.decibels(of: buffer)
        yield(.level(VoiceActivityDetector.displayLevel(decibels: decibels)))
        if let converted = convert(buffer, with: converter, to: outputFormat) { samples.append(converted) }

        let decision = detector.process(decibels: decibels, duration: duration)
        if !detector.hasSpeech, samples.count > preRollBytes {
          samples.removeFirst(samples.count - preRollBytes)
        }
        if finishRequested.isSet {
          // A tap before any speech was detected still sends what was said quietly.
          return detector.hasSpeech || detector.elapsed > 1 ? .finished(WAVEncoder.wav(pcm16: samples, sampleRate: Int(sampleRate))) : .noSpeech
        }
        switch decision {
        case .keepListening: continue
        case .speechStarted: yield(.speechStarted)
        case .finished: return .finished(WAVEncoder.wav(pcm16: samples, sampleRate: Int(sampleRate)))
        case .noSpeech: return .noSpeech
        }
      }
      return nil
    } onCancel: {
      engine.stop()
    }
    engine.stop()
    try Task.checkCancellation()
    // The microphone closed early (a call, another app): nothing to send.
    yield(outcome ?? .noSpeech)
  }

  /// Loudness of a buffer in dBFS (-160 for silence).
  nonisolated static func decibels(of buffer: AVAudioPCMBuffer) -> Float {
    let frames = Int(buffer.frameLength)
    guard frames > 0, let channel = buffer.floatChannelData?[0] else { return -160 }
    var sum: Float = 0
    for frame in 0..<frames { sum += channel[frame] * channel[frame] }
    let rms = (sum / Float(frames)).squareRoot()
    return rms > 0 ? 20 * log10(rms) : -160
  }

  /// One microphone buffer as 16 kHz signed 16-bit little-endian bytes.
  private nonisolated static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter,
                                          to format: AVAudioFormat) -> Data? {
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
    guard error == nil, output.frameLength > 0, let channel = output.int16ChannelData?[0] else { return nil }
    return Data(bytes: channel, count: Int(output.frameLength) * 2)
  }
}

/// The "send it now" tap, shared between the main actor and the recording loop.
private nonisolated final class FinishRequest: Sendable {
  private let flag = Mutex(false)

  var isSet: Bool { flag.withLock { $0 } }

  func set(_ value: Bool) {
    flag.withLock { $0 = value }
  }
}

/// Minimal RIFF/WAVE writer for 16-bit mono PCM.
nonisolated enum WAVEncoder {

  /// `pcm16`: signed 16-bit little-endian samples, one channel.
  static func wav(pcm16: Data, sampleRate: Int) -> Data {
    var data = Data()
    func append(_ text: String) { data.append(contentsOf: Array(text.utf8)) }
    func append(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
    func append(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }

    append("RIFF")
    append(UInt32(36 + pcm16.count))
    append("WAVE")
    append("fmt ")
    append(UInt32(16))                 // fmt chunk size
    append(UInt16(1))                  // PCM
    append(UInt16(1))                  // mono
    append(UInt32(sampleRate))
    append(UInt32(sampleRate * 2))     // byte rate
    append(UInt16(2))                  // block align
    append(UInt16(16))                 // bits per sample
    append("data")
    append(UInt32(pcm16.count))
    data.append(pcm16)
    return data
  }
}
