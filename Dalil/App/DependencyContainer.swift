//
//  DependencyContainer.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation

@Observable
class DependencyContainer {
  
  // MARK: - Singleton
  static let shared = DependencyContainer()
  
  // MARK: - Services
  let authService: AuthenticationServiceProtocol
  let userService: UserServiceProtocol
  let placeService: PlaceServiceProtocol
  let postService: PostServiceProtocol
  let achievementService: AchievementServiceProtocol
  let arExperienceService: ARExperienceServiceProtocol
  let arModelLoader: ARModelLoaderProtocol
  let arCapabilities: ARCapabilityProviding
  let storageService: StorageServiceProtocol
  
  // MARK: - Repositories
  let userRepository: UserRepositoryProtocol
  let placeRepository: PlaceRepositoryProtocol
  let postRepository: PostRepositoryProtocol
  let achievementRepository: AchievementRepositoryProtocol
  let arExperienceRepository: ARExperienceRepositoryProtocol
  
  // MARK: - Init
  private init() {
    
    // TODO: - Replace in-memory implementations with Supabase
    /// Initialize Repositories
    self.userRepository = InMemoryUserRepository()
    self.placeRepository = InMemoryPlaceRepository(places: SampleData.places)
    self.postRepository = InMemoryPostRepository()
    self.achievementRepository = InMemoryAchievementRepository()
    self.arExperienceRepository = InMemoryARExperienceRepository(experiences: SampleData.arExperiences)
    
    /// Initialize Services
    self.authService = InMemoryAuthenticationService(userRepository: userRepository)
    self.userService = UserService(repository: userRepository)
    self.placeService = PlaceService(repository: placeRepository)
    self.postService = PostService(repository: postRepository)
    self.achievementService = AchievementService(repository: achievementRepository)
    self.storageService = InMemoryStorageService()
    self.arExperienceService = ARExperienceService(repository: arExperienceRepository)
    self.arModelLoader = ARModelLoader()
    self.arCapabilities = ARKitCapabilityProvider()
  }
  
  // MARK: - Factory Methods for ViewModels
  
  func makeAppViewModel() -> AppViewModel {
    AppViewModel(authService: authService, userService: userService, achievementService: achievementService, storageService: storageService)
  }
  func makeAuthViewModel() -> AuthViewModel {
    AuthViewModel(authService: authService, userService: userService)
  }
  
  func makeHomeViewModel() -> HomeViewModel {
    HomeViewModel(
      userService: userService,
      placeService: placeService,
      postService: postService
    )
  }
  
  func makeARExperienceViewModel(placeId: String) -> ARExperienceViewModel {
    ARExperienceViewModel(
      placeId: placeId,
      experienceService: arExperienceService,
      modelLoader: arModelLoader,
      capabilities: arCapabilities
    )
  }
  
  //  func makeProfileViewModel() -> ProfileViewModel {
  //    ProfileViewModel(
  //      userService: userService,
  //      achievementService: achievementService,
  //      storageService: storageService
  //    )
  //  }
  //  
  //  func makePlaceDetailViewModel(placeId: String) -> PlaceDetailViewModel {
  //    PlaceDetailViewModel(
  //      placeId: placeId,
  //      placeService: placeService,
  //      userService: userService
  //    )
  //  }
  //  
  //  func makeCommunityViewModel() -> CommunityViewModel {
  //    CommunityViewModel(
  //      postService: postService,
  //      userService: userService
  //    )
  //  }
  //  
  //  func makeCreatePostViewModel() -> CreatePostViewModel {
  //    CreatePostViewModel(
  //      postService: postService,
  //      userService: userService,
  //      storageService: storageService
  //    )
  //  }
}
