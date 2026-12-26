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
/// `listening` while they speak, ending after a short silence → `thinking` while the server turns the
/// recording into text and the guide (the same RAG chat as the AI screen) starts answering → `speaking`
/// while the voice reads the reply sentence by sentence → a few seconds of follow-up listening without
/// the wake word → back to waiting. Tapping while it talks interrupts it.
///
/// The words shown while the user talks come from the phone's own recognizer. They are a preview: the
/// server hears names and Arabic better, so its text is what gets asked, and the preview only steps in
/// when the server can't be reached.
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
  /// How loud the user is right now, 0…1, so they can see that the guide hears them.
  private(set) var microphoneLevel: Float = 0
  /// The phone's speech model is on its way (first use of the wake word in a language).
  private(set) var isDownloadingModel = false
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

  /// The user is asking something, or the guide is answering.
  var isInConversation: Bool {
    switch phase {
    case .preparing, .listening, .thinking, .speaking: true
    case .idle, .waitingForWakeWord, .problem: false
    }
  }

  // MARK: - Dependencies
  private let chatService: AIChatServiceProtocol
  private let listener: SpeechListenerProtocol
  private let speaker: VoiceSpeakerProtocol
  private let microphone: MicrophonePermissionProviding
  /// Turns the recorded question into text; without it the on-device words are asked.
  private let recognition: SpeechRecognitionServiceProtocol?
  private let defaults: UserDefaults
  private let timing: Timing

  // MARK: - Private Properties
  /// Signed in and the app is in front.
  private var isActive = false
  private var hideRequests = 0
  private var listenTask: Task<Void, Never>?
  /// The phase to enter once the listener is ready.
  private var phaseWhenReady: Phase = .waitingForWakeWord
  private var isMicrophoneOpen = false
  /// The phone's own recognizer works; it can take long, or never get there.
  private var areWordsReady = false
  private var replyTask: Task<Void, Never>?
  private var speakerTask: Task<Void, Never>?
  private var timerTask: Task<Void, Never>?
  /// The user's voice was noticed in this question, and hasn't paused since.
  private var didSpeak = false
  private var isSpeaking = false
  private var followsWakeWord = false
  /// A noise was taken for a question once in this turn; the user gets another chance without a message.
  private var hasRetried = false
  /// How often the end of the words was ignored because the voice went on.
  private var extensions = 0
  private var conversationId: String?
  private var replyMood: MascotEmotion = .happy
  private var language: ContentLanguage { ContentLanguage.current }
  /// The server understands a recording, so only without it a question has to wait for the recognizer.
  private var canHearQuestion: Bool { isMicrophoneOpen && (recognition != nil || areWordsReady) }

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
    /// The longest question.
    var maxQuestion: Duration = .seconds(28)
    /// Listening for a follow-up after a reply.
    var followUp: Duration = .seconds(6)
    /// The panel stays up this long after a turn.
    var linger: Duration = .seconds(8)
    /// A problem message stays up this long.
    var problemHold: Duration = .seconds(5)
    /// The microphone didn't open after a tap: say so.
    var preparing: Duration = .seconds(12)

    static let instant = Timing(endOfSpeech: .milliseconds(1), noSpeech: .milliseconds(1), followUp: .milliseconds(1),
                                linger: .milliseconds(1), problemHold: .milliseconds(1))
  }

  // MARK: - Init
  init(chatService: AIChatServiceProtocol,
       listener: SpeechListenerProtocol,
       speaker: VoiceSpeakerProtocol,
       microphone: MicrophonePermissionProviding,
       recognition: SpeechRecognitionServiceProtocol? = nil,
       defaults: UserDefaults = .standard,
       timing: Timing = Timing()) {
    self.chatService = chatService
    self.listener = listener
    self.speaker = speaker
    self.microphone = microphone
    self.recognition = recognition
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
      finishQuestion(tapped: true)
    case .thinking, .speaking:
      interruptReply()
      listenToQuestion()
    case .preparing:
      // The question starts by itself in a moment.
      break
    case .idle, .waitingForWakeWord, .problem:
      hasRetried = false
      listenToQuestion()
    }
  }

  private func listenToQuestion() {
    needsMicrophoneSettings = false
    heard = ""
    reply = ""
    showsIntro = false
    isPanelVisible = true
    mascotEmotion = .listening
    startListening(then: .listening)
  }

  /// The panel's close button: stop talking, forget the conversation.
  func closePanel() {
    endTurn()
    conversationId = nil
  }

  /// The user plays a place's narration: they want to hear that now, and the narrator isn't asking anything.
  func narrationStarted() {
    if isInConversation { endTurn() }
  }

  /// Drops the question or the answer, and closes the panel.
  private func endTurn() {
    // Otherwise what was heard so far would become part of the next question.
    if phase == .listening { _ = listener.finishQuestion() }
    interruptReply()
    timerTask?.cancel()
    isPanelVisible = false
    showsIntro = false
    needsMicrophoneSettings = false
    isFollowUp = false
    heard = ""
    reply = ""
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
      if canShow && isWakeWordEnabled { startListening(then: .waitingForWakeWord) } else { stopListening() }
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

  /// Opens the microphone, if it isn't open yet, for a question or for the wake word. Only a question shows
  /// that it is getting ready: the wake word's speech model may take long, and tapping works without it.
  private func startListening(then target: Phase) {
    guard listenTask == nil else { return wait(for: target) }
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

    let events = listener.listen(language: language,
                                 needsWords: recognition == nil || target == .waitingForWakeWord)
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
    wait(for: target)
  }

  /// Enters `target` now, or once the listener gets there.
  private func wait(for target: Phase) {
    phaseWhenReady = target
    if target != .listening {
      phase = restingPhase
    } else if canHearQuestion {
      beginListening(afterWakeWord: false)
    } else {
      phase = .preparing
      after(timing.preparing) { $0.preparingTookTooLong() }
    }
  }

  private func preparingTookTooLong() {
    // The panel says that the model is downloading, and can be closed.
    guard phase == .preparing, !isDownloadingModel else { return }
    stopListening()
    showProblem(Self.message(for: VoiceAgentError.audioUnavailable))
  }

  private func stopListening() {
    listenTask?.cancel()
    listenerStopped()
  }

  private func listenerStopped() {
    listenTask = nil
    isMicrophoneOpen = false
    areWordsReady = false
    microphoneLevel = 0
    isDownloadingModel = false
  }

  private func handle(_ event: SpeechListenerEvent) {
    switch event {
    case .preparing:
      isDownloadingModel = true
    case .microphoneOpen:
      isMicrophoneOpen = true
      listenerProgressed()
    case .ready:
      isDownloadingModel = false
      isMicrophoneOpen = true
      areWordsReady = true
      listenerProgressed()
    case .transcript(let text):
      receive(text)
    case .level(let level):
      if phase == .listening { microphoneLevel = level }
    case .speechStarted:
      guard phase == .listening else { return }
      didSpeak = true
      isSpeaking = true
      after(timing.maxQuestion) { $0.finishQuestion() }
    case .speechEnded:
      guard phase == .listening else { return }
      isSpeaking = false
      pausedSpeaking()
    }
  }

  private func listenerProgressed() {
    if phase == .preparing && phaseWhenReady == .listening {
      if canHearQuestion { beginListening(afterWakeWord: false) }
    } else if phase == .idle {
      phase = restingPhase
    }
  }

  private func listenerEnded(with error: Error?) {
    listenerStopped()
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

  /// New on-device words: the wake word, the question, or an interruption.
  private func receive(_ text: String) {
    switch phase {
    case .waitingForWakeWord, .thinking, .speaking, .problem:
      guard let command = WakeWordMatcher.command(afterWakeWordIn: text) else {
        // Forget long stretches of talk that never named the guide.
        if phase == .waitingForWakeWord && text.count > 400 { listener.forgetWords() }
        return
      }
      interruptReply()
      beginListening(afterWakeWord: true)
      updateQuestion(command)
    case .listening:
      updateQuestion(WakeWordMatcher.command(afterWakeWordIn: text) ?? text.trimmingCharacters(in: WakeWordMatcher.trimmed))
    case .idle, .preparing:
      break
    }
  }

  /// Starts hearing a question. After a tap the question starts now; after the wake word it starts
  /// right after the wake word, which has already been heard.
  private func beginListening(afterWakeWord: Bool) {
    startQuestion(afterWakeWord: afterWakeWord)
    isFollowUp = false
    reply = ""
    showsIntro = false
    needsMicrophoneSettings = false
    isPanelVisible = true
    isMascotTalking = false
    mascotEmotion = .listening
    after(timing.noSpeech) { $0.finishQuestion() }
  }

  private func startQuestion(afterWakeWord: Bool) {
    timerTask?.cancel()
    phase = .listening
    heard = ""
    microphoneLevel = 0
    didSpeak = false
    isSpeaking = false
    extensions = 0
    followsWakeWord = afterWakeWord
    listener.startQuestion(afterWakeWord: afterWakeWord)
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
    extensions = 0
    if !text.isEmpty { after(timing.endOfSpeech) { $0.wordsStopped() } }
  }

  /// No new words for a while. The recognizer may just be behind, or not know the language: while the
  /// voice goes on, wait a little longer (not forever, as a noisy room sounds like a voice).
  private func wordsStopped() {
    guard isSpeaking && extensions < 3 else { return finishQuestion() }
    extensions += 1
    after(timing.endOfSpeech) { $0.wordsStopped() }
  }

  /// The voice went quiet. After the wake word alone, the question is still to come.
  private func pausedSpeaking() {
    guard followsWakeWord && heard.isEmpty else { return finishQuestion() }
    startQuestion(afterWakeWord: false)
    after(timing.noSpeech) { $0.finishQuestion() }
  }

  /// The question is over: turn the recording into text and ask it.
  private func finishQuestion(tapped: Bool = false) {
    timerTask?.cancel()
    let words = heard.trimmingCharacters(in: .whitespacesAndNewlines)
    let wasFollowUp = isFollowUp
    let recording = listener.finishQuestion()
    microphoneLevel = 0
    isFollowUp = false

    // A tap sends what was said even when it was too quiet to notice.
    guard didSpeak || tapped || !words.isEmpty, let recognition, let recording else {
      if words.isEmpty {
        nothingHeard(quietly: wasFollowUp, String(localized: "I didn't hear anything. Tap me and ask again."))
      } else {
        ask(words)
      }
      return
    }

    phase = .thinking
    mascotEmotion = .thinking
    let request = TranscriptionRequest(audio: recording, language: language.rawValue)
    replyTask = Task { [weak self] in
      let result: Result<String, Error>
      do {
        result = .success(try await recognition.transcribe(request))
      } catch {
        result = .failure(error)
      }
      guard let self, !Task.isCancelled else { return }
      replyTask = nil
      transcribed(result, words: words, wasFollowUp: wasFollowUp, tapped: tapped)
    }
  }

  /// - Parameter words: what the phone itself understood, for when the server didn't.
  private func transcribed(_ result: Result<String, Error>, words: String, wasFollowUp: Bool, tapped: Bool) {
    switch result {
    case .success(let text):
      let command = WakeWordMatcher.command(afterWakeWordIn: text) ?? ""
      let question = command.isEmpty ? text : command
      heard = question
      if wasFollowUp { reply = "" }
      ask(question)
    case .failure where !words.isEmpty:
      ask(words)
    case .failure(let error):
      if case .validation(let reason) = error as? DataError {
        if !wasFollowUp && !tapped && !hasRetried && listenTask != nil {
          hasRetried = true
          return beginListening(afterWakeWord: false)
        }
        nothingHeard(quietly: wasFollowUp, reason)
      } else {
        showProblem(Self.message(for: error))
      }
    }
  }

  /// Says so, except after an answer: then the user simply had no further question.
  private func nothingHeard(quietly: Bool, _ message: String) {
    guard !quietly else {
      mascotEmotion = replyMood
      returnToRest()
      lingerThenHide()
      return
    }
    showProblem(message)
  }

  // MARK: - Replying
  private func ask(_ question: String) {
    phase = .thinking
    isFollowUp = false
    reply = ""
    replyMood = .happy
    mascotEmotion = .thinking
    speaker.start(language: ContentLanguage.spoken(in: question))

    let request = AIChatRequest(message: String(question.prefix(AIChatRequest.maxMessageLength)),
                                conversationId: conversationId, placeId: place?.id, language: language.rawValue,
                                supportsActions: true, isSpoken: true)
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
    startQuestion(afterWakeWord: false)
    isFollowUp = true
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
    if !(isActive && isOryxVisible && isWakeWordEnabled) { stopListening() }
    phase = restingPhase
  }

  /// The green dot means the wake word is heard, so not before the recognizer works.
  private var restingPhase: Phase {
    isWakeWordEnabled && listenTask != nil && areWordsReady ? .waitingForWakeWord : .idle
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
