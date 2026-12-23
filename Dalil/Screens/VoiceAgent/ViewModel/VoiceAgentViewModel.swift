//
//  VoiceAgentViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import Foundation

/// The floating oryx you can talk to from any screen.
///
/// A turn: the user taps the oryx (or says "يا دليل" / "Hey Dalil" when the wake word is on) →
/// `listening` while they speak, ending after a short silence → `thinking` while the guide (the same
/// RAG chat as the AI screen) starts answering → `speaking` while the voice reads the reply sentence
/// by sentence → a few seconds of follow-up listening without the wake word → back to waiting.
/// Tapping or saying the wake word while it talks interrupts it.
///
/// The microphone is open only while the wake word is on (and the app is in front) or during a turn.
@MainActor
@Observable
final class VoiceAgentViewModel {

  nonisolated enum Phase: Equatable, Sendable {
    /// Microphone closed.
    case idle
    /// Microphone open, waiting for the wake word.
    case waitingForWakeWord
    /// Asking for the microphone or downloading the speech model.
    case preparing
    /// Hearing the question.
    case listening
    case thinking
    case speaking
    /// Something went wrong; the message is shown in the panel.
    case problem(String)
  }

  // MARK: - Properties
  private(set) var phase: Phase = .idle
  /// The user's words this turn.
  private(set) var heard = ""
  /// The guide's words this turn.
  private(set) var reply = ""
  private(set) var mascotEmotion: MascotEmotion = .idle
  private(set) var isMascotTalking = false
  /// Bumped to make the oryx wave once.
  private(set) var mascotWaveCount = 0
  private(set) var isPanelVisible = false
  /// The first-launch hello in the panel.
  private(set) var showsIntro = false
  /// The microphone was refused: the panel offers a Settings button.
  private(set) var needsMicrophoneSettings = false
  /// Listening again right after a reply, without the wake word.
  private(set) var isFollowUp = false
  /// The place screen on top, so questions focus on it.
  private(set) var place: VoicePlaceContext?
  /// What the user asked the guide to do, once its reply has arrived (the voice keeps reading while the
  /// screen changes). `RootScreen` performs it (`takeAction()`).
  private(set) var requestedAction: AgentAction?

  /// "يا دليل" / "Hey Dalil" hands-free (off by default: it keeps the microphone open).
  var isWakeWordEnabled: Bool {
    didSet {
      defaults.set(isWakeWordEnabled, forKey: Keys.wakeWord)
      updateListening()
    }
  }

  /// The user can hide the floating oryx in Settings.
  var isOryxEnabled: Bool {
    didSet {
      defaults.set(isOryxEnabled, forKey: Keys.visible)
      if !isOryxEnabled { closePanel() }
      updateListening()
    }
  }

  /// Screens like AR and the AI chat hide the floating oryx while they are open.
  var isOryxVisible: Bool { isOryxEnabled && hideRequests == 0 }

  var isListening: Bool { phase == .listening }

  // MARK: - Dependencies
  private let chatService: AIChatServiceProtocol
  private let listener: SpeechListenerProtocol
  private let speaker: VoiceSpeakerProtocol
  private let microphone: MicrophonePermissionProviding
  private let defaults: UserDefaults
  private let timing: Timing

  // MARK: - Private Properties
  /// Signed in and the app is in front.
  private var isActive = false
  private var hideRequests = 0
  private var listenTask: Task<Void, Never>?
  /// The phase to enter once the listener is ready.
  private var phaseWhenReady: Phase = .waitingForWakeWord
  private var replyTask: Task<Void, Never>?
  private var speakerTask: Task<Void, Never>?
  private var timerTask: Task<Void, Never>?
  /// Everything heard since the microphone opened.
  private var transcript = ""
  /// How much of `transcript` is already used up (earlier questions, the oryx's own voice…).
  private var transcriptBase = 0
  private var conversationId: String?
  private var replyMood: MascotEmotion = .happy
  private var language: ContentLanguage { ContentLanguage.current }

  private enum Keys {
    static let wakeWord = "voiceGuide.wakeWord"
    static let visible = "voiceGuide.visible"
    static let introShown = "voiceGuide.introShown"
  }

  /// How long to wait at each step. Tests pass `.instant`.
  nonisolated struct Timing: Sendable {
    /// Silence after the last word that ends the question.
    var endOfSpeech: Duration = .seconds(1.3)
    /// Nothing said after a tap: give up.
    var noSpeech: Duration = .seconds(7)
    /// Listening for a follow-up after a reply.
    var followUp: Duration = .seconds(6)
    /// The panel stays up this long after a turn.
    var linger: Duration = .seconds(8)
    /// A problem message stays up this long.
    var problemHold: Duration = .seconds(5)

    static let instant = Timing(endOfSpeech: .milliseconds(1), noSpeech: .milliseconds(1), followUp: .milliseconds(1),
                                linger: .milliseconds(1), problemHold: .milliseconds(1))
  }

  // MARK: - Init
  init(chatService: AIChatServiceProtocol,
       listener: SpeechListenerProtocol,
       speaker: VoiceSpeakerProtocol,
       microphone: MicrophonePermissionProviding,
       defaults: UserDefaults = .standard,
       timing: Timing = Timing()) {
    self.chatService = chatService
    self.listener = listener
    self.speaker = speaker
    self.microphone = microphone
    self.defaults = defaults
    self.timing = timing
    isWakeWordEnabled = defaults.bool(forKey: Keys.wakeWord)
    isOryxEnabled = defaults.object(forKey: Keys.visible) as? Bool ?? true
    observeSpeaker()
  }

  isolated deinit {
    listenTask?.cancel()
    replyTask?.cancel()
    speakerTask?.cancel()
    timerTask?.cancel()
  }

  // MARK: - Lifecycle
  /// Signed in and in the foreground: the wake word may listen; first launch says hello.
  func activate() {
    guard !isActive else { return }
    isActive = true
    if isOryxVisible && !defaults.bool(forKey: Keys.introShown) {
      defaults.set(true, forKey: Keys.introShown)
      showsIntro = true
      isPanelVisible = true
      mascotWaveCount += 1
      after(timing.linger) { $0.hideIntro() }
    }
    updateListening()
  }

  /// Backgrounded or signed out: close the microphone and go quiet.
  func deactivate() {
    guard isActive else { return }
    isActive = false
    closePanel()
    stopListening()
    phase = .idle
    conversationId = nil
  }

  // MARK: - Actions
  func oryxTapped() {
    switch phase {
    case .listening:
      finishQuestion()
    case .thinking, .speaking:
      interruptReply()
      beginListening(afterWakeWord: false)
    case .preparing:
      break
    case .idle, .waitingForWakeWord, .problem:
      needsMicrophoneSettings = false
      if listenTask == nil {
        heard = ""
        reply = ""
        showsIntro = false
        isPanelVisible = true
        mascotEmotion = .listening
        startListening(then: .listening)
      } else {
        beginListening(afterWakeWord: false)
      }
    }
  }

  /// The panel's close button: stop talking, forget the conversation.
  func closePanel() {
    interruptReply()
    timerTask?.cancel()
    isPanelVisible = false
    showsIntro = false
    needsMicrophoneSettings = false
    isFollowUp = false
    heard = ""
    reply = ""
    conversationId = nil
    mascotEmotion = .idle
    returnToRest()
  }

  /// Hands the requested action to `RootScreen`, once.
  func takeAction() -> AgentAction? {
    defer { requestedAction = nil }
    return requestedAction
  }

  func hideOryx() {
    hideRequests += 1
    updateListening()
  }

  func showOryx() {
    hideRequests = max(hideRequests - 1, 0)
    updateListening()
  }

  func setPlace(_ place: VoicePlaceContext) {
    self.place = place
  }

  /// Leaving a place screen; ignored if another place screen took over meanwhile.
  func clearPlace(id: String) {
    if place?.id == id { place = nil }
  }

  // MARK: - Listening
  /// Opens or closes the microphone for the wake word when the settings or the screen change.
  private func updateListening() {
    let canShow = isActive && isOryxVisible
    switch phase {
    case .idle:
      if canShow && isWakeWordEnabled { startListening(then: .waitingForWakeWord) }
    case .waitingForWakeWord:
      if !(canShow && isWakeWordEnabled) {
        stopListening()
        phase = .idle
      }
    default:
      if !canShow {
        closePanel()
        stopListening()
        phase = .idle
      }
    }
  }

  private func startListening(then target: Phase) {
    guard listenTask == nil else {
      if target == .listening { beginListening(afterWakeWord: false) } else { phase = target }
      return
    }
    switch microphone.status {
    case .denied:
      needsMicrophoneSettings = true
      showProblem(Self.message(for: VoiceAgentError.microphoneDenied))
      return
    case .undetermined:
      phase = .preparing
      Task { [weak self] in
        guard let self else { return }
        if await microphone.request() {
          guard phase == .preparing else { return }
          phase = .idle
          startListening(then: target)
        } else {
          needsMicrophoneSettings = true
          showProblem(Self.message(for: VoiceAgentError.microphoneDenied))
        }
      }
      return
    case .granted:
      break
    }

    phase = .preparing
    phaseWhenReady = target
    transcript = ""
    transcriptBase = 0
    let events = listener.listen(language: language)
    listenTask = Task { [weak self] in
      do {
        for try await event in events {
          guard let self else { return }
          handle(event)
        }
        guard let self, !Task.isCancelled else { return }
        listenerEnded(with: nil)
      } catch {
        guard let self, !Task.isCancelled else { return }
        listenerEnded(with: error)
      }
    }
  }

  private func stopListening() {
    listenTask?.cancel()
    listenTask = nil
  }

  private func handle(_ event: SpeechListenerEvent) {
    switch event {
    case .preparing:
      break
    case .ready:
      guard phase == .preparing else { return }
      if phaseWhenReady == .listening {
        beginListening(afterWakeWord: false)
      } else {
        phase = .waitingForWakeWord
      }
    case .transcript(let text):
      receive(text)
    }
  }

  private func listenerEnded(with error: Error?) {
    listenTask = nil
    if let error {
      interruptReply()
      if error as? VoiceAgentError == .speechRecognitionDenied { needsMicrophoneSettings = true }
      showProblem(Self.message(for: error))
    } else if phase == .waitingForWakeWord || phase == .listening || phase == .preparing {
      // The system closed the microphone (a call, another app): rest until the next tap.
      phase = .idle
      if heard.isEmpty && reply.isEmpty { isPanelVisible = false }
    }
  }

  /// A new transcript from the listener: wake word, the question, or an interruption.
  private func receive(_ text: String) {
    transcript = text
    if transcriptBase > text.count { transcriptBase = text.count }
    let fresh = String(text.dropFirst(transcriptBase))

    switch phase {
    case .waitingForWakeWord, .thinking, .speaking, .problem:
      guard let command = WakeWordMatcher.command(afterWakeWordIn: fresh) else {
        // Forget long stretches of talk that never named the guide.
        if phase == .waitingForWakeWord && fresh.count > 400 { transcriptBase = text.count }
        return
      }
      interruptReply()
      beginListening(afterWakeWord: true)
      updateQuestion(command)
    case .listening:
      updateQuestion(WakeWordMatcher.command(afterWakeWordIn: fresh) ?? fresh.trimmingCharacters(in: WakeWordMatcher.trimmed))
    case .idle, .preparing:
      break
    }
  }

  /// Starts hearing a question. After a tap the question starts now; after the wake word it starts
  /// right after the wake word, which is already in the transcript.
  private func beginListening(afterWakeWord: Bool) {
    timerTask?.cancel()
    if !afterWakeWord { transcriptBase = transcript.count }
    phase = .listening
    isFollowUp = false
    heard = ""
    reply = ""
    showsIntro = false
    needsMicrophoneSettings = false
    isPanelVisible = true
    isMascotTalking = false
    mascotEmotion = .listening
    after(timing.noSpeech) { $0.finishQuestion() }
  }

  private func updateQuestion(_ text: String) {
    guard text != heard else { return }
    if isFollowUp && !text.isEmpty {
      // A follow-up question replaces the last answer on screen.
      isFollowUp = false
      reply = ""
      mascotEmotion = .listening
    }
    heard = text
    if !text.isEmpty { after(timing.endOfSpeech) { $0.finishQuestion() } }
  }

  private func finishQuestion() {
    timerTask?.cancel()
    let question = heard.trimmingCharacters(in: .whitespacesAndNewlines)
    transcriptBase = transcript.count
    guard !question.isEmpty else {
      isFollowUp = false
      returnToRest()
      lingerThenHide()
      return
    }
    ask(question)
  }

  // MARK: - Replying
  private func ask(_ question: String) {
    phase = .thinking
    isFollowUp = false
    reply = ""
    replyMood = .happy
    mascotEmotion = .thinking
    speaker.start(language: language)

    let request = AIChatRequest(message: String(question.prefix(AIChatRequest.maxMessageLength)),
                                conversationId: conversationId, placeId: place?.id, language: language.rawValue,
                                supportsActions: true)
    let events = chatService.send(request)
    replyTask = Task { [weak self] in
      var action: AgentAction?
      do {
        for try await event in events {
          guard let self else { return }
          switch event {
          case .started(let id):
            conversationId = id
          case .text(let piece):
            reply += piece
            speaker.append(piece)
          case .action(let requested):
            action = requested
          case .finished(let mood):
            replyMood = mood
          }
        }
        guard let self, !Task.isCancelled else { return }
        replyTask = nil
        if reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          speaker.stop()
          showProblem(String(localized: "I couldn't think of an answer. Try asking another way."))
        } else {
          speaker.finish()
        }
        requestedAction = action
      } catch {
        guard let self, !(error is CancellationError), !Task.isCancelled else { return }
        replyTask = nil
        speaker.stop()
        showProblem(Self.message(for: error))
      }
    }
  }

  private func observeSpeaker() {
    let updates = speaker.updates
    speakerTask = Task { [weak self] in
      for await update in updates {
        guard let self else { return }
        switch update {
        case .talking(let talking):
          isMascotTalking = talking
          if talking && phase == .thinking {
            phase = .speaking
            mascotEmotion = .idle
          }
        case .finished:
          replyFinished()
        }
      }
    }
  }

  /// The whole reply has been spoken: show the mood, then listen briefly for a follow-up.
  private func replyFinished() {
    guard phase == .thinking || phase == .speaking, replyTask == nil else { return }
    isMascotTalking = false
    mascotEmotion = replyMood
    guard listenTask != nil else {
      returnToRest()
      lingerThenHide()
      return
    }
    phase = .listening
    isFollowUp = true
    heard = ""
    transcriptBase = transcript.count
    after(timing.followUp) { $0.finishQuestion() }
  }

  private func interruptReply() {
    replyTask?.cancel()
    replyTask = nil
    speaker.stop()
    isMascotTalking = false
  }

  // MARK: - Resting
  /// Back to waiting for the wake word (microphone stays open) or to idle (microphone closes).
  private func returnToRest() {
    if isActive && isOryxVisible && isWakeWordEnabled && listenTask != nil {
      phase = .waitingForWakeWord
    } else {
      stopListening()
      phase = .idle
    }
  }

  /// Leaves the answer on screen for a while, then tidies up.
  private func lingerThenHide() {
    guard isPanelVisible else { return }
    after(timing.linger) { viewModel in
      viewModel.isPanelVisible = false
      viewModel.isFollowUp = false
      viewModel.heard = ""
      viewModel.reply = ""
      viewModel.mascotEmotion = .idle
    }
  }

  private func showProblem(_ message: String) {
    timerTask?.cancel()
    isFollowUp = false
    isMascotTalking = false
    mascotEmotion = .sad
    isPanelVisible = true
    phase = .problem(message)
    // A refused microphone waits for the user (the panel has a Settings button).
    guard !needsMicrophoneSettings else { return }
    after(timing.problemHold) { viewModel in
      guard case .problem = viewModel.phase else { return }
      viewModel.returnToRest()
      viewModel.isPanelVisible = false
      viewModel.mascotEmotion = .idle
    }
  }

  private func hideIntro() {
    guard showsIntro else { return }
    showsIntro = false
    isPanelVisible = false
  }

  /// Runs `action` after `delay` unless another timer replaces it first.
  private func after(_ delay: Duration, _ action: @escaping (VoiceAgentViewModel) -> Void) {
    timerTask?.cancel()
    timerTask = Task { [weak self] in
      try? await Task.sleep(for: delay)
      guard let self, !Task.isCancelled else { return }
      timerTask = nil
      action(self)
    }
  }

  #if DEBUG
  /// `DALIL_DEMO_VOICE`: asks `question` as if it had been spoken.
  func demoAsk(_ question: String) {
    showsIntro = false
    isPanelVisible = true
    heard = question
    ask(question)
  }
  #endif

  static func message(for error: Error) -> String {
    switch error as? VoiceAgentError {
    case .microphoneDenied:
      return String(localized: "Allow the microphone in Settings so I can hear you.")
    case .speechRecognitionDenied:
      return String(localized: "Allow Speech Recognition in Settings so I can understand you.")
    case .languageUnavailable:
      return String(localized: "Voice questions aren't supported in this language on your device yet. You can still type to me in Ask the guide.")
    case .audioUnavailable:
      return String(localized: "I can't use the microphone right now. Try again in a moment.")
    case nil:
      return AIChatViewModel.friendlyMessage(for: error)
    }
  }
}
