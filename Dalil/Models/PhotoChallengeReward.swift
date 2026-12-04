//
//  PhotoChallengeReward.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation

/// The server's answer to a confirmed Photo Challenge (`rpc/complete_photo_challenge`). XP is paid
/// once per place; a repeat says `alreadyCompleted` and pays nothing.
nonisolated struct PhotoChallengeReward: Hashable, Sendable {
  let alreadyCompleted: Bool
  /// The challenge's own reward (50), 0 when already completed.
  let xpAwarded: Int
  /// When this place's challenge was first completed.
  let completedAt: Date
  /// Other achievements this completion unlocked (all three places, a level badge…).
  let unlockedAchievements: [Achievement]

  /// XP the challenge pays the first time (catalog `photo-challenge-<slug>`).
  static let xpReward = 50
}
