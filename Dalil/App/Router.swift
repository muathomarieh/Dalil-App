//
//  NavPath.swift
//  CPGAA
//
//  Created by Muath Omarieh on 02/02/2026.
//

import SwiftUI

@Observable
class AppRouter {
  var path = NavigationPath()
  
  func push(_ route: Route) {
    path.append(route)
  }
  
  func pop() {
    path.removeLast()
  }
  
  func popToRoot() {
    path = NavigationPath()
  }
}


enum Route: Hashable {
  case detail(placeId: String)
  case arExperience(placeId: String)
  case settings
  case bugReport
  case photoCredits
  case profile
  /// Another traveler's public profile.
  case userProfile(userId: String)
  case  addPost
  /// The AI guide, focused on the place it was opened from.
  case aiChat(placeId: String, placeName: String)
  /// Call 911, share where you are, nearby hospitals.
  case emergency

  // MARK: - Store (docs/API.md §7)
  case product(id: String)
  case sellerStorefront(sellerId: String)
  case cart
  case checkout
  case orders
  case orderDetail(orderId: String)

  // MARK: - Seller hub (Business users)
  case sellerHub
  /// `nil` creates a new listing.
  case productEditor(productId: String?)
  case sellerOrders
}
 

