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
    self.isUsingAPI = isUsingAPI
  }

  // MARK: - Factories

  /// Production wiring: API repositories when `config.apiBaseURL` is set, otherwise in-memory data
  /// so the app keeps running before the server is deployed.
  static func live(config: AppConfig) -> AppContainer {
    guard let baseURL = config.apiBaseURL else { return inMemory() }

    let tokenStore = KeychainTokenStore()
    let client = APIClient(baseURL: baseURL, tokenStore: tokenStore)
    let userRepository = APIUserRepository(client: client)
    let uploadRepository = APIUploadRepository(client: client)

    return AppContainer(
      authService: APIAuthService(client: client, tokenStore: tokenStore, userRepository: userRepository),
      userService: UserService(repository: userRepository, uploads: uploadRepository),
      placeService: PlaceService(repository: APIPlaceRepository(client: client)),
      postService: PostService(repository: APIPostRepository(client: client), uploads: uploadRepository),
      achievementService: AchievementService(repository: APIAchievementRepository(client: client)),
      arExperienceService: ARExperienceService(repository: APIARExperienceRepository(client: client)),
      arModelLoader: ARModelLoader(),
      arCapabilities: ARKitCapabilityProvider(),
      commerce: .api(client: client, uploads: uploadRepository, appStore: StoreKitClient()),
      isUsingAPI: true
    )
  }

  /// Everything in memory over sample content, signed out.
  static func inMemory() -> AppContainer {
    let store = SampleData.makeStore(signedIn: false)
    #if DEBUG
    StoreDemoLaunch.signInIfRequested(store: store)
    #endif
    return inMemory(store: store, appStore: StoreKitClient())
  }

  /// Everything in memory over one shared `store`. `appStore` defaults to the simulated App Store (`PreviewAppStoreClient`).
  static func inMemory(store: InMemoryStore, appStore: AppStoreClientProtocol? = nil) -> AppContainer {
    let userRepository = InMemoryUserRepository(store: store)
    let uploadRepository = InMemoryUploadRepository()
    let commerceStore = CommerceSampleData.makeStore(base: store)
    #if DEBUG
    StoreDemoLaunch.seedCartIfRequested(commerceStore)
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
    #endif
    return viewModel
  }

  func makeAuthViewModel(selectedUserType: UserType? = nil) -> AuthViewModel {
    AuthViewModel(authService: authService, selectedUserType: selectedUserType)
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
