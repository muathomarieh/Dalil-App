//
//  UserProfileTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 21/12/2026.
//

import Foundation
import Testing
@testable import Dalil

/// Opening another traveler's profile: their details, earned achievements, and posts.
@MainActor
struct UserProfileTests {

  private func makeViewModel(_ store: InMemoryStore, userId: String) -> UserProfileViewModel {
    UserProfileViewModel(
      userId: userId,
      userService: UserService(repository: InMemoryUserRepository(store: store), uploads: InMemoryUploadRepository()),
      achievementService: AchievementService(repository: InMemoryAchievementRepository(store: store)),
      postService: PostService(repository: InMemoryPostRepository(store: store), uploads: InMemoryUploadRepository())
    )
  }

  @Test func loadsAnotherTravelersProfileAchievementsAndPosts() async {
    let store = SampleData.makeStore(signedIn: true)
    let lina = SampleData.reviewers[0]
    store.earnedAchievementIds[lina.id] = ["first-steps"]
    // Lina writes a post; the traveler is the one looking.
    store.posts.append(Post(id: "post-lina", author: lina.summary, title: nil, text: "Jerash next!", hashtags: [],
                            category: .personal, placeId: nil, placeName: nil, location: nil, imageURLs: [],
                            likesCount: 0, likedByMe: false, createdAt: Date(), updatedAt: Date()))
    let viewModel = makeViewModel(store, userId: lina.id)

    await viewModel.load()
    #expect(viewModel.profile?.displayName == "Lina Haddad")
    #expect(viewModel.profile?.stats.level == lina.stats.level)
    #expect(viewModel.achievements.map(\.id) == ["first-steps"])
    #expect(viewModel.totalAchievements == store.achievements.count)
    #expect(viewModel.posts.map(\.id) == ["post-lina"])

    await viewModel.toggleLike(viewModel.posts[0])
    #expect(viewModel.posts[0].likedByMe)
    #expect(viewModel.posts[0].likesCount == 1)
  }

  @Test func unknownUserShowsAnError() async {
    let viewModel = makeViewModel(SampleData.makeStore(signedIn: true), userId: "nobody")
    await viewModel.load()
    #expect(viewModel.profile == nil)
    #expect(viewModel.loadError != nil)
  }

  @Test func profilesNeedASignedInUser() async {
    let viewModel = makeViewModel(SampleData.makeStore(signedIn: false), userId: SampleData.traveler.id)
    await viewModel.load()
    #expect(viewModel.profile == nil)
  }
}
