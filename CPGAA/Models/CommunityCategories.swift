//
//  CommunityCategories.swift
//  CPGAA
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
    case .food: return "utensils.on.plate"
    case .culture: return "book"
    case .adventure: return "airplane"
    case .personal: return "person.crop.circle"
    }
  }
  
  var id: String { rawValue }
}
