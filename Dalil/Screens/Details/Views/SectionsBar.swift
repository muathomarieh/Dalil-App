//
//  SectionsBar.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct SectionsBar: View {

  // MARK: - Properties
  @Binding var selectedTab: DetailsScreen.Section
  var animation: Namespace.ID

  // MARK: - Body
  var body: some View {
    HStack(spacing: 0) {
      ForEach(DetailsScreen.Section.allCases, id: \.self) { tab in
        Button {
          withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            selectedTab = tab
          }
        } label: {
          SectionLabel(tab: tab, isSelected: selectedTab == tab, animation: animation)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
      }
    }
  }
}

struct SectionLabel: View {

  // MARK: - Properties
  let tab: DetailsScreen.Section
  let isSelected: Bool
  let animation: Namespace.ID

  // MARK: - Body
  var body: some View {
    VStack(spacing: Spacing.xs) {
      Text(tab.rawValue)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(isSelected ? Color.accentBrand : Color.secondary)
        .frame(minHeight: 30)

      ZStack {
        Rectangle()
          .fill(Color.clear)
        if isSelected {
          Rectangle()
            .fill(.primaryCoral)
            .matchedGeometryEffect(id: "Tab", in: animation)
        }
      }
      .frame(height: 3)
    }
  }
}
