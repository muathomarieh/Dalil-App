//
//  City.swift
//  CPGAA
//
//  Created by Muath Omarieh on 05/02/2026.
//

import SwiftUI

struct City: Identifiable, Hashable {
  let id = UUID()
  let name: String
  let subtitle: String
  let image: ImageResource
  let rating: Double
  let description: String?
  
  init(name: String, subtitle: String, image: ImageResource, rating: Double, description: String? = nil) {
    self.name = name
    self.subtitle = subtitle
    self.image = image
    self.rating = rating
    self.description = description
  }
}
