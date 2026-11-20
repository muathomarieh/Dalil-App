//
//  AppContainer.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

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
  let achievementService: AchievementServiceProtocol
  let arExperienceService: ARExperienceServiceProtocol
  let arModelLoader: ARModelLoaderProtocol
  let arCapabilities: ARCapabilityProviding
  let commerce: CommerceServices
  /// Wraps the Google SDK; the app forwards OAuth redirects to it from `.onOpenURL`.
  let googleSignIn: GoogleSignInProviding

  /// `true` when backed by our server, `false` for in-memory data.
  let isUsingAPI: Bool

  // MARK: - Init
  init(authService: AuthServiceProtocol,
       userService: UserServiceProtocol,
       placeService: PlaceServiceProtocol,
       postService: PostServiceProtocol,
       achievementService: AchievementServiceProtocol,
       arExperienceService: ARExperienceServiceProtocol,
       arModelLoader: ARModelLoaderProtocol,
       arCapabilities: ARCapabilityProviding,
       commerce: CommerceServices,
       googleSignIn: GoogleSignInProviding,
       isUsingAPI: Bool) {
    self.authService = authService
    self.userService = userService
    self.placeService = placeService
    self.postService = postService
    self.achievementService = achievementService
    self.arExperienceService = arExperienceService
    self.arModelLoader = arModelLoader
    self.arCapabilities = arCapabilities
    self.commerce = commerce
    self.googleSignIn = googleSignIn
    self.isUsingAPI = isUsingAPI
  }

  // MARK: - Factories

  /// Production wiring: API repositories when `config.apiBaseURL` is set, otherwise in-memory data
  /// so the app keeps running before the server is deployed.
  static func live(config: AppConfig) -> AppContainer {
    let googleSignIn = GoogleSignInClient(clientID: config.googleClientID)
    guard let baseURL = config.apiBaseURL else { return inMemory(googleSignIn: googleSignIn) }
    return api(
      baseURL: baseURL, tokenStore: KeychainTokenStore(), userCache: FileSessionUserCache(),
      appStore: StoreKitClient(), googleSignIn: googleSignIn
    )
  }

  /// Everything backed by our server at `baseURL` — `live()` with the Keychain, integration tests with
  /// an `InMemoryTokenStore`.
  static func api(
    baseURL: URL,
    tokenStore: any TokenStore,
    userCache: any SessionUserCache = InMemorySessionUserCache(),
    session: URLSession = .shared,
    appStore: AppStoreClientProtocol,
    googleSignIn: GoogleSignInProviding = UnavailableGoogleSignIn()
  ) -> AppContainer {
    let client = APIClient(baseURL: baseURL, tokenStore: tokenStore, session: session)
    let userRepository = APIUserRepository(client: client)
    let uploadRepository = APIUploadRepository(client: client)

    return AppContainer(
      authService: APIAuthService(client: client, tokenStore: tokenStore, userRepository: userRepository, userCache: userCache),
      userService: UserService(repository: userRepository, uploads: uploadRepository),
      placeService: PlaceService(repository: APIPlaceRepository(client: client)),
      postService: PostService(repository: APIPostRepository(client: client), uploads: uploadRepository),
      achievementService: AchievementService(repository: APIAchievementRepository(client: client)),
      arExperienceService: ARExperienceService(repository: APIARExperienceRepository(client: client)),
      arModelLoader: ARModelLoader(),
      arCapabilities: ARKitCapabilityProvider(),
      commerce: .api(client: client, uploads: uploadRepository, appStore: appStore),
      googleSignIn: googleSignIn,
      isUsingAPI: true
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
    googleSignIn: GoogleSignInProviding = UnavailableGoogleSignIn()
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
      achievementService: AchievementService(repository: InMemoryAchievementRepository(store: store)),
      arExperienceService: ARExperienceService(repository: InMemoryARExperienceRepository(store: store)),
      arModelLoader: ARModelLoader(),
      arCapabilities: ARKitCapabilityProvider(),
      commerce: .inMemory(store: commerceStore, uploads: uploadRepository, appStore: appStore ?? PreviewAppStoreClient()),
      googleSignIn: googleSignIn,
      isUsingAPI: false
    )
  }

  /// In-memory with the sample traveler signed in — for `#Preview`s. Never touches the network.
  static func preview() -> AppContainer {
    inMemory(store: SampleData.makeStore(signedIn: true))
  }

  // MARK: - ViewModel Factories

  func makeAppViewModel() -> AppViewModel {
    let viewModel = AppViewModel(authService: authService, userService: userService, achievementService: achievementService)
    #if DEBUG
    if StoreDemoLaunch.opensStore { viewModel.selectedTap = .store }
    if let tab = StoreDemoLaunch.tab { viewModel.selectedTap = tab }
    #endif
    return viewModel
  }

  func makeAuthViewModel(selectedUserType: UserType? = nil) -> AuthViewModel {
    AuthViewModel(authService: authService, googleSignIn: googleSignIn, selectedUserType: selectedUserType)
  }

  func makeHomeViewModel() -> HomeViewModel {
    HomeViewModel(placeService: placeService, postService: postService)
  }

  func makeDetailsViewModel(placeId: String) -> DetailsViewModel {
    DetailsViewModel(placeId: placeId, placeService: placeService)
  }

  func makeCommunityViewModel() -> CommunityViewModel {
    CommunityViewModel(postService: postService)
  }

  func makeAddPostViewModel() -> AddPostViewModel {
    AddPostViewModel(postService: postService)
  }

  func makeProfileViewModel() -> ProfileViewModel {
    ProfileViewModel(achievementService: achievementService)
  }

  func makeAIChatViewModel() -> AIChatViewModel {
    AIChatViewModel()
  }

  func makeARExperienceViewModel(placeId: String) -> ARExperienceViewModel {
    ARExperienceViewModel(
      placeId: placeId,
      experienceService: arExperienceService,
      modelLoader: arModelLoader,
      capabilities: arCapabilities
    )
  }
}
