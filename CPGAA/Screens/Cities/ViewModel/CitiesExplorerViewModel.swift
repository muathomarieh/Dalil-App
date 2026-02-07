//
//  CitiesExplorerViewModel.swift
//  CPGAA
//
//  Created by Muath Omarieh on 05/02/2026.
//

import SwiftUI

@Observable
class CitiesExplorerViewModel {
  var searchText: String = ""
  var cities: [City] = [
    City(name: "Petra", subtitle: "The Rose City • Historical", image: .petra5, rating: 4.9),
    City(name: "Amman", subtitle: "Capital City • Cultural Hub", image: .petra6, rating: 4.7),
    City(name: "Jerash", subtitle: "Roman Ruins • Archaeological", image: .petra5, rating: 4.8),
    City(name: "Aqaba", subtitle: "Red Sea • Resort City", image: .petra6, rating: 4.6)
  ]
  
  var filteredCities: [City] {
    guard !searchText.isEmpty else { return cities }
    return cities.filter { city in
      city.name.localizedCaseInsensitiveContains(searchText) ||
      city.subtitle.localizedCaseInsensitiveContains(searchText)
    }
  }
}
