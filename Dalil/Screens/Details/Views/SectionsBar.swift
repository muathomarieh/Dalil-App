//
//  TabBar.swift
//  CPGAA
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct SectionsBar: View {
  
  // MARK: - Properties
  @Binding var selectedTab: DetailsScreen.Section
  var animation: Namespace.ID
  
  // MARK: - Body
  var body: some View {
    
    HStack(spacing: 0) {
      ForEach(DetailsScreen.Section.allCases, id: \.hashValue) { tab in
        Button(action: {
          withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            selectedTab = tab
          }
        }) {
          SectionLabel(tab: tab, isSelected: selectedTab == tab, animation: animation)
        }
        .frame(maxWidth: .infinity)
      }
    }
    
  }
}

struct SectionLabel: View {
  
  // MARK: - Properties
  let tab: DetailsScreen.Section
  let isSelected: Bool
  let animation: Namespace.ID
  
  // MARK: - Body
  var body: some View {
    
    VStack(spacing: 8) {
      Text(tab.rawValue)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(isSelected ? Color.orangePrime : Color.secondary)
      
      ZStack {
        if isSelected {
          Rectangle()
            .fill(.primaryCoral)
            .frame(height: 3)
            .matchedGeometryEffect(id: "Tab", in: animation)
        } else {
          Rectangle()
            .fill(Color.clear)
            .frame(height: 3)
        }
      }
    }
    
  }
}
