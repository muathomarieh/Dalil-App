//
//  AuthStateBroadcaster.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Fans the current `AuthSession?` out to any number of `AsyncStream` subscribers.
/// New subscribers immediately receive the latest value once the session is known (restored or signed out).
@MainActor
final class AuthStateBroadcaster {

  // MARK: - Properties
  private(set) var current: AuthSession?

  // MARK: - Private Properties
  private var isResolved = false
  private var continuations: [UUID: AsyncStream<AuthSession?>.Continuation] = [:]

  // MARK: - Streams
  func stream() -> AsyncStream<AuthSession?> {
    let (stream, continuation) = AsyncStream<AuthSession?>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let id = UUID()
    continuations[id] = continuation
    continuation.onTermination = { [weak self] _ in
      Task { @MainActor [weak self] in self?.continuations[id] = nil }
    }
    if isResolved {
      continuation.yield(current)
    }
    return stream
  }

  func send(_ session: AuthSession?) {
    current = session
    isResolved = true
    continuations.values.forEach { $0.yield(session) }
  }
}
