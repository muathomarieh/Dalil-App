//
//  WatchAccount.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation

/// Who is signed in on the watch. The watch follows the iPhone: it asks the phone for a one-time
/// token when it has no session, signs out when the phone does, and switches when the phone's
/// account changes. Browsing places works signed out; the voice guide needs an account.
@MainActor
@Observable
final class WatchAccount {

  enum State: Equatable {
    case checking
    case signedOut
    case signedIn(userId: String)
  }

  // MARK: - Properties
  private(set) var state: State = .checking
  /// Why the phone couldn't sign the watch in (shown under "Open Dalil on your iPhone").
  private(set) var phoneMessage: String?

  var isSignedIn: Bool {
    if case .signedIn = state { true } else { false }
  }

  // MARK: - Dependencies
  private let repository: WatchSessionRepositoryProtocol
  private let phone: PhoneConnection?

  // MARK: - Private Properties
  private var listenTask: Task<Void, Never>?

  // MARK: - Init
  /// - Parameter phone: `nil` without a backend (nothing to sign in to).
  init(repository: WatchSessionRepositoryProtocol, phone: PhoneConnection?) {
    self.repository = repository
    self.phone = phone
  }

  // MARK: - Methods
  /// Restores the stored session and starts listening to the phone. Call once at launch.
  func start() async {
    guard listenTask == nil else { return }
    if let phone {
      listenTask = Task { [weak self] in
        for await message in phone.messages {
          await self?.handle(message)
        }
      }
      phone.activate()
    }
    let userId = await repository.currentUserId()
    state = userId.map { .signedIn(userId: $0) } ?? .signedOut
    phone?.report(userId: userId)
  }

  /// Signed out: asks the phone again (e.g. from the voice guide's "Open Dalil on your iPhone").
  func requestSignIn() {
    guard !isSignedIn else { return }
    phoneMessage = nil
    phone?.report(userId: nil)
  }

  /// The server rejected the session (revoked, deleted account): forget it and ask the phone.
  func sessionExpired() async {
    await repository.signOut()
    state = .signedOut
    phone?.report(userId: nil)
  }

  // MARK: - Private Methods
  private func handle(_ message: WatchLinkMessage) async {
    switch message {
    case .signIn(let token):
      if case .signedIn(let userId) = state, userId == token.userId { return }
      do {
        let userId = try await repository.signIn(with: token)
        state = .signedIn(userId: userId)
        phoneMessage = nil
        phone?.report(userId: userId)
      } catch {
        // An old or used token. Not asking again on its own, so a broken link can't loop.
        if !isSignedIn { phoneMessage = String(localized: "Couldn't connect. Open Dalil on your iPhone and try again.") }
      }
    case .signOut:
      await repository.signOut()
      state = .signedOut
      phone?.report(userId: nil)
    case .unavailable(let reason):
      phoneMessage = reason.isEmpty ? nil : reason
    case .watchStatus:
      break
    }
  }
}
