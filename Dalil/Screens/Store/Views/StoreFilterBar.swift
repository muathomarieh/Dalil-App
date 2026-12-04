//
//  StoreFilterBar.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Search field plus the All · Experiences · Souvenirs · Digital chips. The selection capsule slides between chips.
struct StoreFilterBar: View {

  // MARK: - Properties
  @Binding var searchText: String
  @Binding var filter: StoreFilter
  let refinementCount: Int
  let onRefine: () -> Void

  @Namespace private var selection
  @FocusState private var isSearchFocused: Bool

  // MARK: - Body
  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 10) {
        HStack(spacing: 10) {
          Image(systemName: "magnifyingglass")
            .foregroundStyle(Color.textSecondary)
          TextField("Search crafts, tours, guides…", text: $searchText)
            .focused($isSearchFocused)
            .submitLabel(.search)
            .autocorrectionDisabled()
          if !searchText.isEmpty {
            Button {
              searchText = ""
            } label: {
              Image(systemName: "xmark.circle.fill").foregroundStyle(Color.textSecondary)
            }
            .accessibilityLabel("Clear search")
          }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .glassEffect(.regular, in: Capsule())

        Button(action: onRefine) {
          GlassIconLabel(systemName: "slider.horizontal.3", size: 48)
            .overlay(alignment: .topTrailing) {
              BadgeView(count: refinementCount, backgroundColor: .accentBrand)
                .offset(x: 2, y: -2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sort and filter")
        .accessibilityValue(refinementCount == 0 ? Text(verbatim: "") : Text("\(refinementCount) active"))
      }
      .padding(.horizontal, Spacing.screen)

      ScrollView(.horizontal) {
        HStack(spacing: 8) {
          ForEach(StoreFilter.allCases) { option in
            chip(option)
          }
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.vertical, 2)
      }
      .scrollIndicators(.hidden)
    }
    .sensoryFeedback(.selection, trigger: filter)
  }

  // MARK: - Subviews

  private func chip(_ option: StoreFilter) -> some View {
    let isSelected = option == filter
    return Button {
      withAnimation(.snappy(duration: 0.3)) { filter = option }
    } label: {
      Label(option.title, systemImage: option.symbolName)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(isSelected ? .white : .primary)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background {
          if isSelected {
            Capsule()
              .fill(LinearGradient.coral)
              .matchedGeometryEffect(id: "chip", in: selection)
          } else {
            Capsule().strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
          }
        }
        .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

// MARK: - Previews
#Preview {
  @Previewable @State var text = ""
  @Previewable @State var filter = StoreFilter.all
  StoreFilterBar(searchText: $text, filter: $filter, refinementCount: 1, onRefine: {})
    .background(Color.appBackground)
}
