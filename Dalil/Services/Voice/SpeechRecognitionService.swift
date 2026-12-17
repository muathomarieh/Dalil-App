//
//  SpeechRecognitionService.swift
//  Dalil
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation

/// Server speech-to-text for the Apple Watch: checks the recording, then asks `ai-transcribe`.
final class SpeechRecognitionService: SpeechRecognitionServiceProtocol {

  // MARK: - Dependencies
  private let repository: SpeechRecognitionRepositoryProtocol

  // MARK: - Init
  init(repository: SpeechRecognitionRepositoryProtocol) {
    self.repository = repository
  }

  // MARK: - SpeechRecognitionServiceProtocol
  func transcribe(_ request: TranscriptionRequest) async throws -> String {
    // A WAV header is 44 bytes; anything shorter than a tenth of a second holds no words.
    let minimumBytes = 44 + Int(SpeechRecorder.sampleRate / 10) * 2
    let maximumBytes = 44 + Int(SpeechRecorder.sampleRate * TranscriptionRequest.maxDuration) * 2
    guard request.audio.count >= minimumBytes else { throw Self.notHeard }
    guard request.audio.count <= maximumBytes else {
      throw DataError.validation(reason: String(localized: "That was a long one! Ask in under 30 seconds."))
    }
    let text = try await repository.transcribe(request)
    guard !text.isEmpty else { throw Self.notHeard }
    return text
  }

  private static var notHeard: DataError {
    .validation(reason: String(localized: "I didn't catch that. Tap me and try again."))
  }
}
