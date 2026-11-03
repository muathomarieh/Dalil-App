//
//  CardType.swift
//  CPGAA
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

enum CardType {
  case photo(url: String)
  case quote(text: String)
}

enum Decoration {
  case none
  case pin(color: Color)
  case tape
}

struct TravelPost: Identifiable {
  let id = UUID()
  let type: CardType
  let title: String?
  let quote: String
  let authorName: String
  let authorImage: String
  let decoration: Decoration
  let location: String?
  let tags: [String]
  let backDescription: String
  let date: Date = Date()
  let isLiked: Bool = false
  let likesCount: Double = 1220
}
