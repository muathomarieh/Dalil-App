//
//  CollectedStampsCard.swift
//  CPGAA
//
//  Created by Muath Omarieh on 31/01/2026.
//

import SwiftUI

// MARK: - Collected Stamps Card
struct CollectedStampsCard: View {
  @Environment(\.colorScheme) var colorScheme
  
  private let attractionNames = [
    "Petra", "Dead Sea", "Jerash", "Wadi Rum", "Aqaba", "Amman Citadel",
    "Mount Nebo", "Madaba", "Dana Biosphere Reserve", "Ajloun Castle",
    "Umm Qais", "Kerak Castle"
  ]
  
  private let colors = ["#C4847B", "#2A7C8E", "#A84C4C"]
  private let icons = ["building.columns.fill", "sun.max.fill", "crown.fill"]
  
  private var collectedStamps: [Stamp] {
    attractionNames.enumerated().map { i, name in
      Stamp(
        name: name,
        colorHex: colors[i % colors.count],
        icon: icons[i % icons.count],
        isLocked: false
      )
    }
  }
  
  private let totalStamps = 50
  private var lockedStamps: [Stamp] {
    Array(
      repeating: Stamp(name: "", colorHex: "", icon: "", isLocked: true),
      count: totalStamps - collectedStamps.count
    )
  }
  
  private var allStamps: [Stamp] {
    collectedStamps + lockedStamps
  }
  
  private let columns = [
    GridItem(.flexible(), spacing: 20),
    GridItem(.flexible(), spacing: 20),
    GridItem(.flexible(), spacing: 20)
  ]
  
  var body: some View {
    
    VStack(alignment: .leading, spacing: 20) {
      HStack {
        Text("Collected Stamps")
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
          ForEach(allStamps) { stamp in
            StampView(stamp: stamp)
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
  CollectedStampsCard()
}
