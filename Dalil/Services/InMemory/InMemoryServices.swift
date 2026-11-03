//
//  InMemoryServices.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import Foundation

// TEMPORARY: local auth and storage used until Supabase Auth / Storage are wired in.

// MARK: - Authentication Service
final class InMemoryAuthenticationService: AuthenticationServiceProtocol {

  // MARK: - Private Properties
  private let userRepository: UserRepositoryProtocol
  private var credentials: [String: (userId: String, password: String)] = [:]
  private var currentUser: AuthUser? {
    didSet { listeners.forEach { $0(currentUser) } }
  }
  private var listeners: [(AuthUser?) -> Void] = []

  init(userRepository: UserRepositoryProtocol) {
    self.userRepository = userRepository
  }

  // MARK: - Google Sign In
  func signInWithGoogle() async throws -> UserModel {
    throw AuthError.notAvailable
  }

  // MARK: - Email/Password Sign In
  func signInWithEmail(email: String, password: String) async throws -> UserModel {
    guard let entry = credentials[email.lowercased()], entry.password == password else {
      throw AuthError.invalidCredentials
    }
    let user = try await userRepository.get(id: entry.userId)
    currentUser = AuthUser(id: entry.userId, email: email)
    return user
  }

  // MARK: - Email/Password Sign Up
  func signUpWithEmail(email: String, password: String, displayName: String, userType: UserType) async throws -> UserModel {
    guard credentials[email.lowercased()] == nil else { throw AuthError.emailAlreadyInUse }

    let userId = UUID().uuidString
    let newUser = UserModel(
      id: userId,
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
        isDarkTheme: true
      ),
      createdAt: Date(),
      updatedAt: Date(),
      achievementsIDs: [],
      likedPostIDs: []
    )

    try await userRepository.create(newUser)
    credentials[email.lowercased()] = (userId, password)
    currentUser = AuthUser(id: userId, email: email)
    return newUser
  }

  // MARK: - Sign Out
  func signOut() throws {
    currentUser = nil
  }

  // MARK: - Current User
  func getCurrentUser() -> AuthUser? {
    currentUser
  }

  // MARK: - Auth State Listener
  func listenToAuthState(completion: @escaping (AuthUser?) -> Void) {
    listeners.append(completion)
    completion(currentUser)
  }
}

// MARK: - Storage Service
final class InMemoryStorageService: StorageServiceProtocol {

  func uploadImage(_ imageData: Data, path: String) async throws -> String {
    let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent(path)
    try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try imageData.write(to: fileURL)
    return fileURL.absoluteString
  }

  func uploadImages(_ imageDatas: [Data], basePath: String) async throws -> [String] {
    var urls: [String] = []
    for (index, imageData) in imageDatas.enumerated() {
      let path = "\(basePath)/image_\(index)_\(UUID().uuidString).jpg"
      urls.append(try await uploadImage(imageData, path: path))
    }
    return urls
  }

  func deleteImage(url: String) async throws {
    guard let fileURL = URL(string: url) else { return }
    try FileManager.default.removeItem(at: fileURL)
  }
}
