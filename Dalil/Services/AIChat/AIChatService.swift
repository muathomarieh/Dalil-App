//
//  AIChatService.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation

/// The AI guide: validates the question, then streams the reply from the repository.
final class AIChatService: AIChatServiceProtocol {

  // MARK: - Dependencies
  private let repository: AIChatRepositoryProtocol

  // MARK: - Init
  init(repository: AIChatRepositoryProtocol) {
    self.repository = repository
  }

  // MARK: - AIChatServiceProtocol
  func send(_ request: AIChatRequest) -> AsyncThrowingStream<AIChatEvent, Error> {
    var request = request
    request.message = request.message.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !request.message.isEmpty else {
      return AsyncThrowingStream { $0.finish(throwing: DataError.validation(reason: String(localized: "Write a question first."))) }
    }
    guard request.message.count <= AIChatRequest.maxMessageLength else {
      return AsyncThrowingStream {
        $0.finish(throwing: DataError.validation(reason: String(localized: "Keep your question under \(AIChatRequest.maxMessageLength) characters.")))
      }
    }
    return repository.streamReply(to: request)
  }
}
