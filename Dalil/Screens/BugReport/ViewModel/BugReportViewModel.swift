//
//  BugReportViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 01/12/2026.
//

import Foundation

@MainActor
@Observable
final class BugReportViewModel {

  // MARK: - Properties
  var category: BugReportCategory = .bug
  var title = ""
  var description = ""

  private(set) var isSubmitting = false
  private(set) var didSubmit = false
  var errorMessage: String?

  /// Shown under the form so the user knows what is sent with the report.
  let device: DeviceInfo

  /// Mirrors `BugReportService` validation so Send only enables when the report would be accepted.
  var canSubmit: Bool {
    !isSubmitting &&
    BugReportDraft.titleLength.contains(trimmed(title).count) &&
    BugReportDraft.descriptionLength.contains(trimmed(description).count)
  }

  var remainingCharacters: Int {
    BugReportDraft.descriptionLength.upperBound - description.count
  }

  // MARK: - Dependencies
  private let bugReportService: BugReportServiceProtocol

  // MARK: - Init
  init(bugReportService: BugReportServiceProtocol, device: DeviceInfo) {
    self.bugReportService = bugReportService
    self.device = device
  }

  // MARK: - Actions

  func submit() async {
    guard canSubmit else { return }
    isSubmitting = true
    errorMessage = nil
    defer { isSubmitting = false }

    let draft = BugReportDraft(
      category: category,
      title: title,
      description: description,
      appVersion: device.appVersion,
      osVersion: device.osVersion,
      deviceModel: device.deviceModel
    )
    do {
      try await bugReportService.submit(draft)
      didSubmit = true
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  // MARK: - Helpers
  private func trimmed(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}
