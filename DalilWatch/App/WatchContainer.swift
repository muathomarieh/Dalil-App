//
//  WatchContainer.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation
import Supabase

/// Composition root of the watch app: the iPhone app's place, AI chat and voice code (shared
/// files) on their own `SupabaseClient`, plus server transcription instead of on-device listening.
@MainActor
@Observable
final class WatchContainer {

  // MARK: - Services
  let placeService: PlaceServiceProtocol
  let aiChatService: AIChatServiceProtocol
  let speechRepository: SpeechSynthesisRepositoryProtocol
  let speechRecognition: SpeechRecognitionServiceProtocol
  let account: WatchAccount
  /// `true` when backed by Supabase, `false` for in-memory sample data.
  let isUsingAPI: Bool

  // MARK: - Init
  init(placeService: PlaceServiceProtocol,
       aiChatService: AIChatServiceProtocol,
       speechRepository: SpeechSynthesisRepositoryProtocol,
       speechRecognition: SpeechRecognitionServiceProtocol,
       account: WatchAccount,
       isUsingAPI: Bool) {
    self.placeService = placeService
    self.aiChatService = aiChatService
    self.speechRepository = speechRepository
    self.speechRecognition = speechRecognition
    self.account = account
    self.isUsingAPI = isUsingAPI
  }

  // MARK: - Factories

  /// Supabase when the build has a backend (same xcconfig as the iPhone app), otherwise sample data.
  static func live(config: AppConfig) -> WatchContainer {
    guard let backend = config.supabase else { return inMemory() }
    let client = SupabaseClientFactory.make(backend)
    let media = StorageMedia(projectURL: backend.url)
    return WatchContainer(
      placeService: PlaceService(repository: SupabasePlaceRepository(client: client, media: media)),
      aiChatService: AIChatService(repository: SupabaseAIChatRepository(client: client, projectURL: backend.url)),
      speechRepository: SupabaseSpeechRepository(client: client, projectURL: backend.url),
      speechRecognition: SpeechRecognitionService(repository: SupabaseTranscriptionRepository(client: client)),
      account: WatchAccount(repository: SupabaseWatchSessionRepository(client: client), phone: PhoneConnection()),
      isUsingAPI: true
    )
  }

  /// Sample places, the sample guide and a transcriber that always hears a sample question.
  /// Speech uses the on-device voice. For previews and builds without a backend.
  static func inMemory() -> WatchContainer {
    let store = SampleData.makeStore(signedIn: true)
    return WatchContainer(
      placeService: PlaceService(repository: InMemoryPlaceRepository(store: store)),
      aiChatService: AIChatService(repository: InMemoryAIChatRepository(store: store)),
      speechRepository: InMemorySpeechRepository(),
      speechRecognition: SpeechRecognitionService(repository: InMemoryTranscriptionRepository()),
      account: WatchAccount(repository: InMemoryWatchSessionRepository(), phone: nil),
      isUsingAPI: false
    )
  }

  // MARK: - ViewModel Factories

  func makeExploreViewModel() -> WatchExploreViewModel {
    WatchExploreViewModel(placeService: placeService)
  }

  /// One per app: it owns the microphone and the speaker.
  func makeVoiceViewModel() -> WatchVoiceViewModel {
    let engine = VoiceAudioEngine()
    return WatchVoiceViewModel(
      chatService: aiChatService,
      recognition: speechRecognition,
      recorder: SpeechRecorder(engine: engine),
      speaker: VoiceSpeaker(repository: speechRepository, engine: engine),
      microphone: SystemMicrophonePermission(),
      account: account
    )
  }
}
