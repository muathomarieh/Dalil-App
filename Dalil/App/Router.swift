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
  /// `path.count` with the post editor on top; `nil` once it was closed.
  private var postEditorDepth: Int?

  var isPostEditorOnTop: Bool { postEditorDepth == path.count }
  
  func push(_ route: Route) {
    // Screens can also close without the router (back swipe), so forget an editor that is gone.
    if let depth = postEditorDepth, path.count < depth { postEditorDepth = nil }
    path.append(route)
    if route == .addPost { postEditorDepth = path.count }
  }
  
  func pop() {
    path.removeLast()
  }
  
  func popToRoot() {
    postEditorDepth = nil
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
 

