//
//  AgentActionTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 22/12/2026.
//

import SwiftUI
import Testing
@testable import Dalil

/// What the app does when the user asks the guide for something: open a place, a screen, the post editor or the
/// review editor.
@MainActor
struct AgentActionTests {

  private func makeAppViewModel() async -> AppViewModel {
    let store = SampleData.makeStore(signedIn: true)
    let viewModel = AppViewModel(authService: InMemoryAuthService(store: store),
                                 userService: UserService(repository: InMemoryUserRepository(store: store), uploads: InMemoryUploadRepository()),
                                 achievementService: AchievementService(repository: InMemoryAchievementRepository(store: store)))
    while viewModel.user == nil { await Task.yield() }
    return viewModel
  }

  @Test func opensAPlaceUnlessItIsAlreadyOnScreen() async {
    let viewModel = await makeAppViewModel()
    viewModel.perform(.openPlace(id: "petra"), visiblePlaceId: "petra")
    #expect(viewModel.router.path.isEmpty)
    viewModel.perform(.openPlace(id: "petra"))
    #expect(viewModel.router.path.count == 1)
  }

  @Test func opensScreens() async {
    let viewModel = await makeAppViewModel()
    viewModel.perform(.openScreen(.settings))
    viewModel.perform(.openScreen(.emergency))
    viewModel.perform(.openScreen(.reportProblem))
    #expect(viewModel.router.path.count == 3)

    // Tabs are at the root.
    viewModel.perform(.openScreen(.community))
    #expect(viewModel.router.path.isEmpty)
    #expect(viewModel.selectedTap == .community)
  }

  @Test func aNewDraftReusesTheOpenPostEditor() async {
    let viewModel = await makeAppViewModel()
    let first = AgentPostDraft(text: "The Siq at dawn.", category: .adventure)
    viewModel.perform(.draftPost(first))
    #expect(viewModel.router.path.count == 1)
    #expect(viewModel.router.isPostEditorOnTop)
    #expect(viewModel.takePostDraft() == first)
    #expect(viewModel.takePostDraft() == nil)

    viewModel.perform(.draftPost(AgentPostDraft(text: "Dawn.", category: .adventure)))
    #expect(viewModel.router.path.count == 1, "the open editor is filled in again")

    // Closed with a back swipe, then something else on top: a new editor opens.
    viewModel.router.path.removeLast()
    #expect(!viewModel.router.isPostEditorOnTop)
    viewModel.router.push(.settings)
    #expect(!viewModel.router.isPostEditorOnTop)
    viewModel.perform(.draftPost(first))
    #expect(viewModel.router.path.count == 2)
  }

  // MARK: - AR

  @Test func theARViewOpensOverItsPlace() async {
    let viewModel = await makeAppViewModel()
    viewModel.perform(.openAR(placeId: "petra"))
    #expect(viewModel.router.path.count == 2, "leaving AR shows the place's page")

    viewModel.router.path.removeLast()
    viewModel.perform(.openAR(placeId: "petra"), visiblePlaceId: "petra")
    #expect(viewModel.router.path.count == 2, "the page is already on screen")
  }

  // MARK: - Reviews

  private func makeReviews() -> ReviewsViewModel {
    let store = SampleData.makeStore(signedIn: true)
    return ReviewsViewModel(placeId: "petra", reviewService: ReviewService(repository: InMemoryReviewRepository(store: store)))
  }

  @Test func aReviewOpensItsPlaceAndIsTakenOnlyThere() async {
    let viewModel = await makeAppViewModel()
    let draft = AgentReviewDraft(placeId: "petra", rating: 4, text: "Quiet.")
    viewModel.perform(.draftReview(draft), visiblePlaceId: "qusayr-amra")
    #expect(viewModel.router.path.count == 1)
    #expect(viewModel.takeReviewDraft(placeId: "qusayr-amra") == nil)
    #expect(viewModel.takeReviewDraft(placeId: "petra") == draft)
    #expect(viewModel.takeReviewDraft(placeId: "petra") == nil)

    viewModel.perform(.draftReview(draft), visiblePlaceId: "petra")
    #expect(viewModel.router.path.count == 1, "the page is already on screen")
  }

  @Test func aReviewDraftFillsTheEditorAndIsNotSaved() async {
    let reviews = makeReviews()
    await reviews.startWriting(from: AgentReviewDraft(placeId: "petra", rating: nil, text: "The Siq was quiet."))
    #expect(reviews.isEditorPresented)
    #expect(reviews.draft == ReviewDraft(rating: 0, text: "The Siq was quiet."))
    #expect(!reviews.canSave, "the user still picks the stars")
    #expect(reviews.myReview == nil)

    // "Give it 4 stars" while the editor is open keeps the text, edits included.
    reviews.draft.text = "The Siq was very quiet."
    await reviews.startWriting(from: AgentReviewDraft(placeId: "petra", rating: 4, text: ""))
    #expect(reviews.draft == ReviewDraft(rating: 4, text: "The Siq was very quiet."))
    #expect(reviews.canSave)
  }

  @Test func aReviewDraftChangesTheReviewTheUserAlreadyHas() async {
    let reviews = makeReviews()
    await reviews.load()
    reviews.draft = ReviewDraft(rating: 3, text: "Busy at noon.")
    #expect(await reviews.save())

    await reviews.startWriting(from: AgentReviewDraft(placeId: "petra", rating: 5, text: ""))
    #expect(reviews.draft == ReviewDraft(rating: 5, text: "Busy at noon."))
    #expect(reviews.myReview?.rating == 3, "nothing changes until the user taps Save")
  }
}
