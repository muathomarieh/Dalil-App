//
//  BottomSheetCard.swift
//  CPGAA
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct BottomSheetCard: View {
  
  // MARK: - Properties
  @Binding var selectedTab: DetailsScreen.Section
  var animation: Namespace.ID
  var onStartAR: () -> Void = {}
  
  // MARK: - Body
  var body: some View {
    
    ZStack {
      Rectangle()
        .foregroundStyle(.darkSlate)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .ignoresSafeArea()
      
      VStack(alignment: .leading, spacing: 20) {
        TitleAndRatingRow()
        InfoCardsRow()
        
        SectionsBar(selectedTab: $selectedTab, animation: animation)
        VStack(spacing: 0) {
          Divider()
          
          switch selectedTab {
          case .About:
            AboutSectionView()
          case .ARView:
            ARSectionView(onStart: onStartAR)
          case .More:
            EmptyView()
          }
          
        }
      }
      .padding(.horizontal, 20)
      .padding(.top, 24)
    }
    .offset(y: -20)
  }
  
}
