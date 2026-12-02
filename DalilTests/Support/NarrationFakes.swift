//
//  NarrationFakes.swift
//  DalilTests
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation
@testable import Dalil

/// Records what the view model asked for; tests push player updates through `send(_:)`.
final class FakeNarrationPlayer: NarrationPlayerProtocol {

  enum Call: Equatable {
    case play(URL)
    case pause
    case stop
  }

  let updates: AsyncStream<NarrationPlayerUpdate>
  private let continuation: AsyncStream<NarrationPlayerUpdate>.Continuation
  private(set) var calls: [Call] = []

  init() {
    (updates, continuation) = AsyncStream.makeStream()
  }

  func play(url: URL) { calls.append(.play(url)) }
  func pause() { calls.append(.pause) }
  func stop() { calls.append(.stop) }

  func send(_ update: NarrationPlayerUpdate) {
    continuation.yield(update)
  }
}
