//
//  InfoCardsRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct InfoCardsRow: View {

  // MARK: - Properties
  let place: Place

  // MARK: - Private Properties
  private var infoCards: [InfoCardModel] {
    [
      InfoCardModel(id: "cost", icon: "ticket.fill", title: String(localized: "Cost"), description: place.priceText),
      InfoCardModel(id: "access", icon: "figure.roll", title: String(localized: "Access"), description: place.accessibility ? String(localized: "Yes") : String(localized: "Limited")),
      InfoCardModel(id: "open", icon: "clock.fill", title: String(localized: "Today"), description: place.todaysHours)
    ]
  }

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

  // MARK: - Properties
  let infoCard: InfoCardModel

  // MARK: - Body
  var body: some View {
    VStack(spacing: 6) {
      Image(systemName: infoCard.icon)
        .font(.title3)
        .foregroundStyle(Color.accentBrand)
        .accessibilityHidden(true)
      Text(infoCard.title)
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
      Text(infoCard.description)
        .font(.caption.bold())
        .foregroundStyle(.primary)
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.8)
    }
    .padding(.vertical, Spacing.sm)
    .padding(.horizontal, Spacing.xxs)
    .frame(maxWidth: .infinity, minHeight: 82)
    .glassMorphism(cornerRadius: Radius.sm)
    .accessibilityElement(children: .combine)
  }
}

// MARK: - Previews
#Preview {
  InfoCardsRow(place: SampleData.places[0])
    .padding()
}
