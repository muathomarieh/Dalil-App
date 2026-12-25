//
//  ImageCache.swift
//  Dalil
//
//  Created by Muath Omarieh on 23/12/2026.
//

import CryptoKit
import ImageIO
import UIKit

/// Remote photos, kept in memory while the app runs and on disk between launches, so a photo is
/// downloaded once and then shows at once, offline too.
///
/// A photo never changes at its URL (every upload gets a new file name), so entries don't expire; the
/// least recently shown ones are deleted when the folder outgrows `diskLimit`, and iOS may empty it
/// when the device runs out of space.
actor ImageCache {

  static let shared = ImageCache()

  // MARK: - Dependencies
  private let session: URLSession
  private let directory: URL
  private let diskLimit: Int

  // MARK: - Private Properties
  /// Decoded images by URL and size. `NSCache` is thread-safe, so views read it without waiting.
  private nonisolated(unsafe) let memory = NSCache<NSString, UIImage>()
  /// Loads in progress: views asking for the same photo share one.
  private var loads: [String: Task<UIImage, Error>] = [:]
  private var hasTrimmed = false

  // MARK: - Init
  init(session: URLSession? = nil,
       directory: URL = URL.cachesDirectory.appending(path: "Images", directoryHint: .isDirectory),
       memoryLimit: Int = 80 * 1024 * 1024,
       diskLimit: Int = 200 * 1024 * 1024) {
    self.session = session ?? Self.makeSession()
    self.directory = directory
    self.diskLimit = diskLimit
    memory.totalCostLimit = memoryLimit
  }

  // MARK: - Methods
  /// The decoded image if it is in memory; safe to call while drawing.
  nonisolated func cachedImage(for url: URL, maxPixelSize: Int) -> UIImage? {
    memory.object(forKey: Self.key(url, maxPixelSize) as NSString)
  }

  /// The image from memory, disk or the network, scaled down so its longest side is at most `maxPixelSize`.
  func image(for url: URL, maxPixelSize: Int) async throws -> UIImage {
    if let image = cachedImage(for: url, maxPixelSize: maxPixelSize) { return image }

    let key = Self.key(url, maxPixelSize)
    if let load = loads[key] { return try await load.value }

    trimOnce()
    let file = directory.appending(path: Self.fileName(for: url))
    // Not tied to the view that asked: a photo scrolled past still ends up in the cache.
    let load = Task { [session] in
      try await Self.load(url, file: file, maxPixelSize: maxPixelSize, session: session)
    }
    loads[key] = load
    defer { loads[key] = nil }
    let image = try await load.value
    memory.setObject(image, forKey: key as NSString, cost: image.decodedByteCount)
    return image
  }

  // MARK: - Loading
  @concurrent
  private static func load(_ url: URL, file: URL, maxPixelSize: Int, session: URLSession) async throws -> UIImage {
    if let data = try? Data(contentsOf: file), let image = decode(data, maxPixelSize: maxPixelSize) {
      // Marks it as recently used for `trim`.
      try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: file.path(percentEncoded: false))
      return image
    }

    let (data, response) = try await session.data(from: url)
    if let status = (response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(status) {
      throw URLError(.badServerResponse)
    }
    guard let image = decode(data, maxPixelSize: maxPixelSize) else { throw URLError(.cannotDecodeContentData) }
    // A full disk only costs the next launch a download.
    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? data.write(to: file, options: .atomic)
    return image
  }

  /// Decodes here instead of on the main thread at first draw, no larger than it is shown.
  private nonisolated static func decode(_ data: Data, maxPixelSize: Int) -> UIImage? {
    guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
          ] as CFDictionary) else { return nil }
    return UIImage(cgImage: image)
  }

  private nonisolated static func makeSession() -> URLSession {
    let configuration = URLSessionConfiguration.default
    // The files are kept here; a second copy in `URLCache` would only take space.
    configuration.urlCache = nil
    return URLSession(configuration: configuration)
  }

  // MARK: - Disk
  /// Once per launch, before the first load.
  private func trimOnce() {
    guard !hasTrimmed else { return }
    hasTrimmed = true
    Task { [directory, diskLimit] in await Self.trim(directory, to: diskLimit) }
  }

  /// Deletes the least recently shown photos until the folder fits in `limit` bytes.
  @concurrent
  static func trim(_ directory: URL, to limit: Int) async {
    let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
    guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys)) else { return }
    let entries = files.compactMap { file -> (url: URL, date: Date, size: Int)? in
      guard let values = try? file.resourceValues(forKeys: keys) else { return nil }
      return (file, values.contentModificationDate ?? .distantPast, values.fileSize ?? 0)
    }
    var total = entries.reduce(0) { $0 + $1.size }
    for entry in entries.sorted(by: { $0.date < $1.date }) where total > limit {
      guard (try? FileManager.default.removeItem(at: entry.url)) != nil else { continue }
      total -= entry.size
    }
  }

  // MARK: - Keys
  private nonisolated static func key(_ url: URL, _ maxPixelSize: Int) -> String {
    "\(maxPixelSize)|\(url.absoluteString)"
  }

  nonisolated static func fileName(for url: URL) -> String {
    SHA256.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
  }
}

private extension UIImage {
  nonisolated var decodedByteCount: Int {
    guard let cgImage else { return 0 }
    return cgImage.bytesPerRow * cgImage.height
  }
}
