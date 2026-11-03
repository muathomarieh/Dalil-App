//
//  CategoriesView.swift
//  Dalil
//
//  Created by Muath Omarieh on 29/01/2026.
//

import SwiftUI

/// Horizontally scrolling row of selectable category chips.
struct CategoryChips<Item: Hashable & Identifiable>: View {

  // MARK: - Properties
  let items: [Item]
  @Binding var selection: Item
  let title: (Item) -> String
  let icon: (Item) -> String

  // MARK: - Body
  var body: some View {
    VStack(spacing: 0) {
      ScrollView(.horizontal) {
        HStack(spacing: Spacing.sm) {
          ForEach(items) { item in
            chip(for: item)
          }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs)
      }
      .scrollIndicators(.hidden)

      Divider()
    }
  }

  // MARK: - Helpers
  private func chip(for item: Item) -> some View {
    let isSelected = item == selection
    return Button {
      withAnimation(.snappy) { selection = item }
    } label: {
      Label(title(item), systemImage: icon(item))
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: Layout.minTapTarget)
        .background(
          Capsule()
            .fill(isSelected ? Color.accentBrand : Color.surface)
        )
        .overlay(
          Capsule()
            .stroke(Color.hairline, lineWidth: 1)
        )
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

/// Community category chips.
struct CategoriesView: View {

  // MARK: - Properties
  @Binding var selectedCategory: CommunityCategories

  // MARK: - Body
  var body: some View {
    CategoryChips(
      items: CommunityCategories.allCases,
      selection: $selectedCategory,
      title: { $0.rawValue.capitalized },
      icon: \.icon
    )
  }
}

// MARK: - Previews
#Preview {
  @Previewable @State var category: CommunityCategories = .Historical
  CategoriesView(selectedCategory: $category)
}
