//
//  PhotoChallengeCard.swift
//  CPGAA
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct PhotoChallengeCard: View {
  
  // MARK: - Body
  var body: some View {
    
    ZStack(alignment: .topTrailing) {
      
      VStack(alignment: .leading, spacing: 16) {
        Text("Photo Challange")
          .font(.headline)
          .fontWeight(.bold)
          .foregroundStyle(.primary)
        Text("Capture the beauty of the desert and share it with us!")
          .font(.subheadline)
          .fontWeight(.medium)
          .foregroundStyle(.secondary)
        
        HStack {
          Text("Start Challenge")
          Image(systemName: "arrow.right")
        }
        .foregroundStyle(.orangePrime)
        
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding()
      .glassMorphism()
      
      Image(.camera)
        .resizable()
        .frame(width: 100, height: 100)
        .offset(x: -30, y: -40)
        .rotationEffect(.degrees(15))
    }
    
  }
}

// MARK: - Previews
#Preview {
  ZStack {
    Color.darkSlate.ignoresSafeArea()
    PhotoChallengeCard()
      .padding()
  }
  
}
