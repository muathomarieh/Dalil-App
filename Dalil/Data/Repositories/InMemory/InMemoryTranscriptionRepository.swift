//
//  InMemoryTranscriptionRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation

/// Offline stand-in for `ai-transcribe`: whatever was recorded, it "hears" a sample question about
/// Petra in the app's language, so the watch's voice guide can be tried without a backend.
final class InMemoryTranscriptionRepository: SpeechRecognitionRepositoryProtocol {

  // MARK: - Private Properties
  private let answer: String?

  // MARK: - Init
  /// - Parameter answer: what every recording "says"; `nil` = the sample question.
  init(answer: String? = nil) {
    self.answer = answer
  }

  // MARK: - SpeechRecognitionRepositoryProtocol
  func transcribe(_ request: TranscriptionRequest) async throws -> String {
    try await Task.sleep(for: .milliseconds(400))
    if let answer { return answer }
    return ContentLanguage(identifier: request.language) == .arabic ? "متى بُنيت البترا؟" : "When was Petra built?"
  }
}
