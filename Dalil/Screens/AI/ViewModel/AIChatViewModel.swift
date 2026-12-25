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
  var text: String
  let isFromCurrentUser: Bool
  /// The guide is still writing this reply (shows a typing indicator while empty).
  var isStreaming: Bool
  /// A friendly error shown in place of a reply.
  var isError: Bool

  init(id: UUID = UUID(), text: String, isFromCurrentUser: Bool, isStreaming: Bool = false, isError: Bool = false) {
    self.id = id
    self.text = text
    self.isFromCurrentUser = isFromCurrentUser
    self.isStreaming = isStreaming
    self.isError = isError
  }
}

/// Holds the conversation, streams the guide's replies into it and drives the oryx:
/// listening while the user types, thinking while waiting, talking while text arrives, then the
/// mood the guide picked (`AIChatEvent.finished`), and sad on errors.
@MainActor
@Observable
final class AIChatViewModel {

  // MARK: - Properties
  private(set) var messages: [ChatMessage] = []
  private(set) var mascotEmotion: MascotEmotion = .idle
  private(set) var isMascotTalking = false
  /// Bumped to make the mascot wave once.
  private(set) var mascotWaveCount = 0
  /// A reply is being streamed.
  private(set) var isReplying = false
  /// What the user asked the guide to do, once its reply is complete. The screen performs it (`takeAction()`).
  private(set) var requestedAction: AgentAction?
  /// The place the chat was opened from, shown in the header.
  let placeName: String?
  let placeId: String?

  var draft = "" {
    didSet { updateListening() }
  }

  var canSend: Bool {
    !isReplying && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  // MARK: - Dependencies
  private let chatService: AIChatServiceProtocol
  private let language: String?

  // MARK: - Private Properties
  private var conversationId: String?
  private var replyTask: Task<Void, Never>?
  private var moodTask: Task<Void, Never>?
  private let moodTiming: MoodTiming

  /// How long the oryx keeps talking / keeps its mood after a reply, and how long the reply stays on
  /// screen before an action leaves it. Tests pass `.instant`.
  nonisolated struct MoodTiming: Sendable {
    var minTalk: Duration = .seconds(1.5)
    var maxTalk: Duration = .seconds(5)
    var perCharacter: Duration = .milliseconds(30)
    var moodHold: Duration = .seconds(3)
    var beforeAction: Duration = .seconds(1)

    static let instant = MoodTiming(minTalk: .zero, maxTalk: .zero, perCharacter: .zero, moodHold: .zero,
                                    beforeAction: .zero)
  }

  // MARK: - Init
  init(chatService: AIChatServiceProtocol,
       placeId: String? = nil,
       placeName: String? = nil,
       language: String? = ContentLanguage.current.rawValue,
       moodTiming: MoodTiming = MoodTiming()) {
    self.chatService = chatService
    self.placeId = placeId
    self.placeName = placeName
    self.language = language
    self.moodTiming = moodTiming
  }

  // MARK: - Actions
  func greet() {
    mascotWaveCount += 1
  }

  func send() {
    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty, !isReplying else { return }
    messages.append(ChatMessage(text: text, isFromCurrentUser: true))
    let reply = ChatMessage(text: "", isFromCurrentUser: false, isStreaming: true)
    messages.append(reply)
    draft = ""
    stream(reply: reply.id, to: text)
  }

  /// Stops the reply in progress (leaving the screen). What arrived so far stays.
  func stop() {
    replyTask?.cancel()
    replyTask = nil
    requestedAction = nil
    moodTask?.cancel()
    moodTask = nil
    finishStreaming()
    isReplying = false
    isMascotTalking = false
    mascotEmotion = .idle
  }

  /// Hands the requested action to the screen, once.
  func takeAction() -> AgentAction? {
    defer { requestedAction = nil }
    return requestedAction
  }

  func startNewChat() {
    stop()
    messages = []
    draft = ""
    conversationId = nil
    greet()
  }

  // MARK: - Private Methods
  private func stream(reply id: UUID, to text: String) {
    replyTask?.cancel()
    moodTask?.cancel()
    isReplying = true
    isMascotTalking = false
    mascotEmotion = .thinking

    let request = AIChatRequest(message: text, conversationId: conversationId, placeId: placeId, language: language,
                                supportsActions: true)
    let events = chatService.send(request)

    replyTask = Task { [weak self] in
      var emotion: MascotEmotion = .happy
      var action: AgentAction?
      var talkStart: ContinuousClock.Instant?
      do {
        for try await event in events {
          guard let self else { return }
          switch event {
          case .started(let conversationId):
            self.conversationId = conversationId
          case .text(let piece):
            if talkStart == nil {
              talkStart = .now
              mascotEmotion = .idle
              isMascotTalking = true
            }
            update(id) { $0.text += piece }
          case .action(let requested):
            action = requested
          case .finished(let mood):
            emotion = mood
          }
        }
        guard let self, !Task.isCancelled else { return }
        update(id) { $0.isStreaming = false }
        if messages.first(where: { $0.id == id })?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true {
          // Nothing came back: say so instead of leaving an empty bubble.
          update(id) {
            $0.text = String(localized: "I couldn't think of an answer. Try asking another way.")
            $0.isError = true
          }
          emotion = .sad
        }
        if let action {
          // A moment to read the reply before another screen covers it.
          try await Task.sleep(for: moodTiming.beforeAction)
          requestedAction = action
        }
        isReplying = false
        replyTask = nil
        settleMood(emotion, talkingSince: talkStart, replyLength: messages.first { $0.id == id }?.text.count ?? 0)
      } catch {
        guard let self, !(error is CancellationError), !Task.isCancelled else { return }
        showError(error, in: id)
      }
    }
  }

  private func showError(_ error: Error, in id: UUID) {
    let text = Self.friendlyMessage(for: error)
    if let index = messages.firstIndex(where: { $0.id == id }), messages[index].text.isEmpty {
      messages[index].text = text
      messages[index].isStreaming = false
      messages[index].isError = true
    } else {
      update(id) { $0.isStreaming = false }
      messages.append(ChatMessage(text: text, isFromCurrentUser: false, isError: true))
    }
    isReplying = false
    replyTask = nil
    isMascotTalking = false
    settleMood(.sad, talkingSince: nil, replyLength: 0)
  }

  /// Keeps talking for roughly the time it takes to read the reply aloud, shows the mood, then idles.
  private func settleMood(_ emotion: MascotEmotion, talkingSince start: ContinuousClock.Instant?, replyLength: Int) {
    moodTask?.cancel()
    let timing = moodTiming
    let talk = min(max(timing.perCharacter * replyLength, timing.minTalk), timing.maxTalk)
    let remaining = start.map { talk - (ContinuousClock.now - $0) } ?? .zero

    if remaining <= .zero { isMascotTalking = false }
    mascotEmotion = emotion

    moodTask = Task { [weak self] in
      if remaining > .zero {
        try? await Task.sleep(for: remaining)
        guard let self, !Task.isCancelled else { return }
        isMascotTalking = false
      }
      try? await Task.sleep(for: timing.moodHold)
      guard let self, !Task.isCancelled else { return }
      moodTask = nil
      updateListening()
    }
  }

  private func finishStreaming() {
    for index in messages.indices where messages[index].isStreaming {
      messages[index].isStreaming = false
    }
    // A reply stopped before any text arrived leaves nothing behind.
    messages.removeAll { !$0.isFromCurrentUser && $0.text.isEmpty }
  }

  private func update(_ id: UUID, _ change: (inout ChatMessage) -> Void) {
    guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
    change(&messages[index])
  }

  /// Listens while the user types, unless a reply or its mood is still showing.
  private func updateListening() {
    guard replyTask == nil, moodTask == nil else { return }
    let isTyping = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    let emotion: MascotEmotion = isTyping ? .listening : .idle
    // Runs on every keystroke: only a change should redraw the screen.
    if mascotEmotion != emotion { mascotEmotion = emotion }
  }

  static func friendlyMessage(for error: Error) -> String {
    switch error as? DataError {
    case .network:
      return String(localized: "I can't reach the internet right now. Check your connection and try again.")
    case .validation(let reason):
      // e.g. the daily limit: "You've reached today's limit of 30 questions. Come back tomorrow!"
      return reason
    case .unauthorized:
      return String(localized: "Please sign in again to chat with me.")
    default:
      return String(localized: "Sorry, I couldn't answer that right now. Please try again in a moment.")
    }
  }
}
