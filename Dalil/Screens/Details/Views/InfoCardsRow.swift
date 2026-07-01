//
//  InfoCardsRow.swift
//  CPGAA
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI


struct InfoCardsRow: View {
  
  // TODO: - Add Real Data
  /// Mock Data
  var infoCards: [InfoCardModel] = [
    InfoCardModel(icon: "clock.fill", title: "Time", description: "4-6 hrs"),
    InfoCardModel(icon: "ticket.fill", title: "Cost", description: "50 JOD"),
    InfoCardModel(icon: "wheelchair", title: "Access", description: "Yes"),
    InfoCardModel(icon: "sun.min", title: "Open", description: "8AM-6PM"),
  ]
  // MARK: - Body
  var body: some View {
    HStack(spacing: 10) {
      ForEach(infoCards) { infoCard in
        InfoCard(infoCard: infoCard)
      }
    }
  }
}

struct InfoCard: View {
  
  let infoCard: InfoCardModel
  
  // MARK: - Body
  var body: some View {
    VStack(spacing: 6) {
      Image(systemName: infoCard.icon)
        .foregroundStyle(.orangePrime)
        .font(.system(size: 18))
      Text(infoCard.title)
        .foregroundStyle(.secondary)
        .font(.caption)
        .fontWeight(.semibold)
      Text(infoCard.description)
        .foregroundStyle(.primary)
        .font(.caption)
        .fontWeight(.bold)
    }
    .frame(maxWidth: .infinity)
    .frame(height: 82)
    .glassMorphism(cornerRadius: 10, shadowRadius: 1)
  }
}
