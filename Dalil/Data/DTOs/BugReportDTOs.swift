//
//  BugReportDTOs.swift
//  Dalil
//
//  Created by Muath Omarieh on 01/12/2026.
//

import Foundation

/// `INSERT bug_reports` body. `user_id` and `status` come from their defaults (column grants).
nonisolated struct BugReportInsertRowDTO: Encodable, Sendable {
  let category: String
  let title: String
  let description: String
  let appVersion: String?
  let osVersion: String?
  let deviceModel: String?

  enum CodingKeys: String, CodingKey {
    case category, title, description
    case appVersion = "app_version"
    case osVersion = "os_version"
    case deviceModel = "device_model"
  }

  init(_ draft: BugReportDraft) {
    category = draft.category.rawValue
    title = draft.title
    description = draft.description
    appVersion = draft.appVersion
    osVersion = draft.osVersion
    deviceModel = draft.deviceModel
  }
}
