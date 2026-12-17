//
//  WatchCategoryChips.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import SwiftUI

/// The Home category chips, sized for the wrist: icon-led capsules in a horizontal scroll.
struct WatchCategoryChips: View {

  // MARK: - Properties
  @Binding var selection: PlaceCategory

  // MARK: - Body
  var body: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal) {
        HStack(spacing: Spacing.xxs) {
          ForEach(PlaceCategory.allCases) { category in
            chip(for: category)
              .id(category)
          }
        }
        .padding(.horizontal, Spacing.xs)
      }
      .scrollIndicators(.hidden)
      .onChange(of: selection) { _, category in
        withAnimation { proxy.scrollTo(category, anchor: .center) }
      }
    }
  }

  // MARK: - Subviews
  private func chip(for category: PlaceCategory) -> some View {
    let isSelected = category == selection
    return Button {
      selection = category
    } label: {
      Label(category.title, systemImage: category.icon)
        .font(.footnote.weight(.semibold))
        .lineLimit(1)
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.xs)
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .background(isSelected ? Color.accentBrand : Color.subtleFill, in: .capsule)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

// MARK: - Previews
#Preview {
  WatchCategoryChips(selection: .constant(.cultural))
}
