//
//  SpeechDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import Foundation

/// Body of `POST /functions/v1/ai-voice`. The answer is raw PCM, not JSON.
nonisolated struct SpeechRequestDTO: Encodable, Sendable, Equatable {
  let text: String
  let language: String?

  init(_ request: SpeechRequest) {
    text = request.text
    language = request.language
  }
}

/// Answer of `POST /functions/v1/ai-transcribe` (the body is the WAV itself).
nonisolated struct TranscriptionResponseDTO: Decodable, Sendable, Equatable {
  let text: String
}

/// Answer of `POST /functions/v1/watch-session`.
nonisolated struct WatchSessionResponseDTO: Decodable, Sendable, Equatable {
  let tokenHash: String
  let userId: String
}
