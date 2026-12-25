//
//  AIChatTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation
import Testing
@testable import Dalil

// MARK: - SSE Parser

struct ServerSentEventParserTests {

  @Test func parsesEventsEndedByBlankLines() {
    var parser = ServerSentEventParser()
    let events = parser.consume(bytes: Array("event: meta\ndata: {\"a\":1}\n\n: keep-alive\n\nevent: delta\ndata: x\n\n".utf8))
    #expect(events == [
      ServerSentEvent(event: "meta", data: "{\"a\":1}"),
      ServerSentEvent(event: "delta", data: "x"),
    ])
  }

  @Test func joinsDataLinesAndDefaultsToMessage() {
    var parser = ServerSentEventParser()
    let events = parser.consume(bytes: Array("data: one\r\ndata:two\r\n\r\n".utf8))
    #expect(events == [ServerSentEvent(event: "message", data: "one\ntwo")])
  }

  @Test func keepsLinesSplitAcrossChunksIncludingMultiByteCharacters() {
    var parser = ServerSentEventParser()
    let bytes = Array("event: delta\ndata: {\"text\":\"البتراء\"}\n\n".utf8)
    var events: [ServerSentEvent] = []
    // One byte at a time cuts every Arabic letter in half at some point.
    for byte in bytes { events += parser.consume(bytes: [byte]) }
    #expect(events == [ServerSentEvent(event: "delta", data: "{\"text\":\"البتراء\"}")])
  }

  @Test func finishFlushesALastEventWithoutBlankLine() {
    var parser = ServerSentEventParser()
    #expect(parser.consume(bytes: Array("event: done\ndata: {}".utf8)).isEmpty)
    #expect(parser.finish() == ServerSentEvent(event: "done", data: "{}"))
    #expect(parser.finish() == nil)
  }
}

// MARK: - Mapper

struct AIChatMapperTests {

  @Test func mapsMetaDeltaAndDone() throws {
    #expect(try AIChatMapper.event(from: .init(event: "meta", data: #"{"conversationId":"ABC-1"}"#)) == .started(conversationId: "abc-1"))
    #expect(try AIChatMapper.event(from: .init(event: "delta", data: #"{"text":"Petra "}"#)) == .text("Petra "))
    #expect(try AIChatMapper.event(from: .init(event: "done", data: #"{"conversationId":"abc-1","emotion":"sad"}"#)) == .finished(emotion: .sad))
    #expect(try AIChatMapper.event(from: .init(event: "message", data: "{}")) == nil)
  }

  @Test func mapsActions() throws {
    func action(_ json: String) throws -> AIChatEvent? {
      try AIChatMapper.event(from: .init(event: "action", data: json))
    }
    #expect(try action(#"{"type":"open_place","placeId":"ABC-1","placeName":"Petra"}"#) == .action(.openPlace(id: "abc-1")))
    #expect(try action(#"{"type":"open_screen","screen":"report_problem"}"#) == .action(.openScreen(.reportProblem)))
    #expect(try action(#"{"type":"draft_post","title":null,"text":"The Siq at dawn.","category":"adventure","placeId":"P-1"}"#)
      == .action(.draftPost(AgentPostDraft(text: "The Siq at dawn.", category: .adventure, placeId: "p-1"))))
    #expect(try action(#"{"type":"draft_review","placeId":"P-1","placeName":"Petra","rating":4,"text":"Quiet."}"#)
      == .action(.draftReview(AgentReviewDraft(placeId: "p-1", rating: 4, text: "Quiet."))))
    #expect(try action(#"{"type":"draft_review","placeId":"p-1","rating":9,"text":"Quiet."}"#)
      == .action(.draftReview(AgentReviewDraft(placeId: "p-1", rating: nil, text: "Quiet."))))
    #expect(try action(#"{"type":"draft_review","placeId":"p-1","rating":null,"text":""}"#) == nil)
    #expect(try action(#"{"type":"open_ar","placeId":"P-1","placeName":"Petra"}"#) == .action(.openAR(placeId: "p-1")))
    // Newer server, older app: the reply still shows, nothing is performed.
    #expect(try action(#"{"type":"open_moon","placeId":"p-1"}"#) == nil)
    #expect(try action(#"{"type":"open_screen","screen":"moon"}"#) == nil)
    #expect(try action(#"{"type":"draft_post","text":""}"#) == nil)
  }

  @Test func asksForActionsOnlyWhenTheScreenCanPerformThem() throws {
    func flag(_ request: AIChatRequest) throws -> Bool? {
      let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(AIChatRequestDTO(request))) as? [String: Any]
      #expect(json?["actionsVersion"] as? Int == 3, "the server offers review drafts from version 2, the AR view from 3")
      return json?["actions"] as? Bool
    }
    #expect(try flag(AIChatRequest(message: "Hi")) == false)
    #expect(try flag(AIChatRequest(message: "Hi", supportsActions: true)) == true)
  }

  @Test func unknownOrMissingEmotionIsHappy() {
    #expect(AIChatMapper.emotion(from: "ecstatic") == .happy)
    #expect(AIChatMapper.emotion(from: nil) == .happy)
    #expect(AIChatMapper.emotion(from: "thinking") == .thinking)
  }

  @Test func errorEventThrowsTheMappedDataError() {
    #expect(throws: DataError.validation(reason: "Too many questions today.")) {
      try AIChatMapper.event(from: .init(event: "error", data: #"{"error":true,"code":"rate_limited","reason":"Too many questions today."}"#))
    }
    #expect(throws: DataError.server) {
      try AIChatMapper.event(from: .init(event: "error", data: "not json"))
    }
  }
}

// MARK: - Supabase Repository

struct SupabaseAIChatRepositoryTests {

  private func makeRepository(_ handler: @escaping StubURLProtocol.Handler) -> SupabaseAIChatRepository {
    let (session, baseURL) = StubURLProtocol.make(handler: handler)
    return SupabaseAIChatRepository(
      functionURL: baseURL.appending(path: "functions/v1/ai-chat"),
      headers: ["apikey": "publishable-key", "Authorization": "Bearer publishable-key"],
      accessToken: { "access-1" },
      session: session
    )
  }

  private func collect(_ stream: AsyncThrowingStream<AIChatEvent, Error>) async throws -> [AIChatEvent] {
    var events: [AIChatEvent] = []
    for try await event in stream { events.append(event) }
    return events
  }

  private static let request = AIChatRequest(message: "When was Petra built?", conversationId: nil, placeId: "petra", language: "en")

  @Test func postsTheQuestionWithTheUserTokenAndStreamsEvents() async throws {
    let repository = makeRepository { request in
      #expect(request.httpMethod == "POST")
      #expect(request.url?.path() == "/functions/v1/ai-chat")
      #expect(request.bearerToken == "access-1", "the user's token, not the publishable key")
      #expect(request.value(forHTTPHeaderField: "apikey") == "publishable-key")
      #expect(request.value(forHTTPHeaderField: "Accept") == "text/event-stream")
      let body = (try? JSONSerialization.jsonObject(with: request.bodyData ?? Data())) as? [String: Any] ?? [:]
      #expect(body["message"] as? String == "When was Petra built?")
      #expect(body["placeId"] as? String == "petra")
      #expect(body["language"] as? String == "en")
      return .json(200, """
      event: meta
      data: {"conversationId":"c-1"}

      event: delta
      data: {"text":"Around the "}

      event: delta
      data: {"text":"5th century BCE."}

      event: done
      data: {"conversationId":"c-1","emotion":"happy"}

      """)
    }

    let events = try await collect(repository.streamReply(to: Self.request))
    #expect(events == [.started(conversationId: "c-1"), .text("Around the "), .text("5th century BCE."), .finished(emotion: .happy)])
  }

  @Test func dailyLimitBecomesAValidationErrorWithTheServerMessage() async {
    let repository = makeRepository { _ in
      .json(429, #"{"error":true,"code":"rate_limited","reason":"You've reached today's limit of 30 questions. Come back tomorrow!"}"#)
    }
    await #expect(throws: DataError.validation(reason: "You've reached today's limit of 30 questions. Come back tomorrow!")) {
      _ = try await collect(repository.streamReply(to: Self.request))
    }
  }

  @Test func errorEventMidStreamThrowsAfterTheTextSoFar() async {
    let received = ReceivedEvents()
    let repository = makeRepository { _ in
      .json(200, "event: meta\ndata: {\"conversationId\":\"c-1\"}\n\nevent: delta\ndata: {\"text\":\"Hi\"}\n\nevent: error\ndata: {\"error\":true,\"code\":\"internal\",\"reason\":\"boom\"}\n\n")
    }
    await #expect(throws: DataError.server) {
      for try await event in repository.streamReply(to: Self.request) { await received.append(event) }
    }
    #expect(await received.events == [.started(conversationId: "c-1"), .text("Hi")])
  }

  @Test func streamCutBeforeDoneIsAServerError() async {
    let repository = makeRepository { _ in .json(200, "event: delta\ndata: {\"text\":\"Hi\"}\n\n") }
    await #expect(throws: DataError.server) {
      _ = try await collect(repository.streamReply(to: Self.request))
    }
  }

  @Test func offlineIsANetworkError() async {
    let repository = makeRepository { _ in .transportFailure() }
    await #expect(throws: DataError.network) {
      _ = try await collect(repository.streamReply(to: Self.request))
    }
  }
}

private actor ReceivedEvents {
  var events: [AIChatEvent] = []
  func append(_ event: AIChatEvent) { events.append(event) }
}

// MARK: - Service and In-Memory Repository

@MainActor
struct AIChatServiceTests {

  @Test func rejectsBlankAndTooLongQuestionsBeforeCallingTheRepository() async {
    let service = AIChatService(repository: InMemoryAIChatRepository(store: SampleData.makeStore(signedIn: true), wordDelay: .zero))
    await #expect(throws: DataError.validation(reason: "Write a question first.")) {
      for try await _ in service.send(AIChatRequest(message: "   ")) {}
    }
    let long = String(repeating: "a", count: AIChatRequest.maxMessageLength + 1)
    await #expect(throws: DataError.self) {
      for try await _ in service.send(AIChatRequest(message: long)) {}
    }
  }

  @Test func inMemoryGuideAnswersAboutTheCurrentPlace() async throws {
    let service = AIChatService(repository: InMemoryAIChatRepository(store: SampleData.makeStore(signedIn: true), wordDelay: .zero))
    var text = ""
    var events: [AIChatEvent] = []
    for try await event in service.send(AIChatRequest(message: " Tell me more ", placeId: "petra")) {
      events.append(event)
      if case .text(let piece) = event { text += piece }
    }
    guard case .started = events.first else { Issue.record("starts with .started"); return }
    #expect(events.last == .finished(emotion: .happy))
    #expect(text.contains("Petra"))
  }

  @Test func inMemoryGuideOffersActionsOnlyWhenAsked() async throws {
    let service = AIChatService(repository: InMemoryAIChatRepository(store: SampleData.makeStore(signedIn: true), wordDelay: .zero))
    func actions(_ message: String, supported: Bool) async throws -> [AgentAction] {
      var actions: [AgentAction] = []
      for try await event in service.send(AIChatRequest(message: message, supportsActions: supported)) {
        if case .action(let action) = event { actions.append(action) }
      }
      return actions
    }
    #expect(try await actions("Open Petra", supported: true) == [.openPlace(id: "petra")])
    #expect(try await actions("Open settings", supported: true) == [.openScreen(.settings)])
    #expect(try await actions("Review Petra, 4 stars: The Siq was quiet.", supported: true)
      == [.draftReview(AgentReviewDraft(placeId: "petra", rating: 4, text: "The Siq was quiet."))])
    #expect(try await actions("Tell me about Petra", supported: true).isEmpty)
    #expect(try await actions("Open Petra", supported: false).isEmpty)
  }

  @Test func inMemoryGuideRequiresSignIn() async {
    let service = AIChatService(repository: InMemoryAIChatRepository(store: SampleData.makeStore(signedIn: false), wordDelay: .zero))
    await #expect(throws: DataError.unauthorized) {
      for try await _ in service.send(AIChatRequest(message: "Hi")) {}
    }
  }
}

// MARK: - View Model

@MainActor
struct AIChatViewModelTests {

  private func makeViewModel(_ service: ScriptedAIChatService, placeId: String? = nil) -> AIChatViewModel {
    AIChatViewModel(chatService: service, placeId: placeId, placeName: placeId == nil ? nil : "Petra",
                    language: "en", moodTiming: .instant)
  }

  /// Lets the reply task run until `condition` holds (or gives up after ~1 s).
  private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() {
      try? await Task.sleep(for: .milliseconds(5))
    }
  }

  @Test func streamsTheReplyIntoOneBubbleAndKeepsTheConversation() async {
    let service = ScriptedAIChatService([
      .events([.started(conversationId: "c-1"), .text("Around "), .text("312 BCE."), .finished(emotion: .happy)]),
      .events([.started(conversationId: "c-1"), .text("The Nabataeans."), .finished(emotion: .happy)]),
    ])
    let viewModel = makeViewModel(service, placeId: "petra")

    viewModel.draft = "When was Petra built?"
    viewModel.send()
    #expect(viewModel.isReplying)
    #expect(viewModel.mascotEmotion == .thinking)
    #expect(viewModel.messages.count == 2)
    #expect(viewModel.messages[1].isStreaming)

    await waitUntil { !viewModel.isReplying }
    #expect(viewModel.messages.map(\.text) == ["When was Petra built?", "Around 312 BCE."])
    #expect(viewModel.messages[1].isStreaming == false)
    #expect(viewModel.messages[1].isError == false)
    await waitUntil { viewModel.mascotEmotion == .idle }
    #expect(!viewModel.isMascotTalking)

    viewModel.draft = "Who built it?"
    viewModel.send()
    await waitUntil { !viewModel.isReplying }
    #expect(viewModel.messages.count == 4)
    let requests = service.requests
    #expect(requests.map(\.conversationId) == [nil, "c-1"], "follow-ups continue the thread")
    #expect(requests.allSatisfy { $0.placeId == "petra" && $0.language == "en" })
  }

  @Test func errorsShowAFriendlyMessageAndASadOryx() async {
    let limit = "You've reached today's limit of 30 questions. Come back tomorrow!"
    let service = ScriptedAIChatService([.failure(DataError.validation(reason: limit), after: [])])
    let viewModel = makeViewModel(service)

    viewModel.draft = "Hi"
    viewModel.send()
    await waitUntil { !viewModel.isReplying }
    #expect(viewModel.messages.count == 2)
    #expect(viewModel.messages[1].text == limit)
    #expect(viewModel.messages[1].isError)
    #expect(viewModel.mascotEmotion == .sad || viewModel.mascotEmotion == .idle)
  }

  @Test func errorAfterSomeTextKeepsItAndAddsAnErrorBubble() async {
    let service = ScriptedAIChatService([.failure(DataError.network, after: [.started(conversationId: "c-1"), .text("Petra is")])])
    let viewModel = makeViewModel(service)

    viewModel.draft = "Hi"
    viewModel.send()
    await waitUntil { !viewModel.isReplying }
    #expect(viewModel.messages.map(\.text) == ["Hi", "Petra is", AIChatViewModel.friendlyMessage(for: DataError.network)])
    #expect(viewModel.messages[2].isError)
  }

  @Test func stopCancelsTheReplyAndDropsAnEmptyBubble() async {
    let service = ScriptedAIChatService([.hang])
    let viewModel = makeViewModel(service)

    viewModel.draft = "Hi"
    viewModel.send()
    #expect(viewModel.messages.count == 2)
    viewModel.stop()
    #expect(!viewModel.isReplying)
    #expect(viewModel.messages.count == 1)
    #expect(viewModel.mascotEmotion == .idle)
    await waitUntil { service.cancelled }
    #expect(service.cancelled, "leaving the screen stops the request")
  }

  @Test func handsOverAnActionOnceWhenTheReplyIsComplete() async {
    let service = ScriptedAIChatService([
      .events([.started(conversationId: "c-1"), .action(.openPlace(id: "petra")), .text("Opening Petra."), .finished(emotion: .happy)]),
      .failure(DataError.network, after: [.action(.openPlace(id: "petra")), .text("Opening")]),
    ])
    let viewModel = makeViewModel(service)

    viewModel.draft = "Open Petra"
    viewModel.send()
    #expect(viewModel.requestedAction == nil)
    await waitUntil { !viewModel.isReplying }
    #expect(service.requests.first?.supportsActions == true)
    #expect(viewModel.messages.last?.text == "Opening Petra.")
    #expect(viewModel.takeAction() == .openPlace(id: "petra"))
    #expect(viewModel.takeAction() == nil)

    // A reply that failed half-way does nothing.
    viewModel.draft = "Open Petra"
    viewModel.send()
    await waitUntil { !viewModel.isReplying }
    #expect(viewModel.requestedAction == nil)
  }

  @Test func aiChatIgnoresBlankDrafts() {
    let viewModel = makeViewModel(ScriptedAIChatService([.hang]))
    viewModel.draft = "  "
    #expect(!viewModel.canSend)
    viewModel.send()
    #expect(viewModel.messages.isEmpty)

    viewModel.draft = "Where should I eat in Amman?"
    viewModel.send()
    #expect(viewModel.messages.count == 2, "the question plus the reply bubble being written")
    #expect(viewModel.messages[0].isFromCurrentUser)
    #expect(viewModel.draft.isEmpty)
    #expect(!viewModel.canSend, "one question at a time")

    viewModel.startNewChat()
    #expect(viewModel.messages.isEmpty)
    #expect(!viewModel.isReplying)
  }
}

// MARK: - Test Doubles

/// Plays one script per `send`, records the requests and whether a stream was cancelled.
/// Shared with VoiceAgentTests.
nonisolated final class ScriptedAIChatService: AIChatServiceProtocol, @unchecked Sendable {

  enum Script {
    case events([AIChatEvent])
    case failure(Error, after: [AIChatEvent])
    /// Never finishes (until cancelled).
    case hang
  }

  private let lock = NSLock()
  private var scripts: [Script]
  private var _requests: [AIChatRequest] = []
  private var _cancelled = false

  init(_ scripts: [Script]) { self.scripts = scripts }

  var requests: [AIChatRequest] { lock.withLock { _requests } }
  var cancelled: Bool { lock.withLock { _cancelled } }

  func send(_ request: AIChatRequest) -> AsyncThrowingStream<AIChatEvent, Error> {
    let script: Script = lock.withLock {
      _requests.append(request)
      return scripts.isEmpty ? .hang : scripts.removeFirst()
    }
    return AsyncThrowingStream { continuation in
      continuation.onTermination = { [weak self] termination in
        if case .cancelled = termination { self?.lock.withLock { self?._cancelled = true } }
      }
      switch script {
      case .events(let events):
        events.forEach { continuation.yield($0) }
        continuation.finish()
      case .failure(let error, let events):
        events.forEach { continuation.yield($0) }
        continuation.finish(throwing: error)
      case .hang:
        break
      }
    }
  }
}
