//
//  AppContainer.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Supabase

/// Composition root: builds every dependency once and hands out ViewModels.
/// `live(config:)` / `inMemory()` / `preview()` are factories, not singletons — nothing here is global.
@MainActor
@Observable
final class AppContainer {

  // MARK: - Services
  let authService: AuthServiceProtocol
  let userService: UserServiceProtocol
  let placeService: PlaceServiceProtocol
  let postService: PostServiceProtocol
  let postCommentService: PostCommentServiceProtocol
  let achievementService: AchievementServiceProtocol
  let bugReportService: BugReportServiceProtocol
  let aiChatService: AIChatServiceProtocol
  /// The oryx's voice (`ai-voice`); the in-memory one makes the speaker use the on-device voice.
  let speechRepository: SpeechSynthesisRepositoryProtocol
  /// Turns spoken questions into text (`ai-transcribe`); without it the phone's own recognizer does.
  let speechRecognition: SpeechRecognitionServiceProtocol?
  let photoChallengeService: PhotoChallengeServiceProtocol
  let reviewService: ReviewServiceProtocol
  let arExperienceService: ARExperienceServiceProtocol
  let arModelLoader: ARModelLoaderProtocol
  let arCapabilities: ARCapabilityProviding
  /// A new player per place screen (each stops its own narration when the screen goes away).
  let makeNarrationPlayer: @MainActor () -> NarrationPlayerProtocol
  /// On-device Core ML; the same in every configuration (no backend involved).
  let landmarkRecognition: LandmarkRecognitionServiceProtocol
  let commerce: CommerceServices
  /// Wraps the Google SDK; the app forwards OAuth redirects to it from `.onOpenURL`.
  let googleSignIn: GoogleSignInProviding
  /// Signs the Apple Watch app in as the phone's user (WatchConnectivity + `watch-session`).
  let watchLink: WatchLinkServiceProtocol
  /// Location and nearby hospitals for the Emergency screen (on the device, whatever the backend).
  let emergencyService: EmergencyServiceProtocol
  /// The Home Screen widgets' copy of the places.
  let widgetSnapshots: WidgetSnapshotServiceProtocol

  /// `true` when backed by Supabase, `false` for in-memory data.
  let isUsingAPI: Bool

  // MARK: - Init
  init(authService: AuthServiceProtocol,
       userService: UserServiceProtocol,
       placeService: PlaceServiceProtocol,
       postService: PostServiceProtocol,
       postCommentService: PostCommentServiceProtocol,
       achievementService: AchievementServiceProtocol,
       bugReportService: BugReportServiceProtocol,
       aiChatService: AIChatServiceProtocol,
       photoChallengeService: PhotoChallengeServiceProtocol,
       reviewService: ReviewServiceProtocol,
       arExperienceService: ARExperienceServiceProtocol,
       arModelLoader: ARModelLoaderProtocol,
       arCapabilities: ARCapabilityProviding,
       makeNarrationPlayer: @escaping @MainActor () -> NarrationPlayerProtocol = { AVNarrationPlayer() },
       speechRepository: SpeechSynthesisRepositoryProtocol = InMemorySpeechRepository(),
       speechRecognition: SpeechRecognitionServiceProtocol? = nil,
       commerce: CommerceServices,
       googleSignIn: GoogleSignInProviding,
       isUsingAPI: Bool,
       landmarkRecognition: LandmarkRecognitionServiceProtocol = CoreMLLandmarkRecognitionService(),
       watchLink: WatchLinkServiceProtocol? = nil,
       emergencyService: EmergencyServiceProtocol = DeviceEmergencyService()) {
    self.authService = authService
    self.userService = userService
    self.placeService = placeService
    self.postService = postService
    self.postCommentService = postCommentService
    self.achievementService = achievementService
    self.bugReportService = bugReportService
    self.aiChatService = aiChatService
    self.photoChallengeService = photoChallengeService
    self.reviewService = reviewService
    self.arExperienceService = arExperienceService
    self.arModelLoader = arModelLoader
    self.arCapabilities = arCapabilities
    self.makeNarrationPlayer = makeNarrationPlayer
    self.speechRepository = speechRepository
    self.speechRecognition = speechRecognition
    self.landmarkRecognition = landmarkRecognition
    self.commerce = commerce
    self.googleSignIn = googleSignIn
    self.isUsingAPI = isUsingAPI
    self.watchLink = watchLink ?? WatchConnectivityBridge(repository: InMemoryWatchLinkRepository())
    self.emergencyService = emergencyService
    self.widgetSnapshots = WidgetSnapshotService(placeService: placeService)
  }

  // MARK: - Factories

  /// Production wiring: Supabase repositories when `config.supabase` is set, otherwise in-memory data
  /// so the app keeps running before the backend is configured.
  static func live(config: AppConfig) -> AppContainer {
    let googleSignIn = GoogleSignInClient(clientID: config.googleClientID)
    guard let backend = config.supabase else { return inMemory(googleSignIn: googleSignIn) }
    return supabase(
      client: SupabaseClientFactory.make(backend), projectURL: backend.url,
      userCache: FileSessionUserCache(), appStore: StoreKitClient(), googleSignIn: googleSignIn
    )
  }

  /// Everything backed by one `SupabaseClient` — `live()` with the Keychain session, integration
  /// tests with an in-memory one.
  static func supabase(
    client: SupabaseClient,
    projectURL: URL,
    userCache: any SessionUserCache = InMemorySessionUserCache(),
    appStore: AppStoreClientProtocol,
    googleSignIn: GoogleSignInProviding = UnavailableGoogleSignIn()
  ) -> AppContainer {
    let media = StorageMedia(projectURL: projectURL)
    let userRepository = SupabaseUserRepository(client: client, media: media)
    let uploadRepository = SupabaseUploadRepository(client: client)

    return AppContainer(
      authService: RemoteAuthService(auth: SupabaseAuthRepository(client: client), userRepository: userRepository, userCache: userCache),
      userService: UserService(repository: userRepository, uploads: uploadRepository),
      placeService: PlaceService(repository: SupabasePlaceRepository(client: client, media: media)),
      postService: PostService(repository: SupabasePostRepository(client: client, media: media), uploads: uploadRepository),
      postCommentService: PostCommentService(repository: SupabasePostCommentRepository(client: client, media: media)),
      achievementService: AchievementService(repository: SupabaseAchievementRepository(client: client)),
      bugReportService: BugReportService(repository: SupabaseBugReportRepository(client: client)),
      aiChatService: AIChatService(repository: SupabaseAIChatRepository(client: client, projectURL: projectURL)),
      photoChallengeService: PhotoChallengeService(repository: SupabasePhotoChallengeRepository(client: client)),
      reviewService: ReviewService(repository: SupabaseReviewRepository(client: client, media: media)),
      arExperienceService: ARExperienceService(repository: SupabaseARExperienceRepository(client: client)),
      arModelLoader: ARModelLoader(),
      arCapabilities: ARKitCapabilityProvider(),
      speechRepository: SupabaseSpeechRepository(client: client, projectURL: projectURL),
      speechRecognition: SpeechRecognitionService(repository: SupabaseTranscriptionRepository(client: client)),
      commerce: .supabase(client: client, media: media, uploads: uploadRepository, appStore: appStore),
      googleSignIn: googleSignIn,
      isUsingAPI: true,
      watchLink: WatchConnectivityBridge(repository: SupabaseWatchLinkRepository(client: client))
    )
  }

  /// Everything in memory over sample content, with the sample traveler signed in so every screen
  /// shows dummy data until the server exists. Uses the simulated App Store so no Apple Account prompt appears.
  static func inMemory(googleSignIn: GoogleSignInProviding = UnavailableGoogleSignIn()) -> AppContainer {
    let store = SampleData.makeStore(signedIn: true)
    #if DEBUG
    StoreDemoLaunch.signInIfRequested(store: store)
    #endif
    return inMemory(store: store, appStore: PreviewAppStoreClient(), googleSignIn: googleSignIn)
  }

  /// Everything in memory over one shared `store`. `appStore` defaults to the simulated App Store (`PreviewAppStoreClient`).
  static func inMemory(
    store: InMemoryStore,
    appStore: AppStoreClientProtocol? = nil,
    googleSignIn: GoogleSignInProviding = UnavailableGoogleSignIn(),
    emergencyService: EmergencyServiceProtocol = DeviceEmergencyService()
  ) -> AppContainer {
    let userRepository = InMemoryUserRepository(store: store)
    let uploadRepository = InMemoryUploadRepository()
    let commerceStore = CommerceSampleData.makeStore(base: store)
    #if DEBUG
    StoreDemoLaunch.seedCartIfRequested(commerceStore)
    StoreDemoLaunch.applyThemeIfRequested(store: store)
    #endif

    return AppContainer(
      authService: InMemoryAuthService(store: store, credentials: [
        SampleData.traveler.email: SampleData.travelerPassword,
        CommerceSampleData.businessUser.email: CommerceSampleData.businessPassword
      ]),
      userService: UserService(repository: userRepository, uploads: uploadRepository),
      placeService: PlaceService(repository: InMemoryPlaceRepository(store: store)),
      postService: PostService(repository: InMemoryPostRepository(store: store), uploads: uploadRepository),
      postCommentService: PostCommentService(repository: InMemoryPostCommentRepository(store: store)),
      achievementService: AchievementService(repository: InMemoryAchievementRepository(store: store)),
      bugReportService: BugReportService(repository: InMemoryBugReportRepository(store: store)),
      aiChatService: AIChatService(repository: InMemoryAIChatRepository(store: store)),
      photoChallengeService: PhotoChallengeService(repository: InMemoryPhotoChallengeRepository(store: store)),
      reviewService: ReviewService(repository: InMemoryReviewRepository(store: store)),
      arExperienceService: ARExperienceService(repository: InMemoryARExperienceRepository(store: store)),
      arModelLoader: ARModelLoader(),
      arCapabilities: ARKitCapabilityProvider(),
      commerce: .inMemory(store: commerceStore, uploads: uploadRepository, appStore: appStore ?? PreviewAppStoreClient()),
      googleSignIn: googleSignIn,
      isUsingAPI: false,
      emergencyService: emergencyService
    )
  }

  /// In-memory with the sample traveler signed in — for `#Preview`s. Never touches the network.
  static func preview() -> AppContainer {
    inMemory(store: SampleData.makeStore(signedIn: true), emergencyService: PreviewEmergencyService())
  }

  // MARK: - ViewModel Factories

  func makeAppViewModel() -> AppViewModel {
    let viewModel = AppViewModel(
      authService: authService,
      userService: userService,
      achievementService: achievementService,
      onSessionEnded: { [commerce] in
        commerce.cart.reset()
        commerce.purchases.reset()
      }
    )
    #if DEBUG
    // The Store tab is switched off (MainScreen), so its demo routes don't open it.
    // if StoreDemoLaunch.opensStore { viewModel.selectedTap = .store }
    if let tab = StoreDemoLaunch.tab, tab != .store { viewModel.selectedTap = tab }
    #endif
    return viewModel
  }

  func makeEmergencyViewModel() -> EmergencyViewModel {
    EmergencyViewModel(service: emergencyService)
  }

  func makeUserProfileViewModel(userId: String) -> UserProfileViewModel {
    UserProfileViewModel(userId: userId, userService: userService, achievementService: achievementService, postService: postService)
  }

  func makeNewPasswordViewModel() -> NewPasswordViewModel {
    NewPasswordViewModel(authService: authService)
  }

  func makeAuthViewModel(selectedUserType: UserType? = nil) -> AuthViewModel {
    AuthViewModel(authService: authService, googleSignIn: googleSignIn, selectedUserType: selectedUserType)
  }

  func makeHomeViewModel() -> HomeViewModel {
    HomeViewModel(placeService: placeService, postService: postService)
  }

  func makeDetailsViewModel(placeId: String) -> DetailsViewModel {
    DetailsViewModel(placeId: placeId, placeService: placeService, reviewService: reviewService,
                     makeNarrationPlayer: makeNarrationPlayer)
  }

  func makeCommunityViewModel() -> CommunityViewModel {
    CommunityViewModel(postService: postService)
  }

  /// `currentUserId` decides which comments show a Delete option (the server enforces it).
  func makePostCommentsViewModel(post: Post, currentUserId: String?) -> PostCommentsViewModel {
    PostCommentsViewModel(post: post, currentUserId: currentUserId, commentService: postCommentService)
  }

  func makeBugReportViewModel() -> BugReportViewModel {
    BugReportViewModel(bugReportService: bugReportService, device: .current)
  }

  func makeAddPostViewModel() -> AddPostViewModel {
    AddPostViewModel(postService: postService, placeService: placeService)
  }

  func makeProfileViewModel() -> ProfileViewModel {
    ProfileViewModel(achievementService: achievementService)
  }

  /// `placeId` / `placeName`: the place the chat was opened from, so answers focus on it.
  func makeAIChatViewModel(placeId: String? = nil, placeName: String? = nil) -> AIChatViewModel {
    AIChatViewModel(chatService: aiChatService, placeId: placeId, placeName: placeName)
  }

  func makePhotoChallengeViewModel(place: Place) -> PhotoChallengeViewModel {
    PhotoChallengeViewModel(place: place, recognitionService: landmarkRecognition, challengeService: photoChallengeService)
  }

  func makeARExperienceViewModel(placeId: String) -> ARExperienceViewModel {
    ARExperienceViewModel(
      placeId: placeId,
      experienceService: arExperienceService,
      modelLoader: arModelLoader,
      capabilities: arCapabilities
    )
  }

  /// The floating voice guide: one per app, since it owns the microphone and the speaker.
  func makeVoiceAgentViewModel() -> VoiceAgentViewModel {
    let engine = VoiceAudioEngine()
    return VoiceAgentViewModel(
      chatService: aiChatService,
      listener: SpeechAnalyzerListener(engine: engine),
      speaker: VoiceSpeaker(repository: speechRepository, engine: engine),
      microphone: SystemMicrophonePermission(),
      recognition: speechRecognition
    )
  }
}
