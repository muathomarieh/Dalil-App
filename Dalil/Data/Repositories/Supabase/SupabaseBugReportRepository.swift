//
//  SupabaseBugReportRepository.swift
//  Dalil
//
//  Created by Muath Omarieh on 01/12/2026.
//

import Foundation
import Supabase

/// `bug_reports`: the caller inserts their own reports (RLS). More than 10 in 24 hours is refused
/// with `rate_limited` (`DataError.validation` with the server's message).
final class SupabaseBugReportRepository: BugReportRepositoryProtocol {

  // MARK: - Dependencies
  private let client: SupabaseClient

  // MARK: - Init
  init(client: SupabaseClient) {
    self.client = client
  }

  // MARK: - BugReportRepositoryProtocol

  func submit(_ draft: BugReportDraft) async throws {
    try await withDataErrors {
      try await client.from("bug_reports").insert(BugReportInsertRowDTO(draft), returning: .minimal).execute()
    }
  }
}
