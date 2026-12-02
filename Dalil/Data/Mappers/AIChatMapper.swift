//
//  AIChatMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation

/// Turns the `ai-chat` Server-Sent Events into `AIChatEvent`s.
nonisolated enum AIChatMapper {

  /// `nil` for events the app doesn't use. `event: error` throws the `DataError` it carries.
  static func event(from sse: ServerSentEvent) throws -> AIChatEvent? {
    let data = Data(sse.data.utf8)
    let decoder = JSONDecoder()
    switch sse.event {
    case "meta":
      return .started(conversationId: try decoder.decode(AIChatMetaDTO.self, from: data).conversationId.lowercased())
    case "delta":
      return .text(try decoder.decode(AIChatDeltaDTO.self, from: data).text)
    case "done":
      let done = try decoder.decode(AIChatDoneDTO.self, from: data)
      return .finished(emotion: emotion(from: done.emotion))
    case "error":
      let body = try? decoder.decode(APIErrorBody.self, from: data)
      throw APIError.map(code: body?.code, status: 500, reason: body?.reason)
    default:
      return nil
    }
  }

  /// The guide's mood; anything unknown shows as happy.
  static func emotion(from value: String?) -> MascotEmotion {
    switch value {
    case "sad": .sad
    case "thinking": .thinking
    case "idle": .idle
    default: .happy
    }
  }
}
