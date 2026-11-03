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
  case profile
  case  addPost
}
 

