//
//  SupabaseErrorMapper.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase

/// Translates everything supabase-swift throws into `DataError`, the only error the data layer
/// throws upward. `CancellationError` passes through.
///
/// SQL conventions (`supabase/migrations/20261120000700_rpc.sql`, `NOTES_STORE.md`):
/// - Store functions raise SQLSTATE `PT<http status>` with `hint` = API code and `message` = reason.
/// - Core functions use standard SQLSTATEs: 22023 bad parameter / cursor, P0002 not found,
///   42501 not allowed, 23514 / 23503 rule broken, 23505 duplicate.
nonisolated enum SupabaseErrorMapper {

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
    case let error as PostgrestError:
      return map(postgrest: error)
    case let error as FunctionsError:
      return map(functions: error)
    case let error as Auth.AuthError:
      return map(auth: error)
    case let error as HTTPError:
      return APIError.map(status: error.response.statusCode, data: error.data)
    default:
      return DataError.server
    }
  }

  // MARK: - PostgREST

  static func map(postgrest error: PostgrestError) -> DataError {
    let code = error.code ?? ""
    if code.hasPrefix("PT"), let status = Int(code.dropFirst(2)) {
      return APIError.map(code: error.hint, status: status, reason: error.message)
    }
    switch code {
    // `.single()` matched no row (or several).
    case "PGRST116", "P0002":
      return .notFound
    case "PGRST301", "PGRST302", "PGRST303":
      return .unauthorized
    case "42501":
      // RLS / grant violations are 403; the RPCs' "Sign in required." is a missing session.
      return error.message.localizedCaseInsensitiveContains("sign in") ? .unauthorized : .forbidden
    case "23505":
      return .conflict
    case "22023", "23514", "23503", "23502", "22001", "22P02", "22007", "22008":
      return .validation(reason: error.message)
    default:
      // PGRST1xx: the request itself was malformed (bad filter, body, range).
      return code.hasPrefix("PGRST1") ? .validation(reason: error.message) : .server
    }
  }

  // MARK: - Edge Functions

  static func map(functions error: FunctionsError) -> DataError {
    switch error {
    case .httpError(let status, let data):
      return APIError.map(status: status, data: data)
    case .relayError:
      return .server
    }
  }

  // MARK: - Auth

  static func map(auth error: Auth.AuthError) -> DataError {
    switch error {
    case .sessionMissing:
      return .unauthorized
    case .weakPassword(let message, _):
      return .validation(reason: message)
    case .api(let message, let code, _, let response):
      switch code {
      case .invalidCredentials, .sessionNotFound, .sessionExpired, .refreshTokenNotFound,
           .refreshTokenAlreadyUsed, .badJWT, .noAuthorization:
        return .unauthorized
      case .emailExists, .userAlreadyExists, .identityAlreadyExists:
        return .conflict
      case .emailNotConfirmed:
        return .validation(reason: "Confirm your email address first: open the link we sent you, then sign in.")
      default:
        return APIError.map(code: nil, status: response.statusCode == 429 ? 422 : response.statusCode, reason: message)
      }
    default:
      return .server
    }
  }
}

/// Runs one Supabase call and rethrows any failure as `DataError` (cancellation passes through).
@discardableResult
func withDataErrors<T>(_ operation: () async throws -> T) async throws -> T {
  do {
    return try await operation()
  } catch {
    throw SupabaseErrorMapper.map(error)
  }
}
