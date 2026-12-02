//
//  AIChatDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation

/// Body of `POST /functions/v1/ai-chat` (camelCase, like the other functions).
nonisolated struct AIChatRequestDTO: Encodable, Sendable, Equatable {
  let message: String
  let conversationId: String?
  let placeId: String?
  let language: String?

  init(_ request: AIChatRequest) {
    message = request.message
    conversationId = request.conversationId
    placeId = request.placeId
    language = request.language
  }
}

/// `event: meta` — sent first.
nonisolated struct AIChatMetaDTO: Decodable, Sendable {
  let conversationId: String
}

/// `event: delta` — the next piece of the reply.
nonisolated struct AIChatDeltaDTO: Decodable, Sendable {
  let text: String
}

/// `event: done` — the reply is complete.
nonisolated struct AIChatDoneDTO: Decodable, Sendable {
  let conversationId: String?
  let emotion: String?
}
