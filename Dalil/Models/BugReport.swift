//
//  BugReport.swift
//  Dalil
//
//  Created by Muath Omarieh on 01/12/2026.
//

import Foundation

/// What kind of problem the user is reporting (`bug_reports.category`).
nonisolated enum BugReportCategory: String, CaseIterable, Hashable, Sendable {
  case bug
  case crash
  case design
  case content
  case other

  var title: String {
    switch self {
    case .bug: String(localized: "Something doesn't work")
    case .crash: String(localized: "The app crashed")
    case .design: String(localized: "Looks wrong")
    case .content: String(localized: "Wrong information")
    case .other: String(localized: "Something else")
    }
  }

  var icon: String {
    switch self {
    case .bug: "ladybug"
    case .crash: "exclamationmark.triangle"
    case .design: "paintbrush"
    case .content: "text.badge.xmark"
    case .other: "ellipsis.bubble"
    }
  }
}

/// A report ready to send. The device fields let us reproduce the problem.
nonisolated struct BugReportDraft: Hashable, Sendable {
  var category: BugReportCategory
  var title: String
  var description: String
  var appVersion: String?
  var osVersion: String?
  var deviceModel: String?

  /// Same limits as the `bug_reports` check constraints.
  static let titleLength = 3...120
  static let descriptionLength = 10...2000
}
