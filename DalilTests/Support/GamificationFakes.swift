//
//  GamificationFakes.swift
//  DalilTests
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation
@testable import Dalil

/// Returns queued results in order (a fresh 50 XP reward when the queue is empty) and records the places.
@MainActor
final class FakePhotoChallengeService: PhotoChallengeServiceProtocol {
  var results: [Result<PhotoChallengeReward, Error>]
  private(set) var completedPlaceIds: [String] = []

  init(_ results: Result<PhotoChallengeReward, Error>...) {
    self.results = results
  }

  func complete(placeId: String) async throws -> PhotoChallengeReward {
    completedPlaceIds.append(placeId)
    guard !results.isEmpty else { return .fresh() }
    return try results.removeFirst().get()
  }
}

extension PhotoChallengeReward {
  static func fresh(xp: Int = 50, unlocked: [Achievement] = []) -> PhotoChallengeReward {
    PhotoChallengeReward(alreadyCompleted: false, xpAwarded: xp, completedAt: Date(timeIntervalSince1970: 1_800_000_000),
                         unlockedAchievements: unlocked)
  }

  static let repeated = PhotoChallengeReward(alreadyCompleted: true, xpAwarded: 0,
                                             completedAt: Date(timeIntervalSince1970: 1_790_000_000), unlockedAchievements: [])
}

extension Fixtures {
  static func review(id: String = "9d4c1f0e-3b2a-4c1d-8e7f-6a5b4c3d2e1f", text: String = "Worth the walk") -> String {
    """
    {
      "id": "\(id)", "place_id": "7782cc42-6029-4891-99a4-ae9b14eebc34", "author_id": "\(userId)",
      "author_display_name": "Sara", "author_avatar_path": "\(userId)/me.jpg", "author_level": 4,
      "rating": 4, "text": "\(text)",
      "created_at": "2026-12-04T09:30:00.654321+00:00", "updated_at": "2026-12-04T09:30:00+00:00"
    }
    """
  }

  static let photoChallengeResult = """
  {
    "alreadyCompleted": false, "xpAwarded": 50, "completedAt": "2026-12-04T09:30:00.123456+00:00",
    "achievements": [
      { "id": "1c0b5c5e-4a7e-4f8b-9e3d-2a1b0c9d8e7f", "slug": "photo-challenge-all", "title": "Through the Lens",
        "description": "Complete the Photo Challenge at Petra, Qusayr Amra and Qasr Kharana.", "imageUrl": "",
        "rarity": "rare", "xpReward": 150 }
    ]
  }
  """
}
