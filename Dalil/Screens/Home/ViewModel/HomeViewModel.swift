//
//  HomeViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation

@MainActor
@Observable
final class HomeViewModel {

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
  /// Kept for the trending-posts rail (Phase 3).
  private let postService: PostServiceProtocol

  // MARK: - Private Properties
  private var loadTask: Task<Void, Never>?

  // MARK: - Initialization
  init(placeService: PlaceServiceProtocol,
       postService: PostServiceProtocol) {
    self.placeService = placeService
    self.postService = postService
  }

  // MARK: - Load Data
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
