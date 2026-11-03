//
//  PagingImageView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 02/02/2026.
//

import SwiftUI

struct PagingImageView: View {
  
  // MARK: - Properties
  let imageNames: [ImageResource] = [.petra5, .gateForPetra, .petra6]
  
  // MARK: - Private Properties
  @State private var currentID: Int? = 0
  
  // MARK: - Body
  var body: some View {
    
    ZStack(alignment: .bottom) {
      ScrollView(.horizontal) {
        LazyHStack(spacing: 0) {
          ForEach(Array(imageNames.enumerated()), id: \.offset) { index, name in
            Image(name)
              .resizable()
              .scaledToFill()
              .containerRelativeFrame(.horizontal)
              .clipped()
          }
        }
        .scrollTargetLayout()
      }
      .scrollIndicators(.hidden)
      .scrollTargetBehavior(.paging)
      .scrollPosition(id: $currentID)
      .ignoresSafeArea()
      
      // Page Indicator
      HStack(spacing: 8) {
        ForEach(Array(imageNames.enumerated()), id: \.offset) { index, _ in
          Circle()
            .frame(width: 10, height: 10)
            .foregroundStyle(currentID == index ? .white : .white.opacity(0.6))
        }
      }
      .padding(.bottom, 56)
    }
    .frame(height: 300)
    
  }
}

// MARK: - Previews
#Preview {
  VStack {
    PagingImageView()
    Spacer()
  }
}
