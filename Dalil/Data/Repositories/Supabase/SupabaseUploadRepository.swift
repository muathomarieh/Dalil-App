//
//  SupabaseUploadRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase

/// API.md §6 replaced by direct Storage uploads to `<bucket>/<auth.uid()>/<uuid>.<ext>` (Storage RLS:
/// the first folder must be the caller's id). Returns the public URL; repositories store the path.
final class SupabaseUploadRepository: UploadRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient

  // MARK: - Init
  init(client: SupabaseClient) {
    self.client = client
  }

  // MARK: - UploadRepositoryProtocol

  func upload(_ image: ImageUpload, kind: UploadKind) async throws -> String {
    guard image.data.count <= ImageUpload.maxBytes else {
      throw DataError.validation(reason: "Images must be 10 MB or smaller.")
    }
    return try await withDataErrors {
      let userId = try await client.currentUserId()
      let path = "\(userId)/\(UUID().uuidString.lowercased()).\(Self.fileExtension(for: image.contentType))"
      let bucket = client.storage.from(StorageBucket.forUpload(kind).rawValue)
      try await bucket.upload(path, data: image.data, options: FileOptions(contentType: image.contentType.rawValue, upsert: false))
      return try bucket.getPublicURL(path: path).absoluteString
    }
  }

  // MARK: - Helpers

  private static func fileExtension(for type: ImageContentType) -> String {
    switch type {
    case .jpeg: return "jpg"
    case .png: return "png"
    case .heic: return "heic"
    }
  }
}
