//
//  StubURLProtocol.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Synchronization

/// Intercepts requests of a stub `URLSession`. Handlers are keyed by host, so every test
/// uses its own `https://<uuid>.test` base URL and tests can run in parallel.
final class StubURLProtocol: URLProtocol {

  struct Response: Sendable {
    var status: Int
    var body: Data
    /// Fails the request at the transport level instead (offline, timeout, …).
    var failure: URLError.Code?

    static func json(_ status: Int, _ string: String) -> Response {
      Response(status: status, body: Data(string.utf8))
    }

    static func transportFailure(_ code: URLError.Code = .notConnectedToInternet) -> Response {
      Response(status: 0, body: Data(), failure: code)
    }
  }

  typealias Handler = @Sendable (URLRequest) -> Response

  private static let handlers = Mutex<[String: Handler]>([:])

  /// Registers `handler` under a fresh host and returns a session + base URL that route to it.
  static func make(handler: @escaping Handler) -> (session: URLSession, baseURL: URL) {
    let host = "\(UUID().uuidString.lowercased()).test"
    handlers.withLock { $0[host] = handler }

    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubURLProtocol.self]
    return (URLSession(configuration: configuration), URL(string: "https://\(host)")!)
  }

  // MARK: - URLProtocol
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url, let host = url.host(),
          let handler = Self.handlers.withLock({ $0[host] }) else {
      client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
      return
    }
    let stub = handler(request)
    if let failure = stub.failure {
      client?.urlProtocol(self, didFailWithError: URLError(failure))
      return
    }
    let response = HTTPURLResponse(url: url, statusCode: stub.status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: stub.body)
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}

extension URLRequest {
  /// The body as seen by a `URLProtocol` (URLSession moves `httpBody` into a stream).
  var bodyData: Data? {
    if let httpBody { return httpBody }
    guard let stream = httpBodyStream else { return nil }
    stream.open()
    defer { stream.close() }
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 4096)
    while stream.hasBytesAvailable {
      let count = stream.read(&buffer, maxLength: buffer.count)
      guard count > 0 else { break }
      data.append(buffer, count: count)
    }
    return data
  }

  var bearerToken: String? {
    value(forHTTPHeaderField: "Authorization")?.replacingOccurrences(of: "Bearer ", with: "")
  }
}

/// Thread-safe counter for "how many times was this endpoint hit".
final class Counter: Sendable {
  private let value = Mutex(0)
  func increment() { value.withLock { $0 += 1 } }
  var count: Int { value.withLock { $0 } }
}
