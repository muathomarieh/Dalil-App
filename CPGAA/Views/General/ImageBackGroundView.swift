//
//  ImageBackGroundView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 31/01/2026.
//

import SwiftUI

struct ImageBackGroundView: View {
  
  // MARK: - Properties
  
  let image: ImageResource
  
  // MARK: - Private Properties
  
  @State private var isVisible: Bool = true
  
  // MARK: - Body
  
  var body: some View {
    ZStack {
      LinearGradient(
        colors: [.clear, .clear],
        startPoint: .top,
        endPoint: .bottom
      )
      .ignoresSafeArea()
      .overlay {
        Image(image)
          .resizable()
          .scaledToFill()
          .clipped()
          .ignoresSafeArea()
          .opacity(isVisible ? 1 : 0.9)
          .scaleEffect(isVisible ? 1 : 1.1)
          .animation(.easeOut(duration: 2), value: isVisible)
      }
      LinearGradient(
        colors: [.clear, .black.opacity(0.7)],
        startPoint: .top,
        endPoint: .bottom
      )
      .ignoresSafeArea()
    }
    .onAppear {
      isVisible = true
    }
  }
  
}

// MARK: - Previews

#Preview {
  ImageBackGroundView(image: .petra6)
}
