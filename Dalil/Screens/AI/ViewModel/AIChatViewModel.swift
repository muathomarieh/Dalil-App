//
//  AIChatViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// One line in the AI chat.
nonisolated struct ChatMessage: Identifiable, Hashable, Sendable {
  let id: UUID
  let text: String
  let isFromCurrentUser: Bool

  init(id: UUID = UUID(), text: String, isFromCurrentUser: Bool) {
    self.id = id
    self.text = text
    self.isFromCurrentUser = isFromCurrentUser
  }
}

/// Holds the conversation. There is no AI service yet, so replies are a fixed notice.
/// TODO: - Phase 3: inject an `AIChatServiceProtocol` and stream real replies.
@MainActor
@Observable
final class AIChatViewModel {

  // MARK: - Properties
  private(set) var messages: [ChatMessage] = []
  var draft = ""

  var canSend: Bool {
    !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  // MARK: - Actions
  func send() {
    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    messages.append(ChatMessage(text: text, isFromCurrentUser: true))
    draft = ""
    messages.append(ChatMessage(
      text: "Dalil's travel assistant is coming soon. Meanwhile, explore places from the Home tab.",
      isFromCurrentUser: false
    ))
  }

  func startNewChat() {
    messages = []
    draft = ""
  }
}
