//
//  PostCommentTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 21/12/2026.
//

import Foundation
import Supabase
import Testing
@testable import Dalil

/// Post comments: the service rules, the in-memory repository (mirrors the RLS rules of
/// `20261221000100_post_comments.sql`), the comments sheet's view model and the Supabase repository.
@MainActor
struct PostCommentTests {

  // MARK: - Helpers

  private let media = StorageMedia(projectURL: URL(string: "https://proj.supabase.co")!)

  private func makeService(_ store: InMemoryStore) -> PostCommentService {
    PostCommentService(repository: InMemoryPostCommentRepository(store: store))
  }

  private func signIn(_ store: InMemoryStore, as user: UserModel) {
    store.users[user.id] = user
    store.currentUserId = user.id
  }

  private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
  }

  private static let commentJSON = """
  { "id": "6b1f0c2e-1d4a-4f7e-9b0a-2c3d4e5f6a70", "post_id": "c5a0f6c2-8a3e-4c43-9a55-5a8e8f0e3b11",
    "author_id": "\(Fixtures.userId)", "author_display_name": "Sara", "author_avatar_path": "\(Fixtures.userId)/me.jpg",
    "author_level": 4, "text": "Where is this?", "created_at": "2026-12-21T09:00:00.123456+00:00" }
  """

  // MARK: - Service

  @Test func addCommentTrimsAndValidates() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let service = makeService(store)

    await #expect(throws: DataError.validation(reason: "Write a comment first.")) {
      try await service.addComment(postId: "post-kharana", text: "  \n ")
    }
    await #expect(throws: DataError.validation(reason: "Comments can be at most 500 characters.")) {
      try await service.addComment(postId: "post-kharana", text: String(repeating: "a", count: 501))
    }
    await #expect(throws: DataError.validation(reason: "This post was deleted.")) {
      try await service.addComment(postId: "no-such-post", text: "Hello")
    }

    let comment = try await service.addComment(postId: "post-kharana", text: "  Beautiful!  ")
    #expect(comment.text == "Beautiful!")
    #expect(comment.author.id == SampleData.traveler.id)
    #expect(store.view(of: store.posts.first { $0.id == "post-kharana" }!).commentsCount == 1)
  }

  // MARK: - In-memory repository

  @Test func threadIsOldestFirstAndPaged() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let author = SampleData.reviewers[1].summary
    store.comments = (0..<25).map { index in
      PostComment(id: String(format: "c-%02d", index), postId: "post-kharana", author: author, text: "#\(index)",
                  createdAt: Date(timeIntervalSince1970: 1_000 + Double(index)))
    }
    let service = makeService(store)

    let first = try await service.getComments(postId: "post-kharana", cursor: nil)
    #expect(first.items.first?.id == "c-00")
    #expect(first.items.count == Page<PostComment>.defaultLimit)
    let second = try await service.getComments(postId: "post-kharana", cursor: first.nextCursor)
    #expect(second.items.last?.id == "c-24")
    #expect(second.nextCursor == nil)
  }

  @Test func deleteIsForTheCommentAuthorOrThePostAuthor() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let lina = SampleData.reviewers[0]
    let omar = SampleData.reviewers[1]
    let service = makeService(store)

    // Omar wrote neither the comment nor the post (the traveler's).
    signIn(store, as: omar)
    await #expect(throws: DataError.notFound) {
      try await service.deleteComment(id: "comment-treasury-lina")
    }
    let omarsComment = try await service.addComment(postId: "post-treasury", text: "Mine")
    try await service.deleteComment(id: omarsComment.id)

    // The traveler wrote the post, so they may remove Lina's comment on it.
    signIn(store, as: SampleData.traveler)
    try await service.deleteComment(id: "comment-treasury-lina")
    #expect(!store.comments.contains { $0.id == "comment-treasury-lina" })

    // Lina can delete her own comment anywhere, but not the author's reply.
    signIn(store, as: lina)
    await #expect(throws: DataError.notFound) {
      try await service.deleteComment(id: "comment-treasury-reply")
    }
  }

  @Test func deletingThePostRemovesItsComments() async throws {
    let store = SampleData.makeStore(signedIn: true)
    try await InMemoryPostRepository(store: store).delete(id: "post-treasury")
    #expect(!store.comments.contains { $0.postId == "post-treasury" })
  }

  @Test func feedPostsCarryTheCommentCount() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let page = try await InMemoryPostRepository(store: store).list(.feed, cursor: nil, limit: 20)
    #expect(page.items.first { $0.id == "post-treasury" }?.commentsCount == 2)
    #expect(page.items.first { $0.id == "post-kharana" }?.commentsCount == 0)
  }

  // MARK: - View model

  @Test func sheetLoadsSendsAndDeletesAndReportsTheCount() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let post = store.view(of: store.posts.first { $0.id == "post-treasury" }!)
    let viewModel = PostCommentsViewModel(post: post, currentUserId: SampleData.traveler.id, commentService: makeService(store))
    var reported: [Int] = []
    viewModel.onCountChange = { reported.append($0) }

    await viewModel.load()
    #expect(viewModel.comments.map(\.id) == ["comment-treasury-lina", "comment-treasury-reply"])
    #expect(viewModel.commentsCount == 2)
    // The traveler wrote the post: every comment on it may be deleted.
    #expect(viewModel.comments.allSatisfy(viewModel.canDelete))
    #expect(viewModel.isMine(viewModel.comments[1]))
    #expect(!viewModel.isMine(viewModel.comments[0]))

    #expect(!viewModel.canSend)
    viewModel.draft = "  Thanks, Lina!  "
    #expect(viewModel.canSend)
    #expect(await viewModel.send())
    #expect(viewModel.draft.isEmpty)
    #expect(viewModel.comments.last?.text == "Thanks, Lina!")
    #expect(viewModel.commentsCount == 3)

    await viewModel.delete(viewModel.comments[0])
    #expect(viewModel.comments.count == 2)
    #expect(reported == [3, 2])
  }

  @Test func othersCannotDeleteOnSomeoneElsesPost() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let omar = SampleData.reviewers[1]
    signIn(store, as: omar)
    let post = store.view(of: store.posts.first { $0.id == "post-treasury" }!)
    let viewModel = PostCommentsViewModel(post: post, currentUserId: omar.id, commentService: makeService(store))
    await viewModel.load()
    #expect(!viewModel.comments.contains(where: viewModel.canDelete))
  }

  @Test func sentCommentStaysVisibleBeforeTheLastPageLoads() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let author = SampleData.reviewers[1].summary
    store.comments = (0..<25).map { index in
      PostComment(id: String(format: "c-%02d", index), postId: "post-kharana", author: author, text: "#\(index)",
                  createdAt: Date(timeIntervalSince1970: 1_000 + Double(index)))
    }
    let post = store.view(of: store.posts.first { $0.id == "post-kharana" }!)
    let viewModel = PostCommentsViewModel(post: post, currentUserId: SampleData.traveler.id, commentService: makeService(store))
    await viewModel.load()
    #expect(viewModel.hasMore)

    viewModel.draft = "Newest"
    #expect(await viewModel.send())
    #expect(viewModel.comments.last?.text == "Newest")

    // The next page brings the remaining comments and the sent one: shown once, still last.
    await viewModel.loadMoreIfNeeded(after: try #require(viewModel.comments.last))
    #expect(viewModel.comments.count == 26)
    #expect(viewModel.comments.last?.text == "Newest")
    #expect(Set(viewModel.comments.map(\.id)).count == 26)
  }

  // MARK: - Mapping

  @Test func mapsCommentRowsAndPostCounts() throws {
    let comment = try decode(PostCommentRowDTO.self, Self.commentJSON).toDomain(media: media)
    #expect(comment.postId == "c5a0f6c2-8a3e-4c43-9a55-5a8e8f0e3b11")
    #expect(comment.author.displayName == "Sara")
    #expect(comment.author.avatarURL == "https://proj.supabase.co/storage/v1/object/public/avatars/\(Fixtures.userId)/me.jpg")
    #expect(comment.text == "Where is this?")

    #expect(try decode(PostRowDTO.self, Fixtures.post(commentsCount: 3)).toDomain(media: media).commentsCount == 3)
    // An older backend without the column still decodes.
    #expect(try decode(PostRowDTO.self, Fixtures.post()).toDomain(media: media).commentsCount == 0)
  }

  // MARK: - Supabase repository

  private func makeRepository(handler: @escaping StubURLProtocol.Handler) -> SupabasePostCommentRepository {
    let (session, baseURL) = StubURLProtocol.make(handler: handler)
    let client = SupabaseClientFactory.make(
      SupabaseConfig(url: baseURL, publishableKey: "publishable-key"),
      authStorage: InMemoryAuthStorage(), session: session, autoRefreshToken: false
    )
    return SupabasePostCommentRepository(client: client, media: StorageMedia(projectURL: baseURL))
  }

  private nonisolated static func query(_ request: URLRequest) -> [String: String] {
    let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
    return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { "\($0)&\($1)" })
  }

  @Test func listReadsTheFeedOldestFirstWithAKeysetCursor() async throws {
    let calls = Counter()
    let repository = makeRepository { request in
      #expect(request.url?.path() == "/rest/v1/post_comments_feed")
      let query = Self.query(request)
      #expect(query["post_id"] == "eq.c5a0f6c2-8a3e-4c43-9a55-5a8e8f0e3b11")
      #expect(query["order"] == "created_at.asc.nullslast,id.asc.nullslast")
      #expect(query["limit"] == "3", "one probe row more than the page")
      calls.increment()
      if calls.count == 1 {
        #expect(query["or"] == nil)
        return .json(200, "[\(Self.commentJSON),\(Self.commentJSON),\(Self.commentJSON)]")
      }
      #expect(query["or"] == #"(created_at.gt."2026-12-21T09:00:00.123456Z",and(created_at.eq."2026-12-21T09:00:00.123456Z",id.gt.6b1f0c2e-1d4a-4f7e-9b0a-2c3d4e5f6a70))"#)
      return .json(200, "[\(Self.commentJSON)]")
    }

    let first = try await repository.list(postId: "c5a0f6c2-8a3e-4c43-9a55-5a8e8f0e3b11", cursor: nil, limit: 2)
    #expect(first.items.count == 2)
    let second = try await repository.list(postId: "c5a0f6c2-8a3e-4c43-9a55-5a8e8f0e3b11", cursor: try #require(first.nextCursor), limit: 2)
    #expect(second.items.count == 1)
    #expect(second.nextCursor == nil)
  }

  @Test func deleteThatMatchesNoRowIsNotFound() async {
    let repository = makeRepository { request in
      #expect(request.httpMethod == "DELETE")
      #expect(request.url?.path() == "/rest/v1/post_comments")
      #expect(Self.query(request)["id"] == "eq.6b1f0c2e-1d4a-4f7e-9b0a-2c3d4e5f6a70")
      return .json(200, "[]")
    }
    await #expect(throws: DataError.notFound) {
      try await repository.delete(id: "6b1f0c2e-1d4a-4f7e-9b0a-2c3d4e5f6a70")
    }
  }

  @Test func commentOnADeletedPostIsNotFound() async {
    let repository = makeRepository { _ in
      .json(409, #"{ "code": "23503", "details": "Key (post_id)=(x) is not present in table \"posts\".", "hint": null, "message": "insert or update on table \"post_comments\" violates foreign key constraint \"post_comments_post_id_fkey\"" }"#)
    }
    await #expect(throws: DataError.notFound) {
      try await repository.create(postId: "x", text: "Hello")
    }
  }
}
