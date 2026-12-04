//
//  SellerStatTile.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// One dashboard number with an icon and caption.
struct SellerStatTile: View {

  // MARK: - Properties
  let symbol: String
  let value: String
  let title: LocalizedStringKey
  var isHighlighted = false

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Image(systemName: symbol)
        .font(.headline)
        .foregroundStyle(isHighlighted ? AnyShapeStyle(.white) : AnyShapeStyle(LinearGradient.coral))
      Text(value)
        .font(.title2.weight(.bold).monospacedDigit())
        .foregroundStyle(isHighlighted ? .white : .primary)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .contentTransition(.numericText())
      Text(title)
        .font(.caption)
        .foregroundStyle(isHighlighted ? .white.opacity(0.85) : Color.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(16)
    .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
    .background {
      if isHighlighted {
        RoundedRectangle(cornerRadius: 20, style: .continuous).fill(LinearGradient.coral)
      }
    }
    .modifier(TileSurface(isHighlighted: isHighlighted))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("\(Text(title)): \(value)"))
  }
}

private struct TileSurface: ViewModifier {
  let isHighlighted: Bool

  func body(content: Content) -> some View {
    if isHighlighted {
      content.shadow(color: Color.primaryGradientEnd.opacity(0.35), radius: 14, y: 8)
    } else {
      content.storeCard(cornerRadius: 20)
    }
  }
}
