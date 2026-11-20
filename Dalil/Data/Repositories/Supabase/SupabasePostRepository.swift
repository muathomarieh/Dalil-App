//
//  SupabasePostRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 20/11/2026.
//

import Foundation
import Supabase

/// API.md §4: `rpc/list_posts` (filters, search, newest / trending keyset), the `posts_feed` view
/// (one post), `posts` writes (column grants + RLS: author only) and `rpc/like_post` / `unlike_post`.
final class SupabasePostRepository: PostRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient
  private let media: StorageMedia

  // MARK: - Init
  init(client: SupabaseClient, media: StorageMedia) {
    self.client = client
    self.media = media
  }

  // MARK: - PostRepositoryProtocol

  func list(_ filter: PostFilter, cursor: String?, limit: Int) async throws -> Page<Post> {
    let after = try KeysetCursor.decode(PostsCursor.self, from: cursor)
    if let after, after.sort != filter.sort.rawValue {
      throw DataError.validation(reason: "This list is out of date. Pull to refresh.")
    }
    let params = ListPostsParamsDTO(
      pCategory: filter.category?.rawValue,
      pPlaceId: filter.placeId,
      pAuthorId: filter.authorId,
      pQ: filter.query?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
      pSort: filter.sort.rawValue,
      pLimit: KeysetPage.fetchLimit(limit),
      pCursorCreatedAt: after?.createdAt,
      pCursorId: after?.id,
      pCursorScore: after?.score,
      pWindowEnd: after?.windowEnd
    )
    return try await withDataErrors {
      let rows: [PostRowDTO] = try await client.rpc("list_posts", params: params).execute().value
      return try KeysetPage.make(rows: rows, limit: limit, cursor: { $0.cursor(sort: filter.sort) }) { try $0.toDomain(media: media) }
    }
  }

  func get(id: String) async throws -> Post {
    try await withDataErrors {
      let row: PostRowDTO = try await client.from("posts_feed").select().eq("id", value: id).single().execute().value
      return try row.toDomain(media: media)
    }
  }

  /// Inserts the row (normalisation and limits run in SQL), then reads it back as a feed row.
  func create(_ draft: PostDraft) async throws -> Post {
    let created: IdRowDTO = try await withDataErrors {
      try await client.from("posts").insert(PostInsertRowDTO(draft, media: media)).select("id").single().execute().value
    }
    return try await get(id: created.id)
  }

  /// Not the author → RLS matches no row → `DataError.notFound`.
  func update(id: String, _ update: PostUpdate) async throws -> Post {
    let row = PostUpdateRowDTO(update)
    guard !row.isEmpty else { return try await get(id: id) }
    _ = try await withDataErrors {
      try await client.from("posts").update(row).eq("id", value: id).select("id").single().execute().value as IdRowDTO
    }
    return try await get(id: id)
  }

  func delete(id: String) async throws {
    try await withDataErrors {
      try await client.from("posts").delete(returning: .minimal).eq("id", value: id).execute()
    }
  }

  func setLiked(_ liked: Bool, postId: String) async throws -> PostLikeState {
    try await withDataErrors {
      let rows: [LikeStateRowDTO] = try await client
        .rpc(liked ? "like_post" : "unlike_post", params: PostIdParamsDTO(pPostId: postId)).execute().value
      guard let state = rows.first else { throw DataError.notFound }
      return state.toDomain()
    }
  }
}
