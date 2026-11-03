//
//  APIPostRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

final class APIPostRepository: PostRepositoryProtocol {

  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func list(_ filter: PostFilter, cursor: String?, limit: Int) async throws -> Page<Post> {
    let endpoint = PostEndpoints.list(
      category: filter.category?.rawValue,
      placeId: filter.placeId,
      authorId: filter.authorId,
      query: filter.query,
      sort: filter.sort == .newest ? nil : filter.sort.rawValue,
      cursor: cursor,
      limit: limit
    )
    return try await client.send(endpoint).toDomain { $0.toDomain() }
  }

  func get(id: String) async throws -> Post {
    try await client.send(PostEndpoints.post(id: id)).toDomain()
  }

  func create(_ draft: PostDraft) async throws -> Post {
    try await client.send(PostEndpoints.create(CreatePostRequestDTO(draft))).toDomain()
  }

  func update(id: String, _ update: PostUpdate) async throws -> Post {
    try await client.send(PostEndpoints.update(id: id, UpdatePostRequestDTO(update))).toDomain()
  }

  func delete(id: String) async throws {
    _ = try await client.send(PostEndpoints.delete(id: id))
  }

  func setLiked(_ liked: Bool, postId: String) async throws -> PostLikeState {
    let endpoint = liked ? PostEndpoints.like(id: postId) : PostEndpoints.unlike(id: postId)
    return try await client.send(endpoint).toDomain()
  }
}
