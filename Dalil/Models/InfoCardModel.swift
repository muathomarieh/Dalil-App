//
//  InfoCardModel.swift
//  CPGAA
//
//  Created by Muath Omarieh on 05/02/2026.
//

import Foundation

struct InfoCardModel: Codable, Identifiable {
  var id: String = UUID().uuidString
  let icon: String
  let title: String
  let description: String
}

