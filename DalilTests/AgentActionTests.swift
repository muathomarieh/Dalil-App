//
//  AgentActionTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 22/12/2026.
//

import SwiftUI
import Testing
@testable import Dalil

/// What the app does when the user asks the guide for something: open a place, a screen or the post editor.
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
}
