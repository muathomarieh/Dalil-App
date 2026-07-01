//
//  HomeViewModel.swift
//  Heritage Explorer
//
//  View model for the home/explore screen
//

import Foundation
import SwiftUI

@MainActor
class HomeViewModel: ObservableObject {
    
    // MARK: - Published Properties
    
    @Published var places: [Place] = []
    @Published var trendingPosts: [Post] = []
    @Published var selectedCategory: PlaceCategory?
    @Published var searchQuery = ""
    @Published var isLoading = false
    @Published var errorMessage: String?
    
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
        await loadTrendingPosts()
        
        isLoading = false
    }
    
    func loadPlaces() async {
        do {
            if let category = selectedCategory {
                places = try await placeService.getPlacesByCategory(category)
            } else if !searchQuery.isEmpty {
                places = try await placeService.searchPlaces(query: searchQuery)
            } else {
                places = try await placeService.getTrendingPlaces()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
    
    func loadTrendingPosts() async {
        do {
            let allPosts = try await postService.getAllPosts()
            // Get top 10 posts by likes
            trendingPosts = Array(allPosts.sorted { $0.likesCount > $1.likesCount }.prefix(10))
        } catch {
            errorMessage = error.localizedDescription
        }
    }
    
    // MARK: - Actions
    
    func selectCategory(_ category: PlaceCategory?) {
        selectedCategory = category
        Task {
            await loadPlaces()
        }
    }
    
    func search() {
        Task {
            await loadPlaces()
        }
    }
}