//
//  StampView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 31/01/2026.
//

import SwiftUI

struct AchievementView: View {
  
  @Environment(\.colorScheme) var colorScheme
  let achievement: Achievement
  
  var body: some View {
    VStack(spacing: 12) {
      ZStack {
        
        
        //        if stamp.isLocked {
        //          Image(systemName: "lock.fill")
        //            .font(.system(size: 24))
        //            .foregroundColor(Color(hex: "#B8936E"))
        //        } else {
        Image(.deadSea)
          .resizable()
          .frame(width: 70, height: 70)
          .clipShape(.circle)
          .foregroundColor(.white)
      }
      
      .frame(width: 90, height: 90)
      .background {
        Circle()
          .stroke(style: StrokeStyle(lineWidth: 0.1))
      }
      .glassEffect(.clear, in: .circle)
      
      //if !stamp.isLocked {
      Text(achievement.title)
        .font(.system(size: 14, weight: .medium))
        .foregroundColor(.font)
      //}
      //}
    }
    .frame(maxWidth: .infinity)
    
  }
}

// MARK: - Previews
#Preview {
  CollectedAchievementsCard()
}
