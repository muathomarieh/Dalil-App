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
  let actions: Bool
  /// Which actions this version knows; the guide isn't offered newer ones.
  let actionsVersion: Int
  let voice: Bool

  init(_ request: AIChatRequest) {
    message = request.message
    conversationId = request.conversationId
    placeId = request.placeId
    language = request.language
    actions = request.supportsActions
    actionsVersion = AgentAction.supportedVersion
    voice = request.isSpoken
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

/// `event: action` — which fields are set depends on `type`.
nonisolated struct AIChatActionDTO: Decodable, Sendable {
  let type: String
  let placeId: String?
  let screen: String?
  let title: String?
  let text: String?
  let category: String?
  let rating: Int?
}

/// `event: done` — the reply is complete.
nonisolated struct AIChatDoneDTO: Decodable, Sendable {
  let conversationId: String?
  let emotion: String?
}
