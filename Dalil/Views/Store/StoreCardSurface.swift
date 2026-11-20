//
//  StoreCardSurface.swift
//  Dalil
//
//  Created by Muath Omarieh on 06/11/2026.
//

import SwiftUI

/// Lifted card container for Store items: inset content, slate surface and a visible border.
struct StoreCardSurface: ViewModifier {

  /// Outer corner radius; inner artwork should use `cornerRadius - padding` so the curves stay concentric.
  var cornerRadius: CGFloat
  var padding: CGFloat = 8

  func body(content: Content) -> some View {
    content
      .padding(padding)
      .padding(.bottom, 4)
      .background(Color.mediumSlate, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
      )
  }
}

extension View {
  /// Wraps a Store card in the shared surface (background + border).
  func storeCardSurface(cornerRadius: CGFloat, padding: CGFloat = 8) -> some View {
    modifier(StoreCardSurface(cornerRadius: cornerRadius, padding: padding))
  }
}
