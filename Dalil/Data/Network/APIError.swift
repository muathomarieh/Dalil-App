//
//  APIError.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Error body of every Edge Function (`supabase/functions/_shared/http.ts`):
/// `{ "error": true, "code": "...", "reason": "..." }` (docs/API.md §0).
nonisolated struct APIErrorBody: Codable, Sendable, Equatable {
  let error: Bool
  let code: String
  let reason: String
}

/// Maps an API error code (`not_found`, `validation_failed`, …) plus HTTP status to `DataError`.
/// Used for Edge Function bodies and for Store SQL errors (`PT<status>` with the code in `hint`).
nonisolated enum APIError {

  /// Maps a non-2xx Edge Function response. The `code` in the body wins; the status code is the fallback.
  static func map(status: Int, data: Data) -> DataError {
    let body = try? JSONDecoder().decode(APIErrorBody.self, from: data)
    return map(code: body?.code, status: status, reason: body?.reason)
  }

  static func map(code: String?, status: Int, reason: String?) -> DataError {
    let reason = reason ?? "The request was invalid."
    switch code {
    case "not_found": return .notFound
    case "unauthorized": return .unauthorized
    case "forbidden": return .forbidden
    case "conflict": return .conflict
    // `unavailable` (503): e.g. checkout disabled; `rate_limited` (429): e.g. too many bug reports — show the reason.
    case "validation_failed", "bad_request", "payment_failed", "unavailable", "rate_limited":
      return .validation(reason: reason)
    case "internal": return .server
    default: break
    }

    switch status {
    case 400, 402, 422: return .validation(reason: reason)
    case 401: return .unauthorized
    case 403: return .forbidden
    case 404: return .notFound
    case 409: return .conflict
    default: return .server
    }
  }
}
