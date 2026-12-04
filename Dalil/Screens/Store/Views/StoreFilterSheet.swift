//
//  StoreFilterSheet.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Sort, category and city refinements for the results grid.
struct StoreFilterSheet: View {

  // MARK: - Properties
  let kind: ProductKind?
  let onApply: (ProductQuery) -> Void

  @State private var draft: ProductQuery
  @Environment(\.dismiss) private var dismiss

  // MARK: - Init
  init(refinements: ProductQuery, kind: ProductKind?, onApply: @escaping (ProductQuery) -> Void) {
    self.kind = kind
    self.onApply = onApply
    _draft = State(initialValue: refinements)
  }

  // MARK: - Body
  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 28) {
          section("Sort by") {
            VStack(spacing: 0) {
              ForEach(ProductSort.allCases) { sort in
                Button {
                  draft.sort = sort
                } label: {
                  HStack {
                    Text(sort.title).foregroundStyle(.primary)
                    Spacer()
                    if draft.sort == sort {
                      Image(systemName: "checkmark").foregroundStyle(Color.accentBrand).fontWeight(.bold)
                    }
                  }
                  .padding(.vertical, 12)
                  .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(draft.sort == sort ? .isSelected : [])
                if sort != ProductSort.allCases.last { Divider() }
              }
            }
            .padding(.horizontal, 16)
            .storeCard(cornerRadius: 16)
          }

          section("Category") {
            ChipFlow(
              options: categories,
              selection: draft.category,
              title: { $0.title },
              symbol: { $0.symbolName }
            ) { draft.category = $0 }
          }

          if kind != .digital {
            section("City") {
              ChipFlow(options: StoreCity.all, selection: draft.city, title: { $0 }, symbol: { _ in "mappin" }) { draft.city = $0 }
            }
          }
        }
        .padding(Spacing.screen)
      }
      .background(Color.appBackground.ignoresSafeArea())
      .navigationTitle("Sort & filter")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button("Reset") { draft = ProductQuery() }
            .disabled(draft.refinementCount == 0)
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") {
            onApply(draft)
            dismiss()
          }
          .fontWeight(.semibold)
        }
      }
    }
    .presentationDetents([.medium, .large])
    .sensoryFeedback(.selection, trigger: draft)
  }

  // MARK: - Helpers

  private var categories: [ProductCategory] {
    kind.map(ProductCategory.categories(for:)) ?? ProductCategory.allCases
  }

  private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Eyebrow(text: title)
      content()
    }
  }
}

/// Wrapping chips with single, toggleable selection.
private struct ChipFlow<Option: Hashable>: View {
  let options: [Option]
  let selection: Option?
  let title: (Option) -> String
  let symbol: (Option) -> String
  let onSelect: (Option?) -> Void

  var body: some View {
    FlowLayout(spacing: 8) {
      ForEach(options, id: \.self) { option in
        let isSelected = option == selection
        Button {
          onSelect(isSelected ? nil : option)
        } label: {
          Label(title(option), systemImage: symbol(option))
            .font(.subheadline.weight(.medium))
            .foregroundStyle(isSelected ? .white : .primary)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background {
              if isSelected {
                Capsule().fill(LinearGradient.coral)
              } else {
                Capsule().strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
              }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
  }
}

/// Minimal flow layout: rows of subviews that wrap at the proposed width.
struct FlowLayout: SwiftUI.Layout {
  var spacing: CGFloat = 8

  func sizeThatFits(proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout ()) -> CGSize {
    let rows = arrange(subviews, width: proposal.width ?? .infinity)
    let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
    let width = rows.map(\.width).max() ?? 0
    return CGSize(width: proposal.width ?? width, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout ()) {
    var y = bounds.minY
    for row in arrange(subviews, width: bounds.width) {
      var x = bounds.minX
      for index in row.indices {
        let size = subviews[index].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height))
        x += size.width + spacing
      }
      y += row.height + spacing
    }
  }

  private struct Row {
    var indices: [Int] = []
    var width: CGFloat = 0
    var height: CGFloat = 0
  }

  private func arrange(_ subviews: LayoutSubviews, width: CGFloat) -> [Row] {
    var rows: [Row] = [Row()]
    for index in subviews.indices {
      let size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
      let extra = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
      if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].indices.isEmpty {
        rows.append(Row())
      }
      let rowIndex = rows.count - 1
      rows[rowIndex].width += rows[rowIndex].indices.isEmpty ? size.width : size.width + spacing
      rows[rowIndex].height = max(rows[rowIndex].height, size.height)
      rows[rowIndex].indices.append(index)
    }
    return rows
  }
}

// MARK: - Previews
#Preview {
  Color.clear.sheet(isPresented: .constant(true)) {
    StoreFilterSheet(refinements: ProductQuery(), kind: nil) { _ in }
  }
}
