//
//  PhoneConnection.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation
import WatchConnectivity

/// The watch's side of WatchConnectivity: reports its sign-in status to the iPhone and passes on
/// what the phone sends back (`WatchLinkMessage`). The phone's side is `WatchConnectivityBridge`.
final class PhoneConnection: NSObject {

  // MARK: - Properties
  /// Messages from the phone, in order.
  let messages: AsyncStream<WatchLinkMessage>

  // MARK: - Private Properties
  private let continuation: AsyncStream<WatchLinkMessage>.Continuation
  private let session: WCSession? = WCSession.isSupported() ? .default : nil
  private var isActivated = false
  /// The latest status, sent once the session is active and again when the phone becomes reachable.
  private var pendingStatus: WatchLinkMessage?

  // MARK: - Init
  override init() {
    (messages, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(8))
    super.init()
  }

  // MARK: - Methods
  func activate() {
    guard let session, session.delegate == nil else { return }
    session.delegate = self
    session.activate()
  }

  /// Tells the phone who is signed in here (`nil` = nobody, please send a token).
  func report(userId: String?) {
    pendingStatus = .watchStatus(userId: userId)
    flush()
  }

  // MARK: - Private Methods
  private func flush() {
    guard isActivated, let session, let status = pendingStatus else { return }
    // The context survives until the phone app next runs; a message gets an answer right away.
    try? session.updateApplicationContext(status.dictionary)
    guard session.isReachable else { return }
    pendingStatus = nil
    let continuation = continuation
    session.sendMessage(status.dictionary, replyHandler: { reply in
      if let message = WatchLinkMessage(dictionary: reply) { continuation.yield(message) }
    }, errorHandler: { _ in
      // Not reachable after all; the application context is still on its way.
    })
  }

  private func receive(_ dictionary: [String: Any]) {
    guard let message = WatchLinkMessage(dictionary: dictionary) else { return }
    continuation.yield(message)
  }
}

// MARK: - WCSessionDelegate
extension PhoneConnection: WCSessionDelegate {

  nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                           error: Error?) {
    Task { @MainActor in
      isActivated = activationState == .activated
      flush()
    }
  }

  nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
    Task { @MainActor in flush() }
  }

  nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
    let message = WatchLinkMessage(dictionary: userInfo)
    Task { @MainActor in if let message { continuation.yield(message) } }
  }

  nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
    let message = WatchLinkMessage(dictionary: message)
    Task { @MainActor in if let message { continuation.yield(message) } }
  }
}
