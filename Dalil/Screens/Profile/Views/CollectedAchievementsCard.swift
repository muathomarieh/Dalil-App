//
//  CollectedStampsCard.swift
//  CPGAA
//
//  Created by Muath Omarieh on 31/01/2026.
//

import SwiftUI

struct CollectedAchievementsCard: View {
  
  @Environment(\.colorScheme) var colorScheme
  
  // MARK: - Private Properties
  private let attractionNames = [
    "Petra", "Dead Sea", "Jerash", "Wadi Rum", "Aqaba", "Amman Citadel",
    "Mount Nebo", "Madaba", "Dana Biosphere Reserve", "Ajloun Castle",
    "Umm Qais", "Kerak Castle"
  ]
  
  private var collectedAchievements: [Achievement] {
    attractionNames.enumerated().map { i, name in
      Achievement(
        id: "\(i)",
        title: name,
        description: name,
        imageURL: "",
        rarity: .common,
        xpReward: 100
      )
    }
  }
  
  private let columns = [
    GridItem(.flexible(), spacing: 20),
    GridItem(.flexible(), spacing: 20),
    GridItem(.flexible(), spacing: 20)
  ]
  
  // MARK: - Body
  var body: some View {
    
    VStack(alignment: .leading, spacing: 20) {
      HStack {
        Text("Collected Achievements")
          .font(.system(size: 20, weight: .semibold))
          .foregroundColor(.primary)
        
        Spacer()
        
        Text("12 / 50")
          .font(.system(size: 14, weight: .medium))
          .foregroundColor(Color.primary.opacity(0.5))
          .padding(.horizontal, 12)
          .padding(.vertical, 6)
          .background(
            Capsule()
              .fill(Color.secondary)
          )
      }
      
      /// Stamps Grid
      ScrollView {
        LazyVGrid(columns: columns, spacing: 20) {
          ForEach(collectedAchievements) { achievement in
            AchievementView(achievement: achievement)
          }
        }
        .padding(.top)
      }
      .scrollIndicators(.hidden)
      .frame(height: 260)
    }
    .padding(24)
    .glassMorphism()
    
  }
}

// MARK: - Previews
#Preview {
  CollectedAchievementsCard()
}
