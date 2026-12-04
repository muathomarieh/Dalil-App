//
//  BottomSheetCard.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct BottomSheetCard: View {

  // MARK: - Properties
  let place: Place
  @Binding var selectedTab: DetailsScreen.Section
  var animation: Namespace.ID
  var narration: NarrationViewModel? = nil
  var reviews: ReviewsViewModel? = nil
  var onStartAR: () -> Void = {}
  var onStartChallenge: () -> Void = {}

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.lg) {
      TitleAndRatingRow(place: place)
      InfoCardsRow(place: place)

      SectionsBar(selectedTab: $selectedTab, animation: animation)

      VStack(spacing: 0) {
        Divider()

        switch selectedTab {
        case .about:
          AboutSectionView(place: place, narration: narration, onStartChallenge: onStartChallenge)
        case .reviews:
          if let reviews {
            ReviewsSectionView(place: place, viewModel: reviews)
          }
        case .arView:
          ARSectionView(onStart: onStartAR)
        case .more:
          MoreSectionView(place: place)
        }
      }
    }
    .padding(.horizontal, Spacing.screen)
    .padding(.top, Spacing.xl)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(
      UnevenRoundedRectangle(topLeadingRadius: Radius.lg, topTrailingRadius: Radius.lg)
        .fill(Color.appBackground)
        .ignoresSafeArea(edges: .bottom)
    )
    .offset(y: -Spacing.lg)
    .padding(.bottom, -Spacing.lg)
  }
}
