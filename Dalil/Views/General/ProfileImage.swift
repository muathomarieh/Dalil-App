//
//  ProfileImage.swift
//  Dalil
//
//  Created by Muath Omarieh on 29/01/2026.
//

import SwiftUI

struct ProfileImage: View {
  
  // MARK: - Properties
  let imageUrl: String?
  var level: Int? = nil
  var diameter: CGFloat = 120
  /// A just-picked photo, shown instead of `imageUrl` (e.g. while it uploads).
  var localImage: UIImage? = nil
  
  // MARK: - Private Properties
  private var ringWidth: CGFloat { max(1, diameter * 0.003) }
  private var innerDiameter: CGFloat { diameter - ringWidth * 2 }
  
  private var placeholderScale: CGFloat { max(0.5, min(0.75, diameter / 160)) }
  
  // MARK: - Body
  var body: some View {
    VStack(spacing: -15) {
      
      ZStack(alignment: .bottom) {
        ZStack {
          Circle()
            .stroke(Color.orangePrime, lineWidth: ringWidth)
            .frame(width: diameter, height: diameter)
          
          ZStack {
            Circle()
              .fill(
                LinearGradient(
                  colors: [Color(red: 0.91, green: 0.87, blue: 0.83), Color(red: 0.77, green: 0.71, blue: 0.65)],
                  startPoint: .topLeading,
                  endPoint: .bottomTrailing
                )
              )
            
            if let localImage {
              Image(uiImage: localImage)
                .resizable()
                .scaledToFill()
                .clipShape(Circle())
            } else if let imageUrl = imageUrl, let url = URL(string: imageUrl) {
              CachedImage(url: url, maxPixelSize: 480) { phase in
                if let image = phase.image {
                  image
                    .resizable()
                    .scaledToFill()
                } else {
                  placeholderView
                }
              }
              .clipShape(Circle())
            } else {
              placeholderView
            }
          }
          .frame(width: innerDiameter, height: innerDiameter)
        }
        
        if let level = level {
          HStack(spacing: 6) {
            Image(systemName: "star.fill")
              .font(.system(size: max(10, diameter * 0.09), weight: .bold))
            Text("LEVEL \(level)")
              .font(.system(size: max(11, diameter * 0.11), weight: .bold))
          }
          .foregroundColor(Color.white)
          .padding(.horizontal, max(12, diameter * 0.12))
          .padding(.vertical, max(6, diameter * 0.06))
          .background(
            Capsule().fill(LinearGradient.coral)
          )
          .shadow(color: Color.primaryCoral.opacity(0.25), radius: max(4, diameter * 0.06), x: 0, y: max(2, diameter * 0.02))
          .offset(y: ringWidth / 2)
        }
      }
      .frame(width: diameter, height: diameter)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(level.map { String(localized: "Profile photo, level \($0)") } ?? String(localized: "Profile photo"))
  }
  
  private var placeholderView: some View {
    Image(systemName: "person.fill")
      .resizable()
      .scaledToFit()
      .symbolRenderingMode(.hierarchical)
      .foregroundStyle(Color.white.opacity(0.85))
      .padding(diameter * (1 - placeholderScale) * 0.5)
      .clipShape(Circle())
  }
}

// MARK: - Preview
#Preview {
  VStack(spacing: 40) {
    
    ProfileImage(
      imageUrl: "https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=400&h=400&fit=crop",
      level: 5
    )
    
    ProfileImage(
      imageUrl: nil
    )
    
    HStack {
      ProfileImage(imageUrl: nil, level: nil, diameter: 36)
      ProfileImage(imageUrl: nil, level: nil, diameter: 24)
      ProfileImage(imageUrl: nil, level: nil, diameter: 18)
    }
    
    ProfileImage(imageUrl: nil, level: 7, diameter: 80)
  }
  .padding()
}
