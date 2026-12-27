//
//  BottomSheetCard.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

/// The place's title, rating and info cards, on a rounded card over the bottom of the photo.
struct BottomSheetCard: View {

  // MARK: - Properties
  let place: Place

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.lg) {
      TitleAndRatingRow(place: place)
      InfoCardsRow(place: place)
    }
    .padding(.horizontal, Spacing.screen)
    .padding(.top, Spacing.xl)
    .padding(.bottom, Spacing.sm)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      UnevenRoundedRectangle(topLeadingRadius: Radius.lg, topTrailingRadius: Radius.lg)
        .fill(Color.appBackground)
    )
    .offset(y: -Spacing.lg)
    .padding(.bottom, -Spacing.lg)
  }
}
