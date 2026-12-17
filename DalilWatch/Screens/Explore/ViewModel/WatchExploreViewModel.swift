//
//  WatchExploreViewModel.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import Foundation

/// The iPhone's Home (Explore) on the wrist: places of one category, filtered by a search.
@MainActor
@Observable
final class WatchExploreViewModel {

  // MARK: - Properties
  private(set) var places: [Place] = []
  var selectedCategory: PlaceCategory = .historical {
    didSet {
      guard selectedCategory != oldValue else { return }
      loadTask?.cancel()
      loadTask = Task { await loadData() }
    }
  }

  var searchQuery = ""
  private(set) var isLoading = false
  private(set) var errorMessage: String?

  /// Loaded places matching `searchQuery` by name, subtitle, city or description.
  var filteredPlaces: [Place] {
    let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty else { return places }
    return places.filter { place in
      [place.name, place.subtitle, place.location.city, place.description]
        .contains { $0.localizedCaseInsensitiveContains(query) }
    }
  }

  // MARK: - Dependencies
  private let placeService: PlaceServiceProtocol

  // MARK: - Private Properties
  private var loadTask: Task<Void, Never>?

  // MARK: - Init
  init(placeService: PlaceServiceProtocol) {
    self.placeService = placeService
  }

  // MARK: - Methods
  func loadData() async {
    isLoading = true
    errorMessage = nil
    do {
      places = try await placeService.getPlaces(category: selectedCategory, query: nil, cursor: nil).items
    } catch is CancellationError {
    } catch {
      errorMessage = error.localizedDescription
    }
    isLoading = false
  }
}
