//
//  StoreScreen.swift
//  CPGAA
//
//  Created by Muath Omarieh on 07/02/2026.
//

import SwiftUI

struct StoreScreen: View {
  
  // MARK: - Private Properties
  @State private var searchText: String = ""
  @State private var cartItemCount: Int = 5
  
  // MARK: - Body
  var body: some View {
    ZStack {
      Color.darkSlate.ignoresSafeArea()
      
      VStack(spacing: 20) {
        
        HStack {
          HStack {
            Text("Traveler Tales")
              .font(.title2)
              .fontWeight(.black)
              .foregroundStyle(.primary)
            Text("Store")
              .font(.title)
              .foregroundStyle(.orangePrime)
          }
          Spacer()
          
          // Cart Button with Badge
          ZStack(alignment: .topTrailing) {
            Image(systemName: "cart")
              .font(.headline)
              .padding(12)
              .background {
                ZStack {
                  Circle().fill(Color(.systemGray6))
                  Circle().stroke(style: StrokeStyle(lineWidth: 0.5))
                }
              }
            
            BadgeView(count: cartItemCount)
              .offset(x: 4, y: -4)
          }
        }
        .padding(.horizontal)
        
        SearchBar(text: $searchText)
          .padding(.horizontal)
        
        CategoriesView(selectedCategory: .constant(.Historical))
      }
    }
  }
}

// MARK: - Previews
#Preview {
  StoreScreen()
}
