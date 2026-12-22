//
//  SupabasePostCommentRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 21/12/2026.
//

import Foundation
import Supabase

/// Post comments: the `post_comments_feed` view (keyset on `created_at asc, id asc`) and
/// `post_comments` writes (column grants + RLS). `posts.comments_count` follows by trigger.
final class SupabasePostCommentRepository: PostCommentRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient
  private let media: StorageMedia

  // MARK: - Init
  init(client: SupabaseClient, media: StorageMedia) {
    self.client = client
    self.media = media
  }

  // MARK: - PostCommentRepositoryProtocol

  func list(postId: String, cursor: String?, limit: Int) async throws -> Page<PostComment> {
    let after = try KeysetCursor.decode(CreatedAtCursor.self, from: cursor)
    return try await withDataErrors {
      var request = client.from("post_comments_feed").select(PostCommentRowDTO.columns).eq("post_id", value: postId)
      if let after {
        let value = "\"\(after.createdAt)\""
        request = request.or("created_at.gt.\(value),and(created_at.eq.\(value),id.gt.\(after.id))")
      }
      let rows: [PostCommentRowDTO] = try await request
        .order("created_at", ascending: true).order("id", ascending: true)
        .limit(KeysetPage.fetchLimit(limit)).execute().value
      return try KeysetPage.make(rows: rows, limit: limit, cursor: \.cursor) { try $0.toDomain(media: media) }
    }
  }

  /// A deleted post fails the foreign key (`23503`), which arrives as `DataError.validation`; it is
  /// reported as `.notFound` so the service can say the post is gone.
  func create(postId: String, text: String) async throws -> PostComment {
    let created: IdRowDTO
    do {
      created = try await withDataErrors {
        try await client.from("post_comments").insert(PostCommentInsertRowDTO(postId: postId, text: text))
          .select("id").single().execute().value
      }
    } catch DataError.validation(let reason) where reason.contains("post_comments_post_id_fkey") {
      throw DataError.notFound
    }
    return try await withDataErrors {
      let row: PostCommentRowDTO = try await client.from("post_comments_feed").select(PostCommentRowDTO.columns)
        .eq("id", value: created.id).single().execute().value
      return try row.toDomain(media: media)
    }
  }

  /// RLS lets the comment's author, the post's author and admins delete; for anyone else no row
  /// matches, which is reported as `DataError.notFound`.
  func delete(id: String) async throws {
    let deleted: [IdRowDTO] = try await withDataErrors {
      try await client.from("post_comments").delete(returning: .representation).eq("id", value: id)
        .select("id").execute().value
    }
    if deleted.isEmpty { throw DataError.notFound }
  }
}
