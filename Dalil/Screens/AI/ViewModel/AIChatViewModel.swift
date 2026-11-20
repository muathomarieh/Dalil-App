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

/// Holds the conversation and drives the oryx mascot's mood.
/// There is no AI service yet, so replies are a fixed notice.
/// TODO: - Phase 3: inject an `AIChatServiceProtocol`, stream real replies and take the emotion from the reply.
@MainActor
@Observable
final class AIChatViewModel {

  // MARK: - Properties
  private(set) var messages: [ChatMessage] = []
  private(set) var mascotEmotion: MascotEmotion = .idle
  private(set) var isMascotTalking = false
  /// Bumped to make the mascot wave once.
  private(set) var mascotWaveCount = 0

  var draft = "" {
    didSet { updateListening() }
  }

  var canSend: Bool {
    !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  // MARK: - Private Properties
  private var replyTask: Task<Void, Never>?

  // MARK: - Actions
  func greet() {
    mascotWaveCount += 1
  }

  func send() {
    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    messages.append(ChatMessage(text: text, isFromCurrentUser: true))
    draft = ""
    reply(to: text)
  }

  func startNewChat() {
    replyTask?.cancel()
    replyTask = nil
    messages = []
    draft = ""
    isMascotTalking = false
    mascotEmotion = .idle
    greet()
  }

  // MARK: - Private Methods
  private func reply(to text: String) {
    replyTask?.cancel()
    mascotEmotion = .thinking
    isMascotTalking = false

    replyTask = Task { [weak self] in
      try? await Task.sleep(for: .seconds(1.4))
      guard let self, !Task.isCancelled else { return }

      let reply = "Dalil's travel assistant is coming soon. Meanwhile, explore places from the Home tab."
      messages.append(ChatMessage(text: reply, isFromCurrentUser: false))
      mascotEmotion = Self.demoEmotion(for: text)
      if Self.isGreeting(text) { greet() }
      isMascotTalking = true

      // Roughly the time it takes to read the reply aloud.
      let talkSeconds = min(max(Double(reply.count) * 0.05, 1.5), 5)
      try? await Task.sleep(for: .seconds(talkSeconds))
      guard !Task.isCancelled else { return }
      isMascotTalking = false

      try? await Task.sleep(for: .seconds(1.5))
      guard !Task.isCancelled else { return }
      mascotEmotion = .idle
      replyTask = nil
    }
  }

  /// Listens while the user types, unless a reply is in progress.
  private func updateListening() {
    guard replyTask == nil else { return }
    let isTyping = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    mascotEmotion = isTyping ? .listening : .idle
  }

  /// Until the AI service picks the mood, keywords let you try each state.
  private static func demoEmotion(for text: String) -> MascotEmotion {
    let lowered = text.lowercased()
    if ["sad", "bad", "tired", "lost", "حزين"].contains(where: { lowered.contains($0) }) { return .sad }
    if ["think", "why", "how", "history"].contains(where: { lowered.contains($0) }) { return .thinking }
    return .happy
  }

  private static func isGreeting(_ text: String) -> Bool {
    let words = Set(text.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
    return !words.isDisjoint(with: ["hi", "hello", "hey", "wave", "مرحبا", "اهلا"])
  }
}
