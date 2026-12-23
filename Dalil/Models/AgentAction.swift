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
  case openScreen(AgentScreen)
  case draftPost(AgentPostDraft)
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
