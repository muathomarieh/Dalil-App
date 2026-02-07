//
//  DetailsScreen.swift
//  CPGAA
//
//  Created by Muath Omarieh on 02/02/2026.
//

import SwiftUI

// MARK: - Details Screen

struct DetailsScreen: View {
  
  enum Section: String, Hashable, CaseIterable {
    case About = "About"
    case AudioGuide  = "Audio Guide"
    case ARView = "AR View"
    case Gallery = "Gallery"
  }
  
  @State private var selectedTab: Section = .About
  @Namespace var  animation
  
  var body: some View {
    ZStack {
      VStack(spacing: 0) {
        PagingImageView()
          .frame(height: 250)
        
        BottomSheetCard(selectedTab: $selectedTab, animation: animation)
      }
    }
    .ignoresSafeArea()
  }
}

// MARK: - Preview

#Preview("Details Screen - Dark Mode") {
  DetailsScreen()
    .preferredColorScheme(.dark)
}

#Preview("Details Screen - Light Mode") {
  DetailsScreen()
  .preferredColorScheme(.light)
}
