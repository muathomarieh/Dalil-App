//
//  GamificationTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation
import Testing
@testable import Dalil

// MARK: - Photo Challenge Reward

@MainActor
struct PhotoChallengeRewardTests {

  private let photo = ImageUpload(data: Data([0xFF, 0xD8, 0xFF]), contentType: .jpeg)
  private var petra: Place { SampleData.places.first { $0.id == "petra" }! }

  @Test func aMatchClaimsTheXPForThisPlace() async {
    let challenge = FakePhotoChallengeService(.success(.fresh()))
    let viewModel = PhotoChallengeViewModel(place: petra, recognitionService: FakeLandmarkRecognitionService(.success(.of("petra", 0.9))),
                                            challengeService: challenge)

    await viewModel.submit(photo)

    #expect(viewModel.reward == .claimed(.fresh()))
    #expect(viewModel.didEarnXP)
    #expect(challenge.completedPlaceIds == ["petra"])
    #expect(viewModel.canShare, "sharing stays available as an optional extra")
  }

  @Test func aRepeatSaysAlreadyCompletedWithoutXP() async {
    let viewModel = PhotoChallengeViewModel(place: petra, recognitionService: FakeLandmarkRecognitionService(.success(.of("petra", 0.9))),
                                            challengeService: FakePhotoChallengeService(.success(.repeated)))

    await viewModel.submit(photo)

    #expect(viewModel.reward == .claimed(.repeated))
    #expect(!viewModel.didEarnXP)
  }

  @Test func noClaimWithoutAMatch() async {
    let challenge = FakePhotoChallengeService()
    let viewModel = PhotoChallengeViewModel(place: petra, recognitionService: FakeLandmarkRecognitionService(.success(.of("qasr-kharana", 0.9))),
                                            challengeService: challenge)

    await viewModel.submit(photo)

    #expect(viewModel.phase == .mismatch)
    #expect(viewModel.reward == .none)
    #expect(challenge.completedPlaceIds.isEmpty)
  }

  @Test func aFailedClaimCanBeRetriedAndResetClearsIt() async {
    let challenge = FakePhotoChallengeService(.failure(DataError.network), .success(.fresh()))
    let viewModel = PhotoChallengeViewModel(place: petra, recognitionService: FakeLandmarkRecognitionService(.success(.of("petra", 0.9))),
                                            challengeService: challenge)

    await viewModel.submit(photo)
    #expect(viewModel.reward == .failed(message: DataError.network.localizedDescription))

    await viewModel.claimReward()
    #expect(viewModel.didEarnXP)

    viewModel.reset()
    #expect(viewModel.reward == .none)
  }

  @Test func inMemoryARViewGrantsARExplorerOnce() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let repository = InMemoryARExperienceRepository(store: store)
    let travelerId = SampleData.traveler.id

    #expect(try await repository.recordView(experienceId: "petra-treasury"))
    #expect(store.users[travelerId]?.stats.currentXP == 290)
    #expect(try await !repository.recordView(experienceId: "qusayr-amra"))
    #expect(store.users[travelerId]?.stats.currentXP == 290)
    await #expect(throws: DataError.notFound) { try await repository.recordView(experienceId: "missing") }
  }

  @Test func inMemoryRepositoryPaysOncePerPlaceAndGrantsTheBonuses() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let repository = InMemoryPhotoChallengeRepository(store: store)
    let travelerId = SampleData.traveler.id
    #expect(store.users[travelerId]?.stats.currentXP == 240)

    let first = try await repository.complete(placeId: "petra")
    #expect(!first.alreadyCompleted && first.xpAwarded == 50 && first.unlockedAchievements.isEmpty)
    #expect(store.users[travelerId]?.stats.currentXP == 290)

    let again = try await repository.complete(placeId: "petra")
    #expect(again.alreadyCompleted && again.xpAwarded == 0 && again.completedAt == first.completedAt)
    #expect(store.users[travelerId]?.stats.currentXP == 290)

    _ = try await repository.complete(placeId: "qusayr-amra")
    let third = try await repository.complete(placeId: "qasr-kharana")
    #expect(third.xpAwarded == 50)
    #expect(third.unlockedAchievements.map(\.id) == ["photo-challenge-all", "level-5"])
    // 240 + 3 × 50 + 150 = 540 → level 5 → +100 = 640, level 6.
    #expect(store.users[travelerId]?.stats == UserStats(level: 6, currentXP: 640, nextLevelXP: 700, currentTitle: "Beginner Explorer",
                                                         stampsCollected: 4, placesVisited: 6))

    await #expect(throws: DataError.notFound) { try await repository.complete(placeId: "atlantis") }
  }
}

// MARK: - Reviews

@MainActor
struct ReviewTests {

  private func makeService(_ store: InMemoryStore) -> ReviewService {
    ReviewService(repository: InMemoryReviewRepository(store: store))
  }

  @Test func serviceValidatesTrimsAndPicksCreateOrUpdate() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let service = makeService(store)

    await #expect(throws: DataError.validation(reason: "Pick a rating from 1 to 5 stars.")) {
      try await service.saveReview(placeId: "petra", ReviewDraft(rating: 0, text: ""), existing: nil)
    }
    await #expect(throws: DataError.validation(reason: "Reviews can be at most 500 characters.")) {
      try await service.saveReview(placeId: "petra", ReviewDraft(rating: 3, text: String(repeating: "a", count: 501)), existing: nil)
    }

    let created = try await service.saveReview(placeId: "petra", ReviewDraft(rating: 3, text: "  Busy at noon.  "), existing: nil)
    #expect(created.text == "Busy at noon.")
    #expect(created.author.id == SampleData.traveler.id)

    let edited = try await service.saveReview(placeId: "petra", ReviewDraft(rating: 5, text: "Better at sunset."), existing: created)
    #expect(edited.id == created.id && edited.rating == 5)

    await #expect(throws: DataError.validation(reason: "You already reviewed this place. Pull to refresh and edit your review.")) {
      try await service.saveReview(placeId: "petra", ReviewDraft(rating: 4, text: ""), existing: nil)
    }
  }

  @Test func inMemoryRepositoryKeepsTheRatingDerivedAndGrantsAchievements() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let repository = InMemoryReviewRepository(store: store)
    let petra = { store.places.first { $0.id == "petra" }! }
    #expect(petra().rating == 4.5 && petra().reviewCount == 2)

    let mine = try await repository.create(placeId: "petra", ReviewDraft(rating: 3, text: ""))
    #expect(petra().rating == 4 && petra().reviewCount == 3)
    #expect(store.earnedAchievementIds[SampleData.traveler.id]?.contains("first-review") == true)
    #expect(store.users[SampleData.traveler.id]?.stats.currentXP == 290)

    _ = try await repository.update(id: mine.id, ReviewDraft(rating: 4, text: "Good"))
    #expect(petra().rating == 4.33)

    await #expect(throws: DataError.notFound, "someone else's review") {
      try await repository.update(id: "review-petra-lina", ReviewDraft(rating: 1, text: ""))
    }

    _ = try await repository.create(placeId: "qusayr-amra", ReviewDraft(rating: 5, text: ""))
    _ = try await repository.create(placeId: "qasr-kharana", ReviewDraft(rating: 5, text: ""))
    #expect(store.earnedAchievementIds[SampleData.traveler.id]?.contains("review-all-places") == true)

    try await repository.delete(id: mine.id)
    #expect(petra().rating == 4.5 && petra().reviewCount == 2)
    #expect(store.earnedAchievementIds[SampleData.traveler.id]?.contains("first-review") == true, "deleting keeps the badge")
  }

  @Test func viewModelSeparatesMyReviewAndPages() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let author = SampleData.reviewers[1].summary
    store.reviews += (0..<25).map { index in
      Review(id: "bulk-\(index)", placeId: "qusayr-amra", author: author, rating: 4, text: "",
             createdAt: Date(timeIntervalSince1970: Double(1_800_000_000 + index)), updatedAt: Date())
    }
    store.reviews.append(Review(id: "mine", placeId: "qusayr-amra", author: SampleData.traveler.summary, rating: 2, text: "Hot",
                                createdAt: Date(timeIntervalSince1970: 1_900_000_000), updatedAt: Date()))
    let viewModel = ReviewsViewModel(placeId: "qusayr-amra", reviewService: makeService(store))

    await viewModel.load()
    #expect(viewModel.myReview?.id == "mine")
    #expect(viewModel.reviews.count == 19, "first page of 20 minus my own review")
    #expect(viewModel.hasMore)

    await viewModel.loadMore()
    #expect(viewModel.reviews.count == 25)
    #expect(!viewModel.hasMore)
    #expect(viewModel.reviews.first?.id == "bulk-24", "newest first")

    viewModel.startWriting()
    #expect(viewModel.isEditorPresented)
    #expect(viewModel.draft == ReviewDraft(rating: 2, text: "Hot"))
  }

  @Test func viewModelWritesDeletesAndRefreshesTheRating() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let details = DetailsViewModel(placeId: "qusayr-amra", placeService: PlaceService(repository: InMemoryPlaceRepository(store: store)),
                                   reviewService: makeService(store))
    await details.load()
    let reviews = details.reviews

    await reviews.load()
    #expect(reviews.isEmpty)

    reviews.startWriting()
    #expect(reviews.draft == ReviewDraft(rating: 0, text: ""))
    #expect(!reviews.canSave)
    reviews.draft = ReviewDraft(rating: 4, text: "Look up at the dome.")
    #expect(await reviews.save())
    #expect(!reviews.isEditorPresented)
    #expect(reviews.myReview?.rating == 4)
    #expect(details.place?.rating == 4 && details.place?.reviewCount == 1)

    reviews.draft.text = String(repeating: "a", count: 501)
    #expect(!reviews.canSave)

    await reviews.deleteMyReview()
    #expect(reviews.myReview == nil)
    #expect(reviews.isEmpty)
    #expect(details.place?.rating == 0 && details.place?.reviewCount == 0)
  }
}

// MARK: - Mappers

struct GamificationMapperTests {

  private let decoder = JSONCoding.makeDecoder()

  @Test func mapsAReviewRowWithItsAuthor() throws {
    let row = try decoder.decode(ReviewRowDTO.self, from: Data(Fixtures.review().utf8))
    let review = try row.toDomain(media: Fixtures.media)

    #expect(review.author == UserSummary(
      id: Fixtures.userId, displayName: "Sara",
      avatarURL: "https://proj.supabase.co/storage/v1/object/public/avatars/\(Fixtures.userId)/me.jpg", level: 4
    ))
    #expect(review.rating == 4 && review.text == "Worth the walk")
    #expect(row.cursor == CreatedAtCursor(createdAt: "2026-12-04T09:30:00.654321Z", id: row.id), "microseconds kept for the keyset")
  }

  @Test func mapsThePhotoChallengeResult() throws {
    let reward = try decoder.decode(PhotoChallengeResultDTO.self, from: Data(Fixtures.photoChallengeResult.utf8)).toDomain()

    #expect(!reward.alreadyCompleted)
    #expect(reward.xpAwarded == 50)
    #expect(reward.unlockedAchievements.map(\.title) == ["Through the Lens"])
    #expect(reward.unlockedAchievements.first?.rarity == .rare)
    #expect(abs(reward.completedAt.timeIntervalSince1970 - 1_796_376_600.123) < 0.001)
  }

  @Test func reviewWritesSendOnlyGrantedColumns() throws {
    let insert = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(
      ReviewInsertRowDTO(placeId: "p", draft: ReviewDraft(rating: 5, text: "x")))) as? [String: Any])
    #expect(Set(insert.keys) == ["place_id", "rating", "text"])
    let update = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(
      ReviewUpdateRowDTO(ReviewDraft(rating: 5, text: "x")))) as? [String: Any])
    #expect(Set(update.keys) == ["rating", "text"])
  }
}
