//
//  AuthFakes.swift
//  DalilTests
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase
import Synchronization
@testable import Dalil

/// Scriptable `AuthRepositoryProtocol` for `RemoteAuthService` tests.
@MainActor
final class FakeAuthRepository: AuthRepositoryProtocol {

  struct Federated: Equatable {
    let provider: IdentityProvider
    let idToken: String
    let accessToken: String?
    let nonce: String?
  }

  var hasStoredSession: Bool
  var signInError: (any Error)?
  var signUpStartsSession = true
  var chooseTypeError: (any Error)?
  private(set) var signOuts = 0
  private(set) var chosenTypes: [UserType] = []
  private(set) var federated: [Federated] = []
  private(set) var resetRequests: [(email: String, redirectTo: URL)] = []
  private(set) var resetLinks: [URL] = []
  private(set) var newPasswords: [String] = []
  private let ended = AsyncStream<Void>.makeStream()

  init(hasStoredSession: Bool = false) {
    self.hasStoredSession = hasStoredSession
  }

  func sessionEnded() -> AsyncStream<Void> { ended.stream }

  func endSessionFromBackend() {
    hasStoredSession = false
    ended.continuation.yield()
  }

  func signIn(email: String, password: String) async throws {
    if let signInError { throw signInError }
    hasStoredSession = true
  }

  func signUp(email: String, password: String, displayName: String, userType: UserType) async throws -> Bool {
    hasStoredSession = signUpStartsSession
    return signUpStartsSession
  }

  func signIn(with provider: IdentityProvider, idToken: String, accessToken: String?, nonce: String?) async throws {
    federated.append(Federated(provider: provider, idToken: idToken, accessToken: accessToken, nonce: nonce))
    hasStoredSession = true
  }

  func sendPasswordReset(email: String, redirectTo: URL) async throws {
    resetRequests.append((email, redirectTo))
  }

  func signIn(fromPasswordResetLink url: URL) async throws {
    if let signInError { throw signInError }
    resetLinks.append(url)
    hasStoredSession = true
  }

  func updatePassword(_ password: String) async throws {
    newPasswords.append(password)
  }

  func chooseUserType(_ userType: UserType) async throws {
    if let chooseTypeError { throw chooseTypeError }
    chosenTypes.append(userType)
  }

  func signOut() async {
    signOuts += 1
    hasStoredSession = false
  }
}

/// `UserRepositoryProtocol` whose `me()` is scripted per test.
@MainActor
final class StubUserRepository: UserRepositoryProtocol {

  private let meResult: @Sendable () throws -> UserModel
  private(set) var updates: [UserProfileUpdate] = []
  private(set) var deletions = 0

  init(meResult: @escaping @Sendable () throws -> UserModel = { SampleData.traveler }) {
    self.meResult = meResult
  }

  func me() async throws -> UserModel { try meResult() }

  func updateMe(_ update: UserProfileUpdate) async throws -> UserModel {
    updates.append(update)
    return try meResult()
  }

  func deleteMe() async throws { deletions += 1 }

  func summary(id: String) async throws -> UserSummary { SampleData.traveler.summary }
  func profile(id: String) async throws -> PublicProfile { throw DataError.notFound }
}

/// Session storage for `SupabaseClient`s in tests (never the Keychain).
final class InMemoryAuthStorage: AuthLocalStorage {
  private let values = Mutex<[String: Data]>([:])
  func store(key: String, value: Data) throws { values.withLock { $0[key] = value } }
  func retrieve(key: String) throws -> Data? { values.withLock { $0[key] } }
  func remove(key: String) throws { _ = values.withLock { $0.removeValue(forKey: key) } }
}
