//
//  LevelProgressCard.swift
//  CPGAA
//
//  Created by Muath Omarieh on 31/01/2026.
//

import SwiftUI

struct LevelProgressCard: View {
  
  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .top) {
        Text("Level 3 Explorer")
          .font(.system(size: 20, weight: .semibold))
          .foregroundColor(Color.primary)
        
        Spacer()
        HStack(spacing: 2) {
          Text("750/1000")
            .font(.system(size: 18, weight: .semibold))
            .foregroundColor(Color.primary)
          
          Text("XP")
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(Color.secondary)
        }
        
      }
      Text("250 XP to unlock \"Desert Master\" title")
        .font(.system(size: 14, weight: .regular))
        .foregroundColor(Color.secondary)
      
      /// Progress Bar
      GeometryReader { geometry in
        ZStack(alignment: .leading) {
          RoundedRectangle(cornerRadius: 8)
            .fill(Color.secondary)
            .frame(height: 12)
          
          /// Progress
          RoundedRectangle(cornerRadius: 8)
            .fill(
              LinearGradient.coral
            )
            .frame(width: geometry.size.width * 0.75, height: 12)
        }
      }
      .frame(height: 12)
    }
    .padding(24)
    .glassMorphism()
  }
}

// MARK: - Previews
#Preview {
  LevelProgressCard()
}
