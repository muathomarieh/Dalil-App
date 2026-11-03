//
//  AuthenticationTabView.swift
//  Dalil
//
//  Created by Muath Omarieh on 16/02/2026.
//

import SwiftUI

struct AuthenticationTabView: View {
  
  // MARK: - Properties
  @Binding var selectedTab: AuthTab
  @Namespace private var animation
  
  // MARK: - Body
  var body: some View {
    
    HStack(spacing: 40) {
      
      ForEach(AuthTab.allCases) { tab in
        Button {
          withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            selectedTab = tab
          }
        } label: {
          VStack(spacing: 8) {
            Text(tab.rawValue)
              .font(.title3.weight(.semibold))
              .foregroundStyle(selectedTab == tab ? Color.primary : Color.secondary)
            
            if selectedTab == tab {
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
          .frame(minHeight: Layout.minTapTarget)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
      }
      
      Spacer()
    }
    .padding(.horizontal)
    .padding(.top, Spacing.xl)
    
  }
}

// MARK: - Previews
#Preview {
  AuthenticationTabView(selectedTab: .constant(.login))
}
