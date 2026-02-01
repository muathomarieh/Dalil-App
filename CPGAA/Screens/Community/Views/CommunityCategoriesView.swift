//
//  CommunityCategories.swift
//  CPGAA
//
//  Created by Muath Omarieh on 29/01/2026.
//

import SwiftUI

struct CommunityCategoriesView: View {
  
  // MARK: - Properties
  @Binding var selectedCategory: CommunityCategories
  
  // MARK: - Body
  var body: some View {
    VStack(spacing: 0) {
      ScrollView(.horizontal) {
        LazyHStack(spacing: 12) {
          ForEach(CommunityCategories.allCases) { category in
            Button {
              selectedCategory = category
            } label: {
              HStack(spacing: 8) {
                Image(systemName: category.icon)
                Text(category.rawValue)
                  .font(.system(size: 14, weight: .semibold))
              }
              .foregroundStyle(selectedCategory == category ? .white : .black)
              .padding(.horizontal, 14)
              .padding(.vertical, 10)
              .background(
                ZStack {
                  Capsule()
                    .fill(selectedCategory == category ? .orangePrime : Color.white)
                  Capsule()
                    .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                }
              )
            }
          }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
      }
      .scrollIndicators(.hidden)
      .frame(height: 50)
      Divider()
    }
  }
}

// MARK: - Previews
#Preview {
  CommunityCategoriesView(selectedCategory: .constant(.Historical))
}
