//
//  APIError.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Error body the server sends with every non-2xx response: `{ "error": true, "code": "...", "reason": "..." }`.
nonisolated struct APIErrorBody: Codable, Sendable, Equatable {
  let error: Bool
  let code: String
  let reason: String
}

/// Maps HTTP failures and transport errors to `DataError`.
nonisolated enum APIError {

  /// Maps a non-2xx response. The `code` in the body wins; the status code is the fallback.
  static func map(status: Int, data: Data) -> DataError {
    let body = try? JSONDecoder().decode(APIErrorBody.self, from: data)

    switch body?.code {
    case "not_found": return .notFound
    case "unauthorized": return .unauthorized
    case "forbidden": return .forbidden
    case "conflict": return .conflict
    // `unavailable` (503): e.g. checkout disabled on the server — show its reason.
    case "validation_failed", "bad_request", "payment_failed", "unavailable":
      return .validation(reason: body?.reason ?? "The request was invalid.")
    case "internal": return .server
    default: break
    }

    switch status {
    case 400, 422: return .validation(reason: body?.reason ?? "The request was invalid.")
    case 401: return .unauthorized
    case 403: return .forbidden
    case 404: return .notFound
    case 409: return .conflict
    default: return .server
    }
  }

  /// Maps an error thrown while sending or decoding. Cancellation is passed through untouched.
  static func map(_ error: any Error) -> any Error {
    switch error {
    case let error as DataError:
      return error
    case is CancellationError:
      return error
    case let error as URLError:
      return error.code == .cancelled ? CancellationError() : DataError.network
    case is DecodingError:
      return DataError.decoding
    default:
      return DataError.server
    }
  }
}
