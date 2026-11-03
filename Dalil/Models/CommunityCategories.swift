//
//  CommunityCategories.swift
//  Dalil
//
//  Created by Muath Omarieh on 29/01/2026.
//

import SwiftUI

enum CommunityCategories: String, Hashable, CaseIterable, Identifiable {
  case Trending, Historical, food, culture, adventure, personal
  
  var icon: String {
    switch self {
    case .Trending: return "chart.bar"
    case .Historical: return "globe"
    case .food: return "fork.knife"
    case .culture: return "book"
    case .adventure: return "airplane"
    case .personal: return "person.crop.circle"
    }
  }
  
  var id: String { rawValue }

  /// The API category this UI chip filters by.
  var postCategory: PostCategory {
    switch self {
    case .Trending: return .trending
    case .Historical: return .historical
    case .food: return .food
    case .culture: return .culture
    case .adventure: return .adventure
    case .personal: return .personal
    }
  }
}
