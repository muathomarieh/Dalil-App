//
//  Endpoint.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Describes one API call: method, path (relative to `/v1`), query, body, auth requirement and response type.
nonisolated struct Endpoint<Response: Decodable & Sendable>: Sendable {

  enum Method: String, Sendable {
    case get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE"
  }

  typealias Auth = EndpointAuth

  let method: Method
  let path: String
  var query: [URLQueryItem] = []
  var body: (any Encodable & Sendable)?
  var auth: Auth = .none

  init(_ method: Method, _ path: String, query: [URLQueryItem] = [], body: (any Encodable & Sendable)? = nil, auth: Auth = .none) {
    self.method = method
    self.path = path
    self.query = query
    self.body = body
    self.auth = auth
  }
}

/// Whether an endpoint sends the bearer token.
nonisolated enum EndpointAuth: Sendable {
  /// Never send a token (login, register, refresh…)
  case none
  /// Send the token when signed in; anonymous otherwise (e.g. `GET /posts`)
  case optional
  /// Fail with `DataError.unauthorized` when signed out
  case required
}

/// Response type for endpoints that return `204 No Content`.
nonisolated struct EmptyResponse: Decodable, Sendable {}

// MARK: - Query Helpers

nonisolated extension Array where Element == URLQueryItem {
  /// Builds query items, dropping `nil` values.
  static func make(_ pairs: [(String, String?)]) -> [URLQueryItem] {
    pairs.compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } }
  }

  /// `limit` + `cursor` items for a paginated request.
  static func page(cursor: String?, limit: Int) -> [URLQueryItem] {
    make([("limit", String(limit)), ("cursor", cursor)])
  }
}
