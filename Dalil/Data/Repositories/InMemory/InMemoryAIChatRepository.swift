//
//  InMemoryAIChatRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation

/// Offline stand-in for the `ai-chat` function: answers from the sample places (description and
/// key facts), streamed word by word so the oryx and the UI behave like the real thing.
final class InMemoryAIChatRepository: AIChatRepositoryProtocol {

  // MARK: - Dependencies
  private let store: InMemoryStore
  private let wordDelay: Duration

  // MARK: - Init
  /// `wordDelay` paces the fake stream; tests pass `.zero`.
  init(store: InMemoryStore, wordDelay: Duration = .milliseconds(40)) {
    self.store = store
    self.wordDelay = wordDelay
  }

  // MARK: - AIChatRepositoryProtocol
  func streamReply(to request: AIChatRequest) -> AsyncThrowingStream<AIChatEvent, Error> {
    guard store.currentUser != nil else {
      return AsyncThrowingStream { $0.finish(throwing: DataError.unauthorized) }
    }
    let action = request.supportsActions ? action(for: request.message) : nil
    let (reply, emotion) = action.map { (confirmation(of: $0), .happy) } ?? cannedReply(for: request)
    let conversationId = request.conversationId ?? UUID().uuidString.lowercased()
    let delay = wordDelay

    return AsyncThrowingStream { continuation in
      let task = Task {
        do {
          continuation.yield(.started(conversationId: conversationId))
          if let action { continuation.yield(.action(action)) }
          let words = reply.split(separator: " ", omittingEmptySubsequences: false)
          for (index, word) in words.enumerated() {
            if delay > .zero { try await Task.sleep(for: delay) }
            try Task.checkCancellation()
            continuation.yield(.text(index == words.count - 1 ? String(word) : "\(word) "))
          }
          continuation.yield(.finished(emotion: emotion))
          continuation.finish()
        } catch {
          continuation.finish(throwing: error)
        }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }

  // MARK: - Private Methods

  /// "Open Petra", "open Petra in AR", "open settings", "write a post about …", "review Petra, 4 stars: …" (English only; the
  /// real guide understands more).
  private func action(for message: String) -> AgentAction? {
    let request = message.lowercased()
    if request.hasPrefix("open ") {
      let target = request.dropFirst("open ".count)
      if let place = place(in: request) {
        return target.split(separator: " ").contains("ar") ? .openAR(placeId: place.id) : .openPlace(id: place.id)
      }
      return AgentScreen.allCases.first { target.contains($0.rawValue) }.map(AgentAction.openScreen)
    }
    if let subject = message.range(of: "post about ", options: .caseInsensitive).map({ message[$0.upperBound...] }), !subject.isEmpty {
      let text = subject.prefix(1).uppercased() + subject.dropFirst()
      return .draftPost(AgentPostDraft(text: "\(text) #Jordan", category: .personal, placeId: place(in: request)?.id))
    }
    if request.contains("review"), let place = place(in: request) {
      let rating = request.firstMatch(of: /([1-5]) stars?/).flatMap { Int($0.1) }
      let text = message.split(separator: ":", maxSplits: 1).dropFirst().first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
      if rating != nil || !text.isEmpty { return .draftReview(AgentReviewDraft(placeId: place.id, rating: rating, text: text)) }
    }
    return nil
  }

  private func confirmation(of action: AgentAction) -> String {
    switch action {
    case .openPlace, .openAR, .openScreen: "Sure, opening it for you."
    case .draftPost: "I wrote a draft for you. Check it, then tap Post."
    case .draftReview: "Your review is ready. Check it and the stars, then tap Save."
    }
  }

  private func place(in question: String) -> Place? {
    store.places.first { question.contains($0.name.lowercased()) || question.contains($0.id) }
  }

  private func cannedReply(for request: AIChatRequest) -> (String, MascotEmotion) {
    let question = request.message.lowercased()
    let place = store.places.first { $0.id == request.placeId }
      ?? place(in: question)

    guard let place else {
      return ("I'm Dalil's guide for Petra, Wadi Rum and other places in Jordan. Ask me about their history, what to see or when to visit!", .happy)
    }
    var reply = "Here's what I know about \(place.name): \(place.description)"
    if !place.keyFacts.isEmpty {
      reply += " Good to know: " + place.keyFacts.joined(separator: "; ") + "."
    }
    return (reply, .happy)
  }
}
