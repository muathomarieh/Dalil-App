//
//  ProfileViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Achievements and level progress for the profile. The user, editing and avatar
/// live on `AppViewModel`, which owns the session.
@MainActor
@Observable
final class ProfileViewModel {

  // MARK: - Properties
  private(set) var allAchievements: [Achievement] = []
  private(set) var earnedAchievements: [Achievement] = []
  private(set) var isLoading = false
  private(set) var errorMessage: String?

  // MARK: - Dependencies
  private let achievementService: AchievementServiceProtocol

  // MARK: - Init
  init(achievementService: AchievementServiceProtocol) {
    self.achievementService = achievementService
  }

  // MARK: - Load
  func load() async {
    isLoading = true
    errorMessage = nil
    do {
      async let all = achievementService.getAllAchievements()
      async let mine = achievementService.getMyAchievements()
      (allAchievements, earnedAchievements) = try await (all, mine)
    } catch is CancellationError {
    } catch {
      errorMessage = error.localizedDescription
    }
    isLoading = false
  }

  // MARK: - Level

  /// XP needed to reach the level after `level`. Matches `AppViewModel.progressToNextLevel`.
  /// TODO: - Phase 3: take this from the server so the rule lives in one place.
  func requiredXP(after level: Int) -> Int {
    (level + 1) * 100
  }

  /// 0...1 progress towards the next level.
  func progress(for stats: UserStats) -> Double {
    let required = Double(requiredXP(after: stats.level))
    guard required > 0 else { return 0 }
    return min(max(Double(stats.currentXP) / required, 0), 1)
  }
}
