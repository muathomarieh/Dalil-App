//
//  SupabaseAIChatRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation
import Supabase

/// `POST /functions/v1/ai-chat`, read as Server-Sent Events with `URLSession.bytes(for:)`
/// (supabase-swift's `functions.invoke` buffers the whole body, so it can't stream).
/// The request carries the user's access token; the function checks it, the daily cap and
/// answers from the RAG knowledge base (supabase/functions/ai-chat).
final class SupabaseAIChatRepository: AIChatRepositoryProtocol {

  // MARK: - Dependencies
  private let functionURL: URL
  private let headers: [String: String]
  private let accessToken: @Sendable () async throws -> String
  private let session: URLSession

  // MARK: - Init
  /// - Parameters:
  ///   - headers: the client's default headers (publishable `apikey`, client info); `Authorization` is replaced.
  ///   - accessToken: the signed-in user's JWT, refreshed when needed.
  init(functionURL: URL,
       headers: [String: String],
       accessToken: @escaping @Sendable () async throws -> String,
       session: URLSession = .shared) {
    self.functionURL = functionURL
    self.headers = headers
    self.accessToken = accessToken
    self.session = session
  }

  convenience init(client: SupabaseClient, projectURL: URL, session: URLSession = .shared) {
    self.init(
      functionURL: projectURL.appending(path: "functions/v1/ai-chat"),
      headers: client.headers,
      accessToken: { try await client.auth.session.accessToken },
      session: session
    )
  }

  // MARK: - AIChatRepositoryProtocol
  func streamReply(to request: AIChatRequest) -> AsyncThrowingStream<AIChatEvent, Error> {
    let functionURL = functionURL
    let headers = headers
    let accessToken = accessToken
    let session = session

    return AsyncThrowingStream { continuation in
      let task = Task.detached {
        do {
          try await Self.stream(request, functionURL: functionURL, headers: headers,
                                accessToken: accessToken, session: session) { continuation.yield($0) }
          continuation.finish()
        } catch {
          continuation.finish(throwing: SupabaseErrorMapper.map(error))
        }
      }
      continuation.onTermination = { _ in task.cancel() }
    }
  }

  // MARK: - Private Methods
  private nonisolated static func stream(
    _ request: AIChatRequest,
    functionURL: URL,
    headers: [String: String],
    accessToken: @Sendable () async throws -> String,
    session: URLSession,
    yield: (AIChatEvent) -> Void
  ) async throws {
    var urlRequest = URLRequest(url: functionURL)
    urlRequest.httpMethod = "POST"
    for (name, value) in headers where name.lowercased() != "authorization" {
      urlRequest.setValue(value, forHTTPHeaderField: name)
    }
    urlRequest.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
    urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
    urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")
    urlRequest.httpBody = try JSONEncoder().encode(AIChatRequestDTO(request))
    urlRequest.timeoutInterval = 60

    let (bytes, response) = try await session.bytes(for: urlRequest)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200..<300).contains(status) else {
      var body = Data()
      for try await byte in bytes { body.append(byte) }
      throw APIError.map(status: status, data: body)
    }

    var parser = ServerSentEventParser()
    var finished = false
    var chunk: [UInt8] = []
    chunk.reserveCapacity(256)
    for try await byte in bytes {
      chunk.append(byte)
      // Parse at each line break so text appears as soon as it arrives.
      guard byte == UInt8(ascii: "\n") else { continue }
      for sse in parser.consume(bytes: chunk) {
        if let event = try AIChatMapper.event(from: sse) {
          if case .finished = event { finished = true }
          yield(event)
        }
      }
      chunk.removeAll(keepingCapacity: true)
    }
    _ = parser.consume(bytes: chunk)
    if let sse = parser.finish(), let event = try AIChatMapper.event(from: sse) {
      if case .finished = event { finished = true }
      yield(event)
    }
    // The connection closed before the reply was complete.
    guard finished else { throw DataError.server }
  }
}
