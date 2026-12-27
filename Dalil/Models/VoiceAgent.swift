//
//  VoiceAgent.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import Foundation

/// One piece of the guide's reply to speak aloud (`ai-voice` Edge Function).
nonisolated struct SpeechRequest: Hashable, Sendable {
  var text: String
  /// The app's language ("en" / "ar"); the text's own script decides first.
  var language: String?

  static let maxTextLength = 1000
}

/// A recorded voice question to turn into text (`ai-transcribe` Edge Function).
nonisolated struct TranscriptionRequest: Hashable, Sendable {
  /// WAV: signed 16-bit little-endian PCM, mono, `SpeechRecorder.sampleRate`.
  var audio: Data
  /// The app's language ("en" / "ar"), a hint only: Arabic and English are both expected.
  var language: String?

  /// Longest question the server accepts, in seconds.
  static let maxDuration: TimeInterval = 30
}

/// What the recorder reports while it records one question.
nonisolated enum SpeechRecorderEvent: Equatable, Sendable {
  /// The microphone is open.
  case ready
  /// Loudness of the last moment, 0…1, for the listening animation.
  case level(Float)
  /// The user started talking.
  case speechStarted
  /// The question is complete (a pause after speech, the time limit, or `finishNow()`): WAV data.
  case finished(Data)
  /// Nothing was said before the time ran out.
  case noSpeech
}

/// What the listener reports while the microphone is open.
nonisolated enum SpeechListenerEvent: Equatable, Sendable {
  /// The microphone is open: a question can be recorded.
  case microphoneOpen
  /// The speech model is downloading (first use of a language).
  case preparing
  /// The on-device recognizer works too: words will follow.
  case ready
  /// The words recognized on the device since the last `startQuestion` or `forgetWords`: finished
  /// phrases plus the phrase still being spoken.
  case transcript(String)
  /// The same, as understood by the recognizer that listens for the wake word only.
  case secondTranscript(String)
  /// Loudness of the last moment, 0…1, for the listening animation.
  case level(Float)
  /// The user started talking / has been quiet for a while, judged by loudness alone.
  case speechStarted
  case speechEnded
}

/// What the voice reports while it speaks a reply.
nonisolated enum VoiceSpeakerUpdate: Equatable, Sendable {
  /// Sound is coming out (`true`) or there is a pause between pieces (`false`).
  case talking(Bool)
  /// Every piece of the reply has been spoken.
  case finished
}

nonisolated enum MicrophonePermission: Equatable, Sendable {
  case undetermined
  case granted
  case denied
}

/// Why the voice guide can't listen.
nonisolated enum VoiceAgentError: Error, Equatable, Sendable {
  case microphoneDenied
  /// Speech Recognition permission, needed only by the older recognizer some devices fall back to.
  case speechRecognitionDenied
  /// On-device speech recognition doesn't support the app's language on this device.
  case languageUnavailable
  /// The audio hardware couldn't start (another app holds it, a call is active…).
  case audioUnavailable
}

/// The place screen the user is on, so voice questions focus on it.
nonisolated struct VoicePlaceContext: Hashable, Sendable {
  let id: String
  let name: String
}
