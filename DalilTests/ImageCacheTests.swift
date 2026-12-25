//
//  ImageCacheTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 23/12/2026.
//

import Foundation
import Testing
import UIKit
@testable import Dalil

// MARK: - ImageCache

/// A class for its `deinit`: every test gets its own instance, so its own folder.
final class ImageCacheTests {

  private let directory = FileManager.default.temporaryDirectory
    .appending(path: "ImageCacheTests-\(UUID().uuidString)", directoryHint: .isDirectory)

  deinit {
    try? FileManager.default.removeItem(at: directory)
  }

  // MARK: - Loading

  @Test func secondLoadDoesNotHitTheNetwork() async throws {
    let requests = Counter()
    let photo = Self.png(width: 40, height: 20)
    let (session, baseURL) = StubURLProtocol.make { _ in
      requests.increment()
      return .init(status: 200, body: photo)
    }
    let cache = ImageCache(session: session, directory: directory)
    let url = baseURL.appending(path: "photo.png")
    #expect(cache.cachedImage(for: url, maxPixelSize: 100) == nil)

    let first = try await cache.image(for: url, maxPixelSize: 100)
    #expect(cache.cachedImage(for: url, maxPixelSize: 100) === first)
    _ = try await cache.image(for: url, maxPixelSize: 100)
    #expect(requests.count == 1)
  }

  @Test func newInstanceReadsFromDiskWhileOffline() async throws {
    let requests = Counter()
    let photo = Self.png(width: 40, height: 20)
    // Online for the first request only.
    let (session, baseURL) = StubURLProtocol.make { _ in
      requests.increment()
      return requests.count == 1 ? .init(status: 200, body: photo) : .transportFailure()
    }
    let url = baseURL.appending(path: "photo.png")
    // The file is written before `image(for:)` returns.
    _ = try await ImageCache(session: session, directory: directory).image(for: url, maxPixelSize: 100)
    let longAgo = Date(timeIntervalSince1970: 1_000_000)
    try setModificationDate(longAgo, of: file(for: url))

    let relaunched = ImageCache(session: session, directory: directory)
    let image = try await relaunched.image(for: url, maxPixelSize: 100)
    #expect(Self.pixelSize(image) == CGSize(width: 40, height: 20))
    #expect(requests.count == 1)
    // Reading marks the file as recently used for `trim`.
    #expect(try modificationDate(of: file(for: url)) > longAgo)

    // A photo that isn't on disk does need the network.
    await #expect(throws: URLError.self) {
      try await relaunched.image(for: baseURL.appending(path: "other.png"), maxPixelSize: 100)
    }
  }

  @Test func concurrentLoadsShareOneRequest() async throws {
    let requests = Counter()
    let photo = Self.png(width: 40, height: 20)
    let (session, baseURL) = StubURLProtocol.make { _ in
      requests.increment()
      return .init(status: 200, body: photo)
    }
    let cache = ImageCache(session: session, directory: directory)

    let images = try await Self.loadTogether(baseURL.appending(path: "photo.png"), count: 10, on: cache)
    #expect(images.count == 10)
    #expect(images.allSatisfy { $0 === images[0] })
    #expect(requests.count == 1)
  }

  // MARK: - Failures

  @Test(arguments: [404, 500])
  func httpErrorIsNotCached(status: Int) async throws {
    let photo = Self.png(width: 40, height: 20)
    // A valid body, so only the status can fail the load.
    try await expectFailureThenSuccess(first: .init(status: status, body: photo), error: .badServerResponse)
  }

  @Test func undecodableDataIsNotCached() async throws {
    try await expectFailureThenSuccess(first: .init(status: 200, body: Data("not an image".utf8)),
                                       error: .cannotDecodeContentData)
  }

  // MARK: - Size

  @Test func largeImageIsDownsampledToMaxPixelSize() async throws {
    let requests = Counter()
    let photo = Self.png(width: 2000, height: 1000)
    let (session, baseURL) = StubURLProtocol.make { _ in
      requests.increment()
      return .init(status: 200, body: photo)
    }
    let cache = ImageCache(session: session, directory: directory)
    let url = baseURL.appending(path: "photo.png")

    let small = try await cache.image(for: url, maxPixelSize: 500)
    #expect(Self.pixelSize(small) == CGSize(width: 500, height: 250))

    // The disk keeps the original, so a larger size needs no second download.
    let large = try await cache.image(for: url, maxPixelSize: 1000)
    #expect(Self.pixelSize(large) == CGSize(width: 1000, height: 500))
    #expect(requests.count == 1)
  }

  // MARK: - Trim

  @Test func trimDeletesTheLeastRecentlyUsedFilesFirst() async throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    // Neither written nor named in order of use.
    for (name, day) in [("a", 3), ("b", 1), ("c", 4), ("d", 2)] {
      let file = directory.appending(path: name)
      try Data(count: 100).write(to: file)
      try setModificationDate(Date(timeIntervalSince1970: Double(day) * 86_400), of: file)
    }

    await ImageCache.trim(directory, to: 400)
    #expect(try fileNames() == ["a", "b", "c", "d"], "already fits")

    await ImageCache.trim(directory, to: 250)
    #expect(try fileNames() == ["a", "c"])
  }

  // MARK: - Helpers

  /// Loads a photo whose first response is `first` and whose next one is good.
  private func expectFailureThenSuccess(first: StubURLProtocol.Response, error code: URLError.Code) async throws {
    let requests = Counter()
    let photo = Self.png(width: 40, height: 20)
    let (session, baseURL) = StubURLProtocol.make { _ in
      requests.increment()
      return requests.count == 1 ? first : .init(status: 200, body: photo)
    }
    let cache = ImageCache(session: session, directory: directory)
    let url = baseURL.appending(path: "photo.png")

    let error = await #expect(throws: URLError.self) {
      try await cache.image(for: url, maxPixelSize: 100)
    }
    #expect(error?.code == code)
    #expect(cache.cachedImage(for: url, maxPixelSize: 100) == nil)
    #expect(!FileManager.default.fileExists(atPath: file(for: url).path(percentEncoded: false)))

    let image = try await cache.image(for: url, maxPixelSize: 100)
    #expect(Self.pixelSize(image) == CGSize(width: 40, height: 20))
    #expect(requests.count == 2)
  }

  /// Runs on the cache's actor, so every load is queued before the first one can start.
  private static func loadTogether(_ url: URL, count: Int, on cache: isolated ImageCache) async throws -> [UIImage] {
    var loads: [Task<UIImage, Error>] = []
    for _ in 0..<count {
      loads.append(Task { try await cache.image(for: url, maxPixelSize: 100) })
    }
    var images: [UIImage] = []
    for load in loads { images.append(try await load.value) }
    return images
  }

  private static func png(width: Int, height: Int) -> Data {
    let size = CGSize(width: width, height: height)
    let format = UIGraphicsImageRendererFormat.default()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
      UIColor.systemTeal.setFill()
      context.fill(CGRect(origin: .zero, size: size))
    }
  }

  private static func pixelSize(_ image: UIImage) -> CGSize? {
    image.cgImage.map { CGSize(width: $0.width, height: $0.height) }
  }

  private func file(for url: URL) -> URL {
    directory.appending(path: ImageCache.fileName(for: url))
  }

  private func fileNames() throws -> Set<String> {
    Set(try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false)))
  }

  private func setModificationDate(_ date: Date, of file: URL) throws {
    try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file.path(percentEncoded: false))
  }

  private func modificationDate(of file: URL) throws -> Date {
    let attributes = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))
    return try #require(attributes[.modificationDate] as? Date)
  }
}
