//
//  AgentAction.swift
//  Dalil
//
//  Created by Muath Omarieh on 22/12/2026.
//

import Foundation

/// Something the guide does in the app because the user asked for it. It only opens a screen or fills
/// in a draft; the user stays in charge of publishing, deleting and calling.
nonisolated enum AgentAction: Hashable, Sendable {
  case openPlace(id: String)
  /// The place's 3D model in augmented reality.
  case openAR(placeId: String)
  case openScreen(AgentScreen)
  case draftPost(AgentPostDraft)
  case draftReview(AgentReviewDraft)

  /// What this version of the app can perform (`actionsVersion` in `ai-chat`). 2 added review drafts,
  /// 3 the AR view.
  static let supportedVersion = 3

  /// The place whose page shows the result; `nil` when it isn't a place page.
  var placePageId: String? {
    switch self {
    case .openPlace(let id): id
    case .draftReview(let draft): draft.placeId
    case .openAR, .openScreen, .draftPost: nil
    }
  }
}

/// The screens the guide can open. Raw values are the server's (`ai-chat/actions.ts`).
nonisolated enum AgentScreen: String, CaseIterable, Hashable, Sendable {
  case home
  case community
  case profile
  case settings
  case emergency
  case reportProblem = "report_problem"
}

/// A community post written by the guide, for the user to review in the post editor.
nonisolated struct AgentPostDraft: Hashable, Sendable {
  var title: String?
  var text: String
  var category: PostCategory
  /// The Dalil place the post is about.
  var placeId: String?
}

/// The user's review of a place, written down by the guide for them to check in the review editor.
nonisolated struct AgentReviewDraft: Hashable, Sendable {
  var placeId: String
  /// Only when the user said how many stars; otherwise they pick them in the editor.
  var rating: Int?
  /// Empty when they only gave stars.
  var text: String
}
