//
//  ImageUpload.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Raw image bytes to upload, plus their MIME type.
nonisolated struct ImageUpload: Hashable, Sendable {
  let data: Data
  let contentType: ImageContentType

  /// Server limit for a single upload (docs/API.md §6).
  static let maxBytes = 10 * 1024 * 1024
}

nonisolated enum ImageContentType: String, CaseIterable, Hashable, Sendable {
  case jpeg = "image/jpeg"
  case png = "image/png"
  case heic = "image/heic"
}

/// What an upload is for; decides the storage folder on the server.
nonisolated enum UploadKind: String, CaseIterable, Hashable, Sendable {
  case avatar
  case post
  case product
}
