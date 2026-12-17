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

  // MARK: - Private Properties
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  // MARK: - Body
  var body: some View {
    if dynamicTypeSize.isAccessibilitySize {
      // Whole words at large text sizes: the tabs keep their width and scroll.
      ScrollView(.horizontal) {
        tabs(spacing: Spacing.lg)
          .fixedSize()
      }
      .scrollIndicators(.hidden)
    } else {
      tabs(spacing: 0)
    }
  }

  private func tabs(spacing: CGFloat) -> some View {
    HStack(spacing: spacing) {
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
      Text(tab.title)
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
