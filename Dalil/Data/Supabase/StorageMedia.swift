//
//  StorageMedia.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation

/// Public Storage buckets the app reads from or uploads to (`supabase/migrations/*storage*`).
nonisolated enum StorageBucket: String, Sendable, CaseIterable {
  case avatars
  case postImages = "post-images"
  case placeImages = "place-images"
  /// Seller logos / covers / listing photos (migration `20261120002020_product_images_bucket.sql`).
  case productImages = "product-images"

  static func forUpload(_ kind: UploadKind) -> StorageBucket {
    switch kind {
    case .avatar: return .avatars
    case .post: return .postImages
    case .product: return .productImages
    }
  }
}

/// Converts between what the database stores and what the app shows.
///
/// The database stores Storage object **paths** (`<uid>/<file>.jpg`); models carry display strings:
/// absolute URLs, or bundled asset-catalog names (`petra-monastery-above`) that `PlaceImage` / `StoreImage` resolve.
/// - Reading: a path becomes the bucket's public URL; URLs and asset names pass through.
/// - Writing: one of our public URLs becomes its path again; anything else passes through.
nonisolated struct StorageMedia: Sendable, Equatable {

  // MARK: - Properties
  /// Project root, e.g. `https://<ref>.supabase.co`.
  let projectURL: URL

  // MARK: - Reading

  /// Display string for a stored value (`nil` stays `nil`).
  func displayURL(for stored: String?, in bucket: StorageBucket) -> String? {
    stored.map { displayURL(path: $0, in: bucket) }
  }

  func displayURL(for stored: String, in bucket: StorageBucket) -> String {
    displayURL(path: stored, in: bucket)
  }

  func displayURLs(for stored: [String], in bucket: StorageBucket) -> [String] {
    stored.map { displayURL(path: $0, in: bucket) }
  }

  private func displayURL(path stored: String, in bucket: StorageBucket) -> String {
    guard Self.isStoragePath(stored) else { return stored }
    return publicPrefix(for: bucket) + stored.split(separator: "/").map(Self.encodeSegment).joined(separator: "/")
  }

  // MARK: - Writing

  /// The value to store for a display string: our public URL → its object path, everything else unchanged.
  func storedValue(for display: String, in bucket: StorageBucket) -> String {
    let prefix = publicPrefix(for: bucket)
    guard display.hasPrefix(prefix) else { return display }
    let path = String(display.dropFirst(prefix.count))
    return path.removingPercentEncoding ?? path
  }

  func storedValues(for display: [String], in bucket: StorageBucket) -> [String] {
    display.map { storedValue(for: $0, in: bucket) }
  }

  // MARK: - Helpers

  /// `https://<ref>.supabase.co/storage/v1/object/public/<bucket>/` — same shape as `getPublicURL`.
  func publicPrefix(for bucket: StorageBucket) -> String {
    var base = projectURL.absoluteString
    while base.hasSuffix("/") { base.removeLast() }
    return "\(base)/storage/v1/object/public/\(bucket.rawValue)/"
  }

  /// A Storage path has a folder (`<uid>/x.jpg`) or an image extension and no URL scheme.
  /// Bundled asset names (`petra-monastery-above`, `dalil-compass-mark`) have neither.
  static func isStoragePath(_ value: String) -> Bool {
    guard !value.isEmpty, URL(string: value)?.scheme == nil else { return false }
    if value.contains("/") { return true }
    let ext = (value as NSString).pathExtension.lowercased()
    return ["jpg", "jpeg", "png", "heic", "webp"].contains(ext)
  }

  private static func encodeSegment(_ segment: Substring) -> String {
    segment.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))) ?? String(segment)
  }
}
