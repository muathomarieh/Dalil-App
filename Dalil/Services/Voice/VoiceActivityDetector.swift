//
//  VoiceActivityDetector.swift
//  Dalil
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation

/// Decides from the microphone's loudness when a spoken question starts and ends, so the recorder
/// can stop on its own after a pause. The noise floor adapts to the room: speech is anything clearly
/// louder than what came before it.
nonisolated struct VoiceActivityDetector: Sendable {

  /// How long to wait for each part of a question.
  struct Timing: Equatable, Sendable {
    /// Give up when nothing is said for this long.
    var noSpeech: TimeInterval
    /// A pause this long after speech ends the question.
    var endOfSpeech: TimeInterval
    /// Loud audio must last this long to count as speech (a cough or a tap doesn't).
    var minSpeech: TimeInterval
    /// The question ends here even if the user keeps talking.
    var maxDuration: TimeInterval

    /// A new question: the user just tapped and may need a moment to start.
    static let question = Timing(noSpeech: 7, endOfSpeech: 1.2, minSpeech: 0.25, maxDuration: TranscriptionRequest.maxDuration - 1)
    /// After an answer: a short window for a follow-up, then the guide rests.
    static let followUp = Timing(noSpeech: 5, endOfSpeech: 1.2, minSpeech: 0.3, maxDuration: TranscriptionRequest.maxDuration - 1)
  }

  enum Decision: Equatable, Sendable {
    case keepListening
    case speechStarted
    /// A pause after speech, or the time limit with speech in it.
    case finished
    /// The time ran out without speech.
    case noSpeech
  }

  // MARK: - Properties
  let timing: Timing
  private(set) var hasSpeech = false
  private(set) var elapsed: TimeInterval = 0

  // MARK: - Private Properties
  private var noiseFloor: Float?
  private var loudRun: TimeInterval = 0
  private var quietRun: TimeInterval = 0

  /// Speech is this many dB above the noise floor; it ends below `floor + releaseMargin`.
  private static let attackMargin: Float = 12
  private static let releaseMargin: Float = 7
  /// Quieter than this is silence, however quiet the room is.
  private static let minimumSpeechLevel: Float = -48

  // MARK: - Init
  init(timing: Timing) {
    self.timing = timing
  }

  // MARK: - Methods
  /// Feeds the loudness of the next `duration` seconds of audio (`decibels`: dBFS, 0 = full scale).
  mutating func process(decibels: Float, duration: TimeInterval) -> Decision {
    elapsed += duration
    let floor = noiseFloor ?? decibels
    let isLoud = decibels > max(floor + Self.attackMargin, Self.minimumSpeechLevel)
    let isQuiet = decibels < max(floor + Self.releaseMargin, Self.minimumSpeechLevel)

    // The floor follows quiet audio quickly and loud audio only very slowly.
    let rate: Float = decibels < floor ? 0.3 : (isLoud ? 0.002 : 0.05)
    noiseFloor = floor + (decibels - floor) * rate

    if !hasSpeech {
      loudRun = isLoud ? loudRun + duration : 0
      if loudRun >= timing.minSpeech {
        hasSpeech = true
        quietRun = 0
        return .speechStarted
      }
      return elapsed >= timing.noSpeech ? .noSpeech : .keepListening
    }

    quietRun = isQuiet ? quietRun + duration : 0
    if quietRun >= timing.endOfSpeech || elapsed >= timing.maxDuration { return .finished }
    return .keepListening
  }

  /// dBFS → 0…1 for the listening animation (-60 dB and below is 0, -10 dB and above is 1).
  static func displayLevel(decibels: Float) -> Float {
    min(max((decibels + 60) / 50, 0), 1)
  }
}
