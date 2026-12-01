//
//  ViewModelTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation
import Testing
@testable import Dalil

// MARK: - Community

@MainActor
struct CommunityViewModelTests {

  private func makePostService(_ store: InMemoryStore) -> PostService {
    PostService(repository: InMemoryPostRepository(store: store), uploads: InMemoryUploadRepository())
  }

  @Test func paginatesWithoutDuplicates() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let service = makePostService(store)
    for index in 0..<25 {
      _ = try await service.createPost(PostDraft(text: "Post \(index)", hashtags: [], category: .personal), images: [])
    }
    let viewModel = CommunityViewModel(postService: service)

    await viewModel.refresh()
    #expect(viewModel.posts.count == Page<Post>.defaultLimit)
    #expect(viewModel.hasMore)

    // Only the last loaded post triggers the next page.
    await viewModel.loadMoreIfNeeded(after: viewModel.posts[0])
    #expect(viewModel.posts.count == Page<Post>.defaultLimit)

    await viewModel.loadMoreIfNeeded(after: try #require(viewModel.posts.last))
    #expect(viewModel.posts.count == 27)
    #expect(!viewModel.hasMore)
    #expect(Set(viewModel.posts.map(\.id)).count == 27)

    await viewModel.loadMore()
    #expect(viewModel.posts.count == 27)
  }

  @Test func filtersByCategoryAndSearch() async {
    let viewModel = CommunityViewModel(postService: makePostService(SampleData.makeStore(signedIn: true)))

    await viewModel.refresh()
    #expect(viewModel.posts.count == 2)

    await viewModel.selectCategory(.adventure)
    #expect(viewModel.posts.map(\.id) == ["post-dead-sea"])

    await viewModel.selectCategory(.Trending)
    #expect(viewModel.posts.map(\.id) == ["post-treasury", "post-dead-sea"], "trending ranks the liked post first")

    viewModel.searchText = "#sunr"
    await viewModel.searchTextChanged()
    #expect(viewModel.posts.map(\.id) == ["post-treasury"], "hashtag prefix search")
    #expect(viewModel.activeQuery == "#sunr")
  }

  @Test func likeAppliesServerCount() async throws {
    let viewModel = CommunityViewModel(postService: makePostService(SampleData.makeStore(signedIn: true)))
    await viewModel.refresh()
    let post = try #require(viewModel.posts.first { $0.id == "post-dead-sea" })
    #expect(!post.likedByMe)

    await viewModel.toggleLike(post)
    let liked = try #require(viewModel.posts.first { $0.id == post.id })
    #expect(liked.likedByMe)
    #expect(liked.likesCount == 1)

    await viewModel.toggleLike(liked)
    let unliked = try #require(viewModel.posts.first { $0.id == post.id })
    #expect(!unliked.likedByMe)
    #expect(unliked.likesCount == 0)
    #expect(viewModel.errorMessage == nil)
  }

  @Test func likeIsOptimisticThenRolledBackOnFailure() async throws {
    let service = ControllablePostService(posts: SampleData.posts)
    let viewModel = CommunityViewModel(postService: service)
    await viewModel.refresh()
    let post = try #require(viewModel.posts.first)

    let task = Task { await viewModel.toggleLike(post) }
    await service.waitForLikeRequest()

    // Optimistic: flipped before the server answers.
    #expect(viewModel.posts[0].likedByMe)
    #expect(viewModel.posts[0].likesCount == post.likesCount + 1)

    // A second tap while the request is in flight is ignored.
    await viewModel.toggleLike(viewModel.posts[0])
    #expect(service.likeRequests == 1)

    service.finishLike(with: .failure(DataError.network))
    await task.value

    #expect(viewModel.posts[0].likedByMe == post.likedByMe)
    #expect(viewModel.posts[0].likesCount == post.likesCount)
    #expect(viewModel.errorMessage == DataError.network.errorDescription)
  }

  @Test func likeWithEndedSessionRollsBack() async throws {
    let viewModel = CommunityViewModel(postService: makePostService(SampleData.makeStore(signedIn: false)))
    await viewModel.refresh()
    let post = try #require(viewModel.posts.first { $0.id == "post-treasury" })

    await viewModel.toggleLike(post)

    let after = try #require(viewModel.posts.first { $0.id == post.id })
    #expect(after.likedByMe == post.likedByMe)
    #expect(after.likesCount == post.likesCount)
    #expect(viewModel.errorMessage == DataError.unauthorized.errorDescription)
  }

  @Test func onlyTheLatestCategoryResponseIsApplied() async throws {
    let service = OutOfOrderPostService()
    let viewModel = CommunityViewModel(postService: service)
    let food = SampleData.posts[0]
    let culture = SampleData.posts[1]

    let first = Task { await viewModel.selectCategory(.food) }
    await service.waitForCalls(1)
    let second = Task { await viewModel.selectCategory(.culture) }
    await service.waitForCalls(2)

    // The newer request answers first, the stale one last.
    service.resolve(1, with: [culture])
    await second.value
    service.resolve(0, with: [food], next: "stale-cursor")
    await first.value

    #expect(viewModel.selectedCategory == .culture)
    #expect(viewModel.posts.map(\.id) == [culture.id])
    #expect(!viewModel.hasMore, "the stale page's cursor is ignored too")
    #expect(!viewModel.isLoading)
  }

  @Test func staleSearchErrorIsIgnored() async throws {
    let service = OutOfOrderPostService()
    let viewModel = CommunityViewModel(postService: service)
    let post = SampleData.posts[0]

    viewModel.searchText = "pet"
    let first = Task { await viewModel.refresh() }
    await service.waitForCalls(1)
    viewModel.searchText = "petra"
    let second = Task { await viewModel.refresh() }
    await service.waitForCalls(2)

    service.resolve(1, with: [post])
    await second.value
    service.fail(0, with: DataError.server)
    await first.value

    #expect(viewModel.posts.map(\.id) == [post.id])
    #expect(viewModel.activeQuery == "petra")
    #expect(viewModel.errorMessage == nil)
    #expect(viewModel.loadError == nil)
  }

  @Test func loadMoreResultIsDroppedAfterARefresh() async throws {
    let service = OutOfOrderPostService()
    let viewModel = CommunityViewModel(postService: service)
    let firstPage = SampleData.posts[0]
    let fresh = SampleData.posts[1]

    let initial = Task { await viewModel.refresh() }
    await service.waitForCalls(1)
    service.resolve(0, with: [firstPage], next: "c1")
    await initial.value
    #expect(viewModel.hasMore)

    let more = Task { await viewModel.loadMore() }
    await service.waitForCalls(2)
    #expect(service.cursor(of: 1) == "c1")
    let category = Task { await viewModel.selectCategory(.culture) }
    await service.waitForCalls(3)

    service.resolve(2, with: [fresh])
    await category.value
    service.resolve(1, with: [firstPage, SampleData.posts[0]], next: "c2")
    await more.value

    #expect(viewModel.posts.map(\.id) == [fresh.id], "the old category's next page is not appended")
    #expect(!viewModel.hasMore)
    #expect(!viewModel.isLoadingMore)
  }

  @Test func firstPageFailureShowsRetryState() async {
    let service = ControllablePostService(posts: [])
    service.listError = DataError.server
    let viewModel = CommunityViewModel(postService: service)

    await viewModel.refresh()
    #expect(viewModel.loadError == DataError.server.errorDescription)

    service.listError = nil
    await viewModel.refresh()
    #expect(viewModel.loadError == nil)
  }
}

// MARK: - Add Post

@MainActor
struct AddPostViewModelTests {

  private func makeViewModel(signedIn: Bool = true) -> (AddPostViewModel, InMemoryStore) {
    let store = SampleData.makeStore(signedIn: signedIn)
    let service = PostService(repository: InMemoryPostRepository(store: store), uploads: InMemoryUploadRepository())
    let places = PlaceService(repository: InMemoryPlaceRepository(store: store))
    return (AddPostViewModel(postService: service, placeService: places), store)
  }

  @Test func canPostNeedsTextOrPhotoWithinLimit() {
    let (viewModel, _) = makeViewModel()
    #expect(!viewModel.canPost)

    viewModel.text = "   \n "
    #expect(!viewModel.canPost)

    viewModel.text = "Sunset at Wadi Rum"
    #expect(viewModel.canPost)

    viewModel.text = String(repeating: "a", count: PostDraft.maxTextLength + 1)
    #expect(!viewModel.canPost)
    #expect(viewModel.remainingCharacters == -1)

    viewModel.text = ""
    viewModel.addImages([ImageUpload(data: Data([1]), contentType: .jpeg)])
    #expect(viewModel.canPost)
  }

  @Test func capsImagesAndSkipsOversizePhotos() {
    let (viewModel, _) = makeViewModel()
    let small = ImageUpload(data: Data([1]), contentType: .jpeg)
    let huge = ImageUpload(data: Data(count: ImageUpload.maxBytes + 1), contentType: .jpeg)

    viewModel.addImages([small, huge, small])
    #expect(viewModel.images.count == 2)
    #expect(viewModel.errorMessage != nil)

    viewModel.addImages(Array(repeating: small, count: 5))
    #expect(viewModel.images.count == PostDraft.maxImages)
    #expect(viewModel.remainingImageSlots == 0)

    viewModel.removeImage(at: 0)
    viewModel.removeImage(at: 99)
    #expect(viewModel.images.count == PostDraft.maxImages - 1)
  }

  @Test func parsesUniqueHashtags() {
    let (viewModel, _) = makeViewModel()
    viewModel.text = "Dawn at #Petra with #petra friends #Wadi_Rum! #"
    #expect(viewModel.hashtags == ["Petra", "Wadi_Rum"])

    viewModel.text = "Hello"
    viewModel.insertHashtag()
    #expect(viewModel.text == "Hello #")
  }

  @Test func submitCreatesTrimmedPost() async throws {
    let (viewModel, store) = makeViewModel()
    viewModel.title = "  Treasury  "
    viewModel.text = " Worth the early start #petra "
    viewModel.setCustomLocation(" ")
    viewModel.category = .Historical

    let didPost = await viewModel.submit()

    #expect(didPost)
    #expect(!viewModel.isSubmitting)
    let post = try #require(store.posts.last)
    #expect(post.title == "Treasury")
    #expect(post.text == "Worth the early start #petra")
    #expect(post.hashtags == ["petra"])
    #expect(post.category == .historical)
    #expect(post.location == nil)
  }

  @Test func submitWithEndedSessionShowsMessage() async {
    let (viewModel, store) = makeViewModel(signedIn: false)
    let before = store.posts.count
    viewModel.text = "Hello Jordan"

    let didPost = await viewModel.submit()

    #expect(!didPost)
    #expect(viewModel.errorMessage == DataError.unauthorized.errorDescription)
    #expect(store.posts.count == before)
  }

  @Test func taggedPlaceLinksThePost() async throws {
    let (viewModel, store) = makeViewModel()
    let place = SampleData.places[0]
    viewModel.text = "Sunrise here"
    viewModel.tag(place)

    #expect(await viewModel.submit())
    let post = try #require(store.posts.last)
    #expect(post.placeId == place.id)
    #expect(post.location == place.name)
  }

  @Test func customLocationClearsTheTaggedPlace() {
    let (viewModel, _) = makeViewModel()
    viewModel.tag(SampleData.places[0])
    viewModel.setCustomLocation(" Rainbow Street ")

    #expect(viewModel.taggedPlace == nil)
    #expect(viewModel.location == "Rainbow Street")
  }

  @Test func invalidDraftIsNotSubmitted() async {
    let (viewModel, store) = makeViewModel()
    let before = store.posts.count

    #expect(await viewModel.submit() == false)
    #expect(store.posts.count == before)
  }
}

// MARK: - Details & Profile

@MainActor
struct DetailsAndProfileViewModelTests {

  @Test func detailsLoadsPlaceOrReportsMissing() async {
    let store = SampleData.makeStore(signedIn: false)
    let service = PlaceService(repository: InMemoryPlaceRepository(store: store))

    let details = DetailsViewModel(placeId: "petra", placeService: service)
    await details.load()
    #expect(details.place?.name == "Petra")
    #expect(details.errorMessage == nil)

    let missing = DetailsViewModel(placeId: "atlantis", placeService: service)
    await missing.load()
    #expect(missing.place == nil)
    #expect(missing.errorMessage == "This place is no longer available.")
  }

  @Test func profileLoadsAchievementsAndClampsProgress() async {
    let store = SampleData.makeStore(signedIn: true)
    let viewModel = ProfileViewModel(achievementService: AchievementService(repository: InMemoryAchievementRepository(store: store)))

    await viewModel.load()
    #expect(viewModel.allAchievements.count == 3)
    #expect(viewModel.earnedAchievements.map(\.id) == ["first-steps", "rose-city"])

    var stats = SampleData.traveler.stats
    #expect(stats.nextLevelXP == 400)
    #expect(viewModel.progress(for: stats) == 0.6)
    stats.currentXP = 10_000
    #expect(viewModel.progress(for: stats) == 1)
  }

  @Test func aiChatIgnoresBlankDrafts() {
    let viewModel = AIChatViewModel()
    viewModel.draft = "  "
    viewModel.send()
    #expect(viewModel.messages.isEmpty)

    viewModel.draft = "Where should I eat in Amman?"
    viewModel.send()
    #expect(viewModel.messages.count == 2)
    #expect(viewModel.messages[0].isFromCurrentUser)
    #expect(viewModel.draft.isEmpty)

    viewModel.startNewChat()
    #expect(viewModel.messages.isEmpty)
  }
}

// MARK: - Test Doubles

/// Post service whose like request can be held open, to observe the optimistic state.
@MainActor
private final class ControllablePostService: PostServiceProtocol {

  var posts: [Post]
  var listError: Error?
  private(set) var likeRequests = 0
  private var likeContinuation: CheckedContinuation<Result<PostLikeState, Error>, Never>?
  private var likeStarted: CheckedContinuation<Void, Never>?

  init(posts: [Post]) {
    self.posts = posts
  }

  func waitForLikeRequest() async {
    if likeContinuation != nil { return }
    await withCheckedContinuation { likeStarted = $0 }
  }

  func finishLike(with result: Result<PostLikeState, Error>) {
    likeContinuation?.resume(returning: result)
    likeContinuation = nil
  }

  func getPosts(_ filter: PostFilter, cursor: String?) async throws -> Page<Post> {
    if let listError { throw listError }
    return Page(items: posts, nextCursor: nil)
  }

  func setLiked(_ liked: Bool, postId: String) async throws -> PostLikeState {
    likeRequests += 1
    let result = await withCheckedContinuation { continuation in
      likeContinuation = continuation
      likeStarted?.resume()
      likeStarted = nil
    }
    return try result.get()
  }

  func getPost(id: String) async throws -> Post { throw DataError.notFound }
  func createPost(_ draft: PostDraft, images: [ImageUpload]) async throws -> Post { throw DataError.server }
  func updatePost(id: String, _ update: PostUpdate) async throws -> Post { throw DataError.server }
  func deletePost(id: String) async throws {}
}

/// `getPosts` suspends until the test resolves each call, in any order.
@MainActor
private final class OutOfOrderPostService: PostServiceProtocol {

  private var continuations: [CheckedContinuation<Page<Post>, Error>?] = []
  private var cursors: [String?] = []

  func waitForCalls(_ count: Int) async {
    while continuations.count < count { await Task.yield() }
  }

  func cursor(of call: Int) -> String? { cursors[call] }

  func resolve(_ call: Int, with posts: [Post], next: String? = nil) {
    continuations[call]?.resume(returning: Page(items: posts, nextCursor: next))
    continuations[call] = nil
  }

  func fail(_ call: Int, with error: Error) {
    continuations[call]?.resume(throwing: error)
    continuations[call] = nil
  }

  func getPosts(_ filter: PostFilter, cursor: String?) async throws -> Page<Post> {
    try await withCheckedThrowingContinuation { continuation in
      continuations.append(continuation)
      cursors.append(cursor)
    }
  }

  func getPost(id: String) async throws -> Post { throw DataError.notFound }
  func createPost(_ draft: PostDraft, images: [ImageUpload]) async throws -> Post { throw DataError.server }
  func updatePost(id: String, _ update: PostUpdate) async throws -> Post { throw DataError.server }
  func deletePost(id: String) async throws {}
  func setLiked(_ liked: Bool, postId: String) async throws -> PostLikeState { throw DataError.server }
}

// MARK: - Bug Report

@MainActor
struct BugReportViewModelTests {

  private let device = DeviceInfo(appVersion: "1.0 (1)", osVersion: "iOS 26.5", deviceModel: "iPhone18,1")

  private func makeViewModel(signedIn: Bool = true) -> (BugReportViewModel, InMemoryStore) {
    let store = SampleData.makeStore(signedIn: signedIn)
    let service = BugReportService(repository: InMemoryBugReportRepository(store: store))
    return (BugReportViewModel(bugReportService: service, device: device), store)
  }

  @Test func sendNeedsTitleAndDetailsWithinLimits() {
    let (viewModel, _) = makeViewModel()
    #expect(!viewModel.canSubmit)
    viewModel.title = "Map"
    viewModel.description = "   too short "
    #expect(!viewModel.canSubmit)
    viewModel.description = "The map freezes on Petra."
    #expect(viewModel.canSubmit)
    viewModel.description = String(repeating: "a", count: 2001)
    #expect(!viewModel.canSubmit)
  }

  @Test func submitSendsTrimmedReportWithDeviceDetails() async throws {
    let (viewModel, store) = makeViewModel()
    viewModel.category = .crash
    viewModel.title = "  App closes  "
    viewModel.description = "  It closes when I open the AR tour.  "

    await viewModel.submit()

    #expect(viewModel.didSubmit)
    #expect(viewModel.errorMessage == nil)
    let report = try #require(store.bugReports.last)
    #expect(report.userId == SampleData.traveler.id)
    #expect(report.draft.category == .crash)
    #expect(report.draft.title == "App closes")
    #expect(report.draft.description == "It closes when I open the AR tour.")
    #expect(report.draft.appVersion == "1.0 (1)")
    #expect(report.draft.osVersion == "iOS 26.5")
    #expect(report.draft.deviceModel == "iPhone18,1")
  }

  @Test func failedSubmitShowsMessageAndKeepsTheForm() async {
    let (viewModel, store) = makeViewModel(signedIn: false)
    viewModel.title = "Map freezes"
    viewModel.description = "The map freezes on Petra."

    await viewModel.submit()

    #expect(!viewModel.didSubmit)
    #expect(viewModel.errorMessage == DataError.unauthorized.errorDescription)
    #expect(viewModel.title == "Map freezes")
    #expect(store.bugReports.isEmpty)
  }
}
