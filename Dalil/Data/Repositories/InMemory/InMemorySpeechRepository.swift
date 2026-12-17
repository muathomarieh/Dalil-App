//
//  InMemorySpeechRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import Foundation

/// Offline stand-in for the `ai-voice` function. It has no voice of its own: every request fails
/// with `DataError.network`, so `VoiceSpeaker` speaks with the on-device voice, which is exactly
/// what happens in the real app without a connection.
final class InMemorySpeechRepository: SpeechSynthesisRepositoryProtocol {

  // MARK: - SpeechSynthesisRepositoryProtocol
  func streamSpeech(_ request: SpeechRequest) -> AsyncThrowingStream<Data, Error> {
    AsyncThrowingStream { $0.finish(throwing: DataError.network) }
  }
}
