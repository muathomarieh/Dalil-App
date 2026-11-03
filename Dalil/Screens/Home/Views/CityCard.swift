//
//  CityCard.swift
//  CPGAA
//
//  Created by Muath Omarieh on 05/02/2026.
//

import SwiftUI

struct CityCard: View {
  
  // MARK: - Properties
  let place: Place
  
  // MARK: - Body
  var body: some View {
    
    ZStack(alignment: .bottomLeading) {
      /// City Image
      // TODO: - Fix image loading
      Image(place.images.first!)
        .resizable()
        .clipped()
      
      /// Gradient Overlay
      LinearGradient(
        colors: [.clear, .black.opacity(0.8)],
        startPoint: .center,
        endPoint: .bottom
      )
      
      /// City Info
      HStack(alignment: .bottom) {
        VStack(alignment: .leading, spacing: 8) {
          Text(place.name)
            .font(.title2)
            .fontWeight(.bold)
            .foregroundColor(.white)
          
          Text(place.subtitle)
            .font(.subheadline)
            .foregroundColor(.white.opacity(0.9))
        }
        
        Spacer()
        
        VStack {
          RatingView(rating: place.rating)
          Spacer()
          Image(.rightArrow)
            .resizable()
            .renderingMode(.template)
            .foregroundStyle(.white)
            .frame(width: 14, height: 14)
            .padding()
            .background(
              Circle()
                .fill(.orangePrime)
                .shadow(radius: 4, x: 0, y: 4)
            )
        }
        
      }
      .padding(16)
    }
    .frame(height: 200)
    .clipShape(RoundedRectangle(cornerRadius: 20))
    .shadow(color: .black.opacity(0.2), radius: 10, y: 5)
    
  }
}

struct RatingView: View {
  
  // MARK: - Properties
  let rating: Double
  
  // MARK: - Body
  var body: some View {
    
    HStack(spacing: 4) {
      Image(systemName: "star.fill")
        .foregroundColor(.yellow)
        .font(.caption)
      
      Text(String(format: "%.1f", rating))
        .foregroundColor(.primary)
        .font(.caption)
        .fontWeight(.semibold)
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 4)
    .glassMorphism()
    
  }
}
