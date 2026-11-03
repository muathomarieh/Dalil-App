//
//  Text.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

/// Serif italic body used for quotes in community posts.
struct QuoteTextStyle: ViewModifier {
  func body(content: Content) -> some View {
    content
      .font(.system(.body, design: .serif))
      .italic()
      .foregroundStyle(Color.textPrimary)
      .lineSpacing(4)
      .fixedSize(horizontal: false, vertical: true)
  }
}

extension Text {
  func quoteTextStyle() -> some View {
    modifier(QuoteTextStyle())
  }
}

extension Int {
  /// Compact, localized count: 950 → "950", 1220 → "1.2K".
  var compactFormatted: String {
    formatted(.number.notation(.compactName))
  }
}
