//
//  DataError.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// The only error type the data layer throws upward. Repositories translate transport,
/// HTTP and decoding failures into one of these cases; Services and ViewModels never see `URLError`.
nonisolated enum DataError: LocalizedError, Equatable, Sendable {
  case notFound
  case unauthorized
  case forbidden
  case conflict
  case validation(reason: String)
  case network
  case server
  case decoding

  var errorDescription: String? {
    switch self {
    case .notFound:
      return String(localized: "We couldn't find what you were looking for.")
    case .unauthorized:
      return String(localized: "Your session has expired. Please sign in again.")
    case .forbidden:
      return String(localized: "You don't have permission to do that.")
    case .conflict:
      return String(localized: "That already exists.")
    case .validation(let reason):
      return reason
    case .network:
      return String(localized: "You appear to be offline. Check your connection and try again.")
    case .server:
      return String(localized: "Something went wrong on our side. Please try again later.")
    case .decoding:
      return String(localized: "We received an unexpected response. Please update the app or try again.")
    }
  }
}
