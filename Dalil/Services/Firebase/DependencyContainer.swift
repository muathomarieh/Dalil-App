//
//  DependencyContainer.swift
//  Heritage Explorer
//
//  Centralized dependency injection container
//

import Foundation
import Firebase
import FirebaseAuth
import FirebaseFirestore

class DependencyContainer: ObservableObject {
    
    // MARK: - Singleton
    static let shared = DependencyContainer()
    
    // MARK: - Services
    let authService: AuthenticationServiceProtocol
    let userService: UserServiceProtocol
    let placeService: PlaceServiceProtocol
    let postService: PostServiceProtocol
    let achievementService: AchievementServiceProtocol
    let storageService: StorageServiceProtocol
    
    // MARK: - Repositories
    let userRepository: UserRepositoryProtocol
    let placeRepository: PlaceRepositoryProtocol
    let postRepository: PostRepositoryProtocol
    let achievementRepository: AchievementRepositoryProtocol
    
    // MARK: - Initialization
    private init() {
        // Initialize Firebase
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
        
        let db = Firestore.firestore()
        let auth = Auth.auth()
        
        // Initialize Repositories
        self.userRepository = UserRepository(database: db)
        self.placeRepository = PlaceRepository(database: db)
        self.postRepository = PostRepository(database: db)
        self.achievementRepository = AchievementRepository(database: db)
        
        // Initialize Services
        self.authService = AuthenticationService(auth: auth, userRepository: userRepository)
        self.userService = UserService(repository: userRepository)
        self.placeService = PlaceService(repository: placeRepository)
        self.postService = PostService(repository: postRepository)
        self.achievementService = AchievementService(repository: achievementRepository)
        self.storageService = StorageService()
    }
    
    // MARK: - Factory Methods for ViewModels
    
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
    
    func makeProfileViewModel() -> ProfileViewModel {
        ProfileViewModel(
            userService: userService,
            achievementService: achievementService,
            storageService: storageService
        )
    }
    
    func makePlaceDetailViewModel(placeId: String) -> PlaceDetailViewModel {
        PlaceDetailViewModel(
            placeId: placeId,
            placeService: placeService,
            userService: userService
        )
    }
    
    func makeCommunityViewModel() -> CommunityViewModel {
        CommunityViewModel(
            postService: postService,
            userService: userService
        )
    }
    
    func makeCreatePostViewModel() -> CreatePostViewModel {
        CreatePostViewModel(
            postService: postService,
            userService: userService,
            storageService: storageService
        )
    }
}