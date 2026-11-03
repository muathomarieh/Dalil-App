//
//  APIClient.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Sends `Endpoint`s to our server (`{baseURL}/v1/...`), attaches the bearer token, refreshes it once on `401`
/// and retries, then decodes the response. Every failure surfaces as `DataError` (or `CancellationError`).
nonisolated final class APIClient: Sendable {

  // MARK: - Properties
  let baseURL: URL
  /// Emits when the refresh token is rejected and the stored session was cleared.
  let sessionExpired: AsyncStream<Void>

  // MARK: - Dependencies
  private let session: URLSession
  private let tokenStore: any TokenStore
  private let refresher: TokenRefresher

  // MARK: - Private Properties
  private let encoder = JSONCoding.makeEncoder()
  private let decoder = JSONCoding.makeDecoder()

  // MARK: - Init
  init(baseURL: URL, tokenStore: any TokenStore, session: URLSession = .shared) {
    self.baseURL = baseURL
    self.session = session
    self.tokenStore = tokenStore

    let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    self.sessionExpired = stream
    self.refresher = TokenRefresher(tokenStore: tokenStore) { continuation.yield() }
  }

  // MARK: - Send

  /// Performs the request and decodes `Response`. Runs off the main actor.
  @concurrent
  func send<Response>(_ endpoint: Endpoint<Response>) async throws -> Response {
    do {
      let request = try makeRequest(endpoint)
      let data = try await execute(request, auth: endpoint.auth)
      return try decode(Response.self, from: data)
    } catch {
      throw APIError.map(error)
    }
  }

  /// Sends raw bytes (step 2 of the `/uploads` flow). The bearer token is attached only when
  /// the target is our own server (local storage driver); presigned S3 URLs get none.
  @concurrent
  func upload(_ data: Data, to url: URL, method: String, headers: [String: String]) async throws {
    do {
      var request = URLRequest(url: url)
      request.httpMethod = method
      request.httpBody = data
      headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }

      let isOwnServer = url.host() == baseURL.host() && url.port == baseURL.port
      _ = try await execute(request, auth: isOwnServer ? .required : .none)
    } catch {
      throw APIError.map(error)
    }
  }

  // MARK: - Request Building

  func makeRequest<Response>(_ endpoint: Endpoint<Response>) throws -> URLRequest {
    let url = baseURL.appending(path: "v1").appending(path: endpoint.path)
    guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
      throw DataError.validation(reason: "Invalid request path.")
    }
    if !endpoint.query.isEmpty {
      components.queryItems = endpoint.query
    }
    guard let finalURL = components.url else {
      throw DataError.validation(reason: "Invalid request path.")
    }

    var request = URLRequest(url: finalURL)
    request.httpMethod = endpoint.method.rawValue
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if let body = endpoint.body {
      request.httpBody = try encoder.encode(body)
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    return request
  }

  // MARK: - Execution

  /// Attaches the token per `auth`, sends, and on `401` refreshes once and retries.
  private func execute(_ request: URLRequest, auth: EndpointAuth) async throws -> Data {
    let accessToken = auth == .none ? nil : tokenStore.load()?.accessToken
    if auth == .required, accessToken == nil {
      throw DataError.unauthorized
    }

    let (data, response) = try await session.data(for: authorized(request, token: accessToken))
    guard let staleToken = accessToken, statusCode(of: response) == 401 else {
      return try validate(data, response)
    }

    let freshToken: String?
    do {
      freshToken = try await refreshTokens(after: staleToken).accessToken
    } catch DataError.unauthorized where auth == .optional {
      /// Session is gone, but the endpoint also works anonymously.
      freshToken = nil
    }

    let (retryData, retryResponse) = try await session.data(for: authorized(request, token: freshToken))
    return try validate(retryData, retryResponse)
  }

  private func refreshTokens(after staleToken: String) async throws -> AuthTokens {
    try await refresher.refresh(after: staleToken) { [self] refreshToken in
      let endpoint = AuthEndpoints.refresh(refreshToken: refreshToken)
      let (data, response) = try await session.data(for: try makeRequest(endpoint))
      let dto = try decode(AuthResponseDTO.self, from: try validate(data, response))
      return dto.tokens(receivedAt: .now)
    }
  }

  // MARK: - Helpers

  private func authorized(_ request: URLRequest, token: String?) -> URLRequest {
    var request = request
    request.setValue(token.map { "Bearer \($0)" }, forHTTPHeaderField: "Authorization")
    return request
  }

  private func statusCode(of response: URLResponse) -> Int {
    (response as? HTTPURLResponse)?.statusCode ?? 0
  }

  private func validate(_ data: Data, _ response: URLResponse) throws -> Data {
    let status = statusCode(of: response)
    guard (200..<300).contains(status) else {
      throw APIError.map(status: status, data: data)
    }
    return data
  }

  private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
    if let empty = EmptyResponse() as? T {
      return empty
    }
    return try decoder.decode(T.self, from: data)
  }
}
