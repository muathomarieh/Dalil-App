//
//  HomeViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation
import SwiftUI

@MainActor
@Observable
class HomeViewModel {
  
  // MARK: - Properties
  var places: [Place] = []
  var trendingPosts: [Post] = []
  var selectedCategory: PlaceCategory = .historical {
    didSet {
      Task {
        await loadData()
      }
    }
  }
  
  var searchQuery = ""
  var isLoading = false
  var errorMessage: String?
  
  // MARK: - Dependencies
  private let userService: UserServiceProtocol
  private let placeService: PlaceServiceProtocol
  private let postService: PostServiceProtocol
  
  // MARK: - Initialization
  init(userService: UserServiceProtocol,
       placeService: PlaceServiceProtocol,
       postService: PostServiceProtocol) {
    self.userService = userService
    self.placeService = placeService
    self.postService = postService
  }
  
  // MARK: - Load Data
  func loadData() async {
    isLoading = true
    errorMessage = nil
    
    await loadPlaces()
    ///await loadTrendingPosts()
    
    isLoading = false
  }
  
  func loadPlaces() async {
    do {
      places = try await placeService.getPlacesByCategory(selectedCategory)
    } catch {
      errorMessage = error.localizedDescription
    }
  }
  
  var filteredPlaces: [Place] {
    guard !searchQuery.isEmpty else { return places }
    return places.filter { place in
      place.name.localizedCaseInsensitiveContains(searchQuery) ||
      place.description.localizedCaseInsensitiveContains(searchQuery)
    }
  }
  
  //    func loadTrendingPosts() async {
  //        do {
  //            let allPosts = try await postService.getAllPosts()
  //            // Get top 10 posts by likes
  //            trendingPosts = Array(allPosts.sorted { $0.likesCount > $1.likesCount }.prefix(10))
  //        } catch {
  //            errorMessage = error.localizedDescription
  //        }
  //    }
  //
  // MARK: - Actions
  
  //  func selectCategory(_ category: PlaceCategory?) {
  //    selectedCategory = category
  //    Task {
  //      await loadPlaces()
  //    }
  //  }
  //
  //  func search() {
  //    Task {
  //      await loadPlaces()
  //    }
  //  }
}
