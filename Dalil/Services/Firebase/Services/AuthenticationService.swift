//
//  AuthenticationService.swift
//  Heritage Explorer
//
//  Handles all authentication operations
//

import Foundation
import Firebase
import FirebaseAuth
import GoogleSignIn

class AuthenticationService: AuthenticationServiceProtocol {
    
    private let auth: Auth
    private let userRepository: UserRepositoryProtocol
    
    init(auth: Auth, userRepository: UserRepositoryProtocol) {
        self.auth = auth
        self.userRepository = userRepository
    }
    
    // MARK: - Google Sign In
    
    func signInWithGoogle() async throws -> User {
        // Get the client ID from Firebase
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw AuthError.invalidConfiguration
        }
        
        // Configure Google Sign-In
        let config = GIDConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.configuration = config
        
        // Get the root view controller
        guard let windowScene = await UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let rootViewController = await windowScene.windows.first?.rootViewController else {
            throw AuthError.noRootViewController
        }
        
        // Perform Google Sign-In
        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootViewController)
        let googleUser = result.user
        
        guard let idToken = googleUser.idToken?.tokenString else {
            throw AuthError.invalidToken
        }
        
        let accessToken = googleUser.accessToken.tokenString
        
        // Create Firebase credential
        let credential = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: accessToken)
        
        // Sign in to Firebase
        let authResult = try await auth.signIn(with: credential)
        
        // Check if user exists in Firestore
        let userId = authResult.user.uid
        
        do {
            // Try to fetch existing user
            let existingUser = try await userRepository.get(id: userId)
            return existingUser
        } catch {
            // Create new user if doesn't exist
            let newUser = User(
                id: userId,
                email: authResult.user.email ?? "",
                userType: .traveler,
                displayName: authResult.user.displayName ?? "Explorer",
                bio: "",
                avatarURL: authResult.user.photoURL?.absoluteString,
                stats: UserStats(
                    level: 1,
                    currentXP: 0,
                    currentTitle: "Beginner Explorer",
                    stampsCollected: 0,
                    placesVisited: 0
                ),
                settings: UserSettings(
                    notificationsEnabled: true,
                    emailNotifications: true,
                    pushNotifications: true,
                    locationSharing: true,
                    language: "en",
                    theme: "dark"
                ),
                createdAt: Date(),
                updatedAt: Date(),
                achievementsIDs: [],
                likedPostIDs: []
            )
            
            try await userRepository.create(newUser)
            return newUser
        }
    }
    
    // MARK: - Email/Password Sign In
    
    func signInWithEmail(email: String, password: String) async throws -> User {
        let authResult = try await auth.signIn(withEmail: email, password: password)
        let user = try await userRepository.get(id: authResult.user.uid)
        return user
    }
    
    // MARK: - Email/Password Sign Up
    
    func signUpWithEmail(email: String, password: String, displayName: String, userType: User.UserType) async throws -> User {
        let authResult = try await auth.createUser(withEmail: email, password: password)
        
        let newUser = User(
            id: authResult.user.uid,
            email: email,
            userType: userType,
            displayName: displayName,
            bio: "",
            avatarURL: nil,
            stats: UserStats(
                level: 1,
                currentXP: 0,
                currentTitle: "Beginner Explorer",
                stampsCollected: 0,
                placesVisited: 0
            ),
            settings: UserSettings(
                notificationsEnabled: true,
                emailNotifications: true,
                pushNotifications: true,
                locationSharing: true,
                language: "en",
                theme: "dark"
            ),
            createdAt: Date(),
            updatedAt: Date(),
            achievementsIDs: [],
            likedPostIDs: []
        )
        
        try await userRepository.create(newUser)
        return newUser
    }
    
    // MARK: - Sign Out
    
    func signOut() throws {
        try auth.signOut()
        GIDSignIn.sharedInstance.signOut()
    }
    
    // MARK: - Current User
    
    func getCurrentUser() -> FirebaseAuth.User? {
        return auth.currentUser
    }
    
    // MARK: - Auth State Listener
    
    func listenToAuthState(completion: @escaping (FirebaseAuth.User?) -> Void) {
        auth.addStateDidChangeListener { _, user in
            completion(user)
        }
    }
}

// MARK: - Auth Errors

enum AuthError: LocalizedError {
    case invalidConfiguration
    case noRootViewController
    case invalidToken
    case userNotFound
    case weakPassword
    case emailAlreadyInUse
    case invalidEmail
    
    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            return "Firebase configuration is invalid"
        case .noRootViewController:
            return "Could not find root view controller"
        case .invalidToken:
            return "Invalid authentication token"
        case .userNotFound:
            return "User not found"
        case .weakPassword:
            return "Password is too weak"
        case .emailAlreadyInUse:
            return "Email is already in use"
        case .invalidEmail:
            return "Email is invalid"
        }
    }
}