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
    case "action":
      return action(from: try decoder.decode(AIChatActionDTO.self, from: data)).map(AIChatEvent.action)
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

  /// `nil` for an action this version of the app doesn't know: the reply still shows.
  static func action(from dto: AIChatActionDTO) -> AgentAction? {
    switch dto.type {
    case "open_place":
      return dto.placeId.map { .openPlace(id: $0.lowercased()) }
    case "open_ar":
      return dto.placeId.map { .openAR(placeId: $0.lowercased()) }
    case "open_screen":
      return dto.screen.flatMap(AgentScreen.init(rawValue:)).map(AgentAction.openScreen)
    case "draft_post":
      guard let text = dto.text, !text.isEmpty else { return nil }
      return .draftPost(AgentPostDraft(
        title: dto.title,
        text: text,
        category: dto.category.flatMap(PostCategory.init(rawValue:)) ?? .personal,
        placeId: dto.placeId?.lowercased()
      ))
    case "draft_review":
      guard let placeId = dto.placeId else { return nil }
      let rating = dto.rating.flatMap { ReviewDraft.ratingRange.contains($0) ? $0 : nil }
      let text = dto.text ?? ""
      guard rating != nil || !text.isEmpty else { return nil }
      return .draftReview(AgentReviewDraft(placeId: placeId.lowercased(), rating: rating, text: text))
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
