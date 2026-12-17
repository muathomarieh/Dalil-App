//
//  WatchConnectivityBridge.swift
//  Dalil
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation
import WatchConnectivity

/// Keeps the Apple Watch app signed in as the iPhone's user (docs/AI_PLAN.md §12). The watch has no
/// sign-in screen: when it reports that it is signed out (or signed in as someone else), or when the
/// phone's account changes, the phone asks `watch-session` for a one-time token and sends it over.
/// The watch verifies the token and keeps its own session, so it works when the phone is away.
final class WatchConnectivityBridge: NSObject, WatchLinkServiceProtocol {

  // MARK: - Dependencies
  private let repository: WatchLinkRepositoryProtocol
  private let defaults: UserDefaults

  // MARK: - Private Properties
  private let session: WCSession? = WCSession.isSupported() ? .default : nil
  private var phoneUserId: String?
  /// `false` until the app has restored its session; the watch is never told anything before that.
  private var isPhoneSessionKnown = false
  /// A watch status that arrived before the phone's session was known.
  private var pendingStatus: (message: WatchLinkMessage, reply: ReplyHandler?)?
  private var isActivated = false
  /// The token being made right now: the watch's message, its context and an account change often
  /// arrive together, and they share one token.
  private var tokenTask: Task<WatchSignInToken, Error>?
  /// The account the watch was last told about, so a launch doesn't mint a token every time.
  private static let syncedUserKey = "watchLink.syncedUserId"

  // MARK: - Init
  init(repository: WatchLinkRepositoryProtocol, defaults: UserDefaults = .standard) {
    self.repository = repository
    self.defaults = defaults
  }

  // MARK: - WatchLinkServiceProtocol
  func activate() {
    guard let session, session.delegate == nil else { return }
    session.delegate = self
    session.activate()
  }

  func update(userId: String?) {
    phoneUserId = userId
    isPhoneSessionKnown = true
    if let pendingStatus {
      self.pendingStatus = nil
      handle(pendingStatus.message, reply: pendingStatus.reply)
    }
    syncIfAccountChanged()
  }

  // MARK: - Private Methods
  /// Sign-in, sign-out or another account on the phone: tell the watch (queued until it runs).
  private func syncIfAccountChanged() {
    guard isActivated, isPhoneSessionKnown, let session, session.isPaired, session.isWatchAppInstalled else { return }
    let synced = defaults.string(forKey: Self.syncedUserKey)
    guard synced != phoneUserId else { return }
    Task {
      // The account the watch has is `synced`; `reply` decides between a new token and a sign-out.
      guard let message = await reply(toWatchUserId: synced) else { return }
      session.transferUserInfo(message.dictionary)
    }
  }

  /// What the watch should hear when it is signed in as `watchUserId` (`nil` = signed out).
  private func reply(toWatchUserId watchUserId: String?) async -> WatchLinkMessage? {
    switch WatchLinkDecision.decide(phoneUserId: phoneUserId, watchUserId: watchUserId) {
    case .nothing:
      return nil
    case .sendSignOut:
      defaults.removeObject(forKey: Self.syncedUserKey)
      return .signOut
    case .sendSignIn:
      do {
        let task = tokenTask ?? Task { [repository] in try await repository.makeWatchSignInToken() }
        tokenTask = task
        defer { tokenTask = nil }
        let token = try await task.value
        defaults.set(token.userId, forKey: Self.syncedUserKey)
        return .signIn(token)
      } catch {
        return .unavailable(reason: String(localized: "Open Dalil on your iPhone and try again."))
      }
    }
  }

  private func handle(_ message: WatchLinkMessage, reply: ReplyHandler?) {
    guard case .watchStatus(let watchUserId) = message else { return }
    guard isPhoneSessionKnown else {
      pendingStatus = (message, reply)
      return
    }
    Task {
      let answer = await self.reply(toWatchUserId: watchUserId)
      if let reply {
        reply.send(answer?.dictionary ?? [:])
      } else if let answer, let session {
        session.transferUserInfo(answer.dictionary)
      }
    }
  }
}

// MARK: - WCSessionDelegate
extension WatchConnectivityBridge: WCSessionDelegate {

  nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                           error: Error?) {
    let status = WatchLinkMessage(dictionary: session.receivedApplicationContext)
    Task { @MainActor in
      isActivated = activationState == .activated
      if let status { handle(status, reply: nil) } else { syncIfAccountChanged() }
    }
  }

  nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
    guard let message = WatchLinkMessage(dictionary: applicationContext) else { return }
    Task { @MainActor in handle(message, reply: nil) }
  }

  nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                           replyHandler: @escaping ([String: Any]) -> Void) {
    let reply = ReplyHandler(send: replyHandler)
    guard let message = WatchLinkMessage(dictionary: message) else {
      reply.send([:])
      return
    }
    Task { @MainActor in handle(message, reply: reply) }
  }

  nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
    Task { @MainActor in syncIfAccountChanged() }
  }

  nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

  /// Switching to another paired watch: activate again for the new one.
  nonisolated func sessionDidDeactivate(_ session: WCSession) {
    session.activate()
  }
}

/// WatchConnectivity's reply block, carried to the main actor (it may be called from any thread).
private nonisolated struct ReplyHandler: @unchecked Sendable {
  let send: ([String: Any]) -> Void
}
