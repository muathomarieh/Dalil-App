//
//  DetailsScreen.swift
//  CPGAA
//
//  Created by Muath Omarieh on 02/02/2026.
//

import SwiftUI

struct DetailsScreen: View {
  
  enum Section: String, Hashable, CaseIterable {
    case About = "About"
    case ARView = "AR View"
    case More = "More"
  }
  
  // MARK: - Properties
  let placeId: String
  
  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @State private var selectedTab: Section = .About
  @Namespace private var  animation
  
  // MARK: - Body
  var body: some View {
    
    ZStack {
      VStack(spacing: 0) {
        PagingImageView()
          .frame(height: 250)
        
        BottomSheetCard(selectedTab: $selectedTab, animation: animation) {
          appViewModel.router.push(.arExperience(placeId: placeId))
        }
      }
    }
    .ignoresSafeArea()
    
  }
}

// MARK: - Preview
#Preview("Details Screen - Dark Mode") {
  DetailsScreen(placeId: "petra")
    .environment(DependencyContainer.shared.makeAppViewModel())
    .preferredColorScheme(.dark)
}

#Preview("Details Screen - Light Mode") {
  DetailsScreen(placeId: "petra")
    .environment(DependencyContainer.shared.makeAppViewModel())
    .preferredColorScheme(.light)
}
