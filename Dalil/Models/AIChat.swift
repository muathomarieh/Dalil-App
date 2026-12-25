//
//  AIChat.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation

/// One question for the AI guide (`ai-chat` Edge Function).
nonisolated struct AIChatRequest: Hashable, Sendable {
  /// The user's question, at most `AIChatRequest.maxMessageLength` characters.
  var message: String
  /// Continues an earlier thread; `nil` starts a new one.
  var conversationId: String?
  /// The place the chat was opened from (id or slug), so answers focus on it.
  var placeId: String?
  /// The app's language ("en" / "ar"). The guide answers in the question's language; this only breaks ties.
  var language: String?
  /// This screen can perform `AIChatEvent.action` (the watch can't, so the guide isn't offered them there).
  var supportsActions = false
  /// The question was spoken: it may contain misheard words, and the answer will be read aloud.
  var isSpoken = false

  static let maxMessageLength = 1000
}

/// What the guide's reply stream emits, in order: `started`, any number of `text`
/// (and at most one `action`), then `finished`.
nonisolated enum AIChatEvent: Hashable, Sendable {
  /// The thread the reply belongs to (send it back as `conversationId` for follow-ups).
  case started(conversationId: String)
  /// The next piece of the reply.
  case text(String)
  /// The user asked the guide to do something. Perform it once the reply is complete.
  case action(AgentAction)
  /// The reply is complete; the oryx shows this mood.
  case finished(emotion: MascotEmotion)
}
