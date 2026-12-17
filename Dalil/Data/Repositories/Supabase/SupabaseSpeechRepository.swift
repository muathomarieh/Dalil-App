//
//  SupabaseSpeechRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import Foundation
import Supabase

/// `POST /functions/v1/ai-voice`, read with `URLSession.bytes(for:)` so playback can start while the
/// rest of the audio is still arriving. The body is raw PCM16 mono 24 kHz (supabase/functions/ai-voice).
final class SupabaseSpeechRepository: SpeechSynthesisRepositoryProtocol {

  // MARK: - Properties
  /// 100 ms of audio: small enough to start quickly, big enough to keep scheduling cheap.
  nonisolated static let chunkSize = 4800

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
      functionURL: projectURL.appending(path: "functions/v1/ai-voice"),
      headers: client.headers,
      accessToken: { try await client.auth.session.accessToken },
      session: session
    )
  }

  // MARK: - SpeechSynthesisRepositoryProtocol
  func streamSpeech(_ request: SpeechRequest) -> AsyncThrowingStream<Data, Error> {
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
    _ request: SpeechRequest,
    functionURL: URL,
    headers: [String: String],
    accessToken: @Sendable () async throws -> String,
    session: URLSession,
    yield: (Data) -> Void
  ) async throws {
    var urlRequest = URLRequest(url: functionURL)
    urlRequest.httpMethod = "POST"
    for (name, value) in headers where name.lowercased() != "authorization" {
      urlRequest.setValue(value, forHTTPHeaderField: name)
    }
    urlRequest.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
    urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
    urlRequest.setValue("audio/pcm", forHTTPHeaderField: "Accept")
    urlRequest.httpBody = try JSONEncoder().encode(SpeechRequestDTO(request))
    urlRequest.timeoutInterval = 30

    let (bytes, response) = try await session.bytes(for: urlRequest)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200..<300).contains(status) else {
      var body = Data()
      for try await byte in bytes { body.append(byte) }
      throw APIError.map(status: status, data: body)
    }

    var chunk = Data()
    chunk.reserveCapacity(chunkSize)
    for try await byte in bytes {
      chunk.append(byte)
      if chunk.count >= chunkSize {
        yield(chunk)
        chunk.removeAll(keepingCapacity: true)
      }
    }
    // A stream cut mid-sample drops the half sample.
    if chunk.count % 2 == 1 { chunk.removeLast() }
    if !chunk.isEmpty { yield(chunk) }
  }
}
