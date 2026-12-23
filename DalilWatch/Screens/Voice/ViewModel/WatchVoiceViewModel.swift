//
//  WatchVoiceViewModel.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation
import WatchKit

/// The oryx voice guide on Apple Watch. Opening it starts listening; the recorder stops after a
/// pause, `ai-transcribe` turns the recording into text, the guide answers (`ai-chat`) and the
/// answer is spoken while it streams (`ai-voice`, on-device voice as fallback). After an answer
/// it listens a few seconds more for a follow-up, then rests.
@MainActor
@Observable
final class WatchVoiceViewModel {

  enum Phase: Equatable {
    case idle
    case listening
    /// The recording is being turned into text.
    case transcribing
    case thinking
    case speaking
    /// No account on the watch yet: the iPhone has to connect it.
    case needsPhone
    case problem(String)
  }

  // MARK: - Properties
  private(set) var phase: Phase = .idle
  /// The question as the server understood it.
  private(set) var heard = ""
  /// The answer so far.
  private(set) var reply = ""
  /// Microphone loudness 0…1 while listening.
  private(set) var level: Float = 0
  private(set) var emotion: MascotEmotion = .idle
  /// Sound is coming out right now (the oryx moves its mouth).
  private(set) var isTalking = false
  /// Listening for a follow-up after an answer (ends quietly if nothing is said).
  private(set) var isFollowUp = false
  private(set) var place: VoicePlaceContext?

  var isSignedIn: Bool { account.isSignedIn }
  /// Why the phone couldn't connect the watch, if it said.
  var phoneMessage: String? { account.phoneMessage }

  // MARK: - Dependencies
  private let chatService: AIChatServiceProtocol
  private let recognition: SpeechRecognitionServiceProtocol
  private let recorder: SpeechRecorderProtocol
  private let speaker: VoiceSpeakerProtocol
  private let microphone: MicrophonePermissionProviding
  private let account: WatchAccount
  private let playHaptic: (WKHapticType) -> Void

  // MARK: - Private Properties
  private var isOpen = false
  private var conversationId: String?
  private var recordTask: Task<Void, Never>?
  private var transcribeTask: Task<Void, Never>?
  private var chatTask: Task<Void, Never>?
  private var speakerTask: Task<Void, Never>?

  // MARK: - Init
  init(chatService: AIChatServiceProtocol,
       recognition: SpeechRecognitionServiceProtocol,
       recorder: SpeechRecorderProtocol,
       speaker: VoiceSpeakerProtocol,
       microphone: MicrophonePermissionProviding,
       account: WatchAccount,
       playHaptic: @escaping (WKHapticType) -> Void = { WKInterfaceDevice.current().play($0) }) {
    self.chatService = chatService
    self.recognition = recognition
    self.recorder = recorder
    self.speaker = speaker
    self.microphone = microphone
    self.account = account
    self.playHaptic = playHaptic
    let updates = speaker.updates
    speakerTask = Task { [weak self] in
      for await update in updates {
        self?.handle(update)
      }
    }
  }

  isolated deinit {
    speakerTask?.cancel()
  }

  // MARK: - Methods
  /// The guide opened (from Explore, or a place page with `place`): starts listening right away.
  func open(place: VoicePlaceContext?) {
    if place != self.place { conversationId = nil }
    self.place = place
    isOpen = true
    heard = ""
    reply = ""
    listen(followUp: false)
  }

  /// The guide closed: everything stops and the next opening starts a new conversation.
  func close() {
    isOpen = false
    stopEverything()
    phase = .idle
    isFollowUp = false
    emotion = .idle
    conversationId = nil
  }

  func oryxTapped() {
    switch phase {
    case .idle, .problem:
      listen(followUp: false)
    case .listening:
      // Done talking: send now instead of waiting for the pause.
      recorder.finishNow()
    case .transcribing, .thinking:
      break
    case .speaking:
      // Interrupt and take a new question.
      stopEverything()
      listen(followUp: false)
    case .needsPhone:
      account.requestSignIn()
    }
  }

  /// The watch's account changed while the guide was showing "Open Dalil on your iPhone".
  func accountChanged() {
    guard isOpen, phase == .needsPhone, account.isSignedIn else { return }
    playHaptic(.success)
    listen(followUp: false)
  }

  #if DEBUG
  /// `DALIL_DEMO_VOICE`: answers `question` as if it had been heard.
  func demoAsk(_ question: String) {
    isOpen = true
    stopEverything()
    heard = question
    ask(question)
  }

  /// `DALIL_DEMO_AUDIO`: a recorded question instead of the microphone (transcription included).
  func demoListen(to audio: Data) {
    isOpen = true
    stopEverything()
    heard = ""
    reply = ""
    transcribe(audio)
  }
  #endif

  // MARK: - Listening
  private func listen(followUp: Bool) {
    stopEverything()
    guard account.isSignedIn else {
      phase = .needsPhone
      emotion = .idle
      account.requestSignIn()
      return
    }
    switch microphone.status {
    case .denied:
      showProblem(Self.message(for: VoiceAgentError.microphoneDenied))
      return
    case .undetermined:
      Task { [weak self] in
        guard let self else { return }
        let granted = await microphone.request()
        guard isOpen else { return }
        if granted {
          listen(followUp: followUp)
        } else {
          showProblem(Self.message(for: VoiceAgentError.microphoneDenied))
        }
      }
      return
    case .granted:
      break
    }

    isFollowUp = followUp
    phase = .listening
    emotion = .listening
    level = 0
    let events = recorder.record(timing: followUp ? .followUp : .question)
    recordTask = Task { [weak self] in
      do {
        for try await event in events {
          self?.handle(event)
        }
      } catch {
        guard let self, !Task.isCancelled else { return }
        fail(error)
      }
    }
  }

  private func handle(_ event: SpeechRecorderEvent) {
    guard phase == .listening else { return }
    switch event {
    case .ready:
      if !isFollowUp { playHaptic(.start) }
    case .level(let value):
      level = value
    case .speechStarted:
      // A follow-up replaces the last question and answer on screen.
      if isFollowUp {
        heard = ""
        reply = ""
      }
    case .finished(let audio):
      recordTask = nil
      level = 0
      playHaptic(.click)
      transcribe(audio)
    case .noSpeech:
      recordTask = nil
      level = 0
      if isFollowUp {
        rest()
      } else {
        showProblem(String(localized: "I didn't hear anything. Tap me and ask again."))
      }
    }
  }

  // MARK: - Answering
  private func transcribe(_ audio: Data) {
    phase = .transcribing
    emotion = .thinking
    let request = TranscriptionRequest(audio: audio, language: ContentLanguage.current.rawValue)
    transcribeTask = Task { [weak self] in
      guard let self else { return }
      do {
        let text = try await recognition.transcribe(request)
        guard !Task.isCancelled else { return }
        transcribeTask = nil
        heard = text
        ask(text)
      } catch {
        guard !Task.isCancelled else { return }
        transcribeTask = nil
        fail(error)
      }
    }
  }

  private func ask(_ question: String) {
    phase = .thinking
    reply = ""
    speaker.start(language: Self.language(of: question))
    let request = AIChatRequest(message: question, conversationId: conversationId, placeId: place?.id,
                                language: ContentLanguage.current.rawValue)
    let events = chatService.send(request)
    chatTask = Task { [weak self] in
      do {
        for try await event in events {
          guard let self else { return }
          switch event {
          case .started(let id):
            conversationId = id
          case .text(let text):
            reply += text
            speaker.append(text)
            if phase == .thinking {
              phase = .speaking
              emotion = .happy
            }
          case .action:
            break // the watch doesn't ask for actions
          case .finished(let mood):
            emotion = mood
            speaker.finish()
          }
        }
      } catch {
        guard let self, !Task.isCancelled else { return }
        speaker.stop()
        fail(error)
      }
    }
  }

  private func handle(_ update: VoiceSpeakerUpdate) {
    switch update {
    case .talking(let talking):
      isTalking = talking
    case .finished:
      // The whole answer was heard: a short window for a follow-up.
      guard isOpen, phase == .speaking || phase == .thinking else { return }
      chatTask = nil
      listen(followUp: true)
    }
  }

  // MARK: - Private Methods
  private func rest() {
    phase = .idle
    isFollowUp = false
    emotion = .idle
  }

  private func fail(_ error: Error) {
    stopEverything()
    if error as? DataError == .unauthorized {
      phase = .needsPhone
      emotion = .idle
      Task { await account.sessionExpired() }
      return
    }
    showProblem(Self.message(for: error))
  }

  private func showProblem(_ message: String) {
    phase = .problem(message)
    emotion = .sad
    isFollowUp = false
    level = 0
    playHaptic(.failure)
  }

  private func stopEverything() {
    recordTask?.cancel()
    recordTask = nil
    transcribeTask?.cancel()
    transcribeTask = nil
    chatTask?.cancel()
    chatTask = nil
    speaker.stop()
    level = 0
    isTalking = false
  }

  /// Arabic letters in the question mean an Arabic answer; Latin letters an English one.
  private static func language(of text: String) -> ContentLanguage {
    if text.unicodeScalars.contains(where: { (0x0600...0x06FF).contains($0.value) }) { return .arabic }
    if text.unicodeScalars.contains(where: { CharacterSet.letters.contains($0) && $0.isASCII }) { return .english }
    return .current
  }

  static func message(for error: Error) -> String {
    switch error as? VoiceAgentError {
    case .microphoneDenied:
      return String(localized: "Allow the microphone in Settings so I can hear you.")
    case .audioUnavailable, .languageUnavailable, .speechRecognitionDenied:
      return String(localized: "I can't use the microphone right now. Try again in a moment.")
    case nil:
      break
    }
    switch error as? DataError {
    case .network:
      return String(localized: "I can't reach the internet right now. Check your connection and try again.")
    case .validation(let reason):
      return reason
    default:
      return String(localized: "Sorry, I couldn't answer that right now. Please try again in a moment.")
    }
  }
}
