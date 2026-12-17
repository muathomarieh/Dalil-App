//
//  SupabaseTranscriptionRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation
import Supabase

/// `POST /functions/v1/ai-transcribe?language=` with the WAV as the body (supabase/functions/ai-transcribe).
/// The function checks the user's JWT and the daily listening allowance before OpenAI hears anything.
final class SupabaseTranscriptionRepository: SpeechRecognitionRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient

  // MARK: - Init
  init(client: SupabaseClient) {
    self.client = client
  }

  // MARK: - SpeechRecognitionRepositoryProtocol
  func transcribe(_ request: TranscriptionRequest) async throws -> String {
    try await withDataErrors {
      let response: TranscriptionResponseDTO = try await client.functions.invoke(
        "ai-transcribe",
        options: FunctionInvokeOptions(
          query: request.language.map { [URLQueryItem(name: "language", value: $0)] } ?? [],
          headers: ["Content-Type": "audio/wav"],
          body: request.audio,
          timeoutInterval: 30
        )
      )
      return response.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
  }
}
