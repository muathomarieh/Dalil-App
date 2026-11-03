//
//  GlassCard.swift
//  Dalil
//
//  Created by Muath Omarieh on 30/01/2026.
//

import SwiftUI

struct GlassMorphismModifier: ViewModifier {

  // MARK: - Properties
  let cornerRadius: CGFloat
  let shadowRadius: CGFloat
  let blurRadius: CGFloat

  // MARK: - Private Properties
  @Environment(\.colorScheme) private var colorScheme

  // MARK: - Body
  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius)
    content
      .overlay(shape.stroke(LinearGradient.borderGradient, lineWidth: 1))
      .background {
        if colorScheme == .dark {
          LinearGradient.backgroundGradient.opacity(0.6)
            .blendMode(.softLight)
            .blur(radius: blurRadius)
        }
      }
      .glassEffect(.regular.tint(.primaryInverse), in: shape)
      .shadow(
        color: .black.opacity(colorScheme == .dark ? 0.4 : 0.1),
        radius: shadowRadius,
        x: 0,
        y: 10
      )
  }
}

extension View {
  /// Frosted glass card with a gradient hairline border.
  func glassMorphism(
    cornerRadius: CGFloat = Radius.xl,
    shadowRadius: CGFloat = 1,
    blurRadius: CGFloat = 40
  ) -> some View {
    modifier(GlassMorphismModifier(cornerRadius: cornerRadius, shadowRadius: shadowRadius, blurRadius: blurRadius))
  }
}

// MARK: - Previews
#Preview("glassMorphism - Dark") {
  ZStack {
    LinearGradient.backgroundGradient.ignoresSafeArea()
    Text("Basic Glass Card")
      .padding(Spacing.xl)
      .frame(maxWidth: 300)
      .glassMorphism()
  }
  .preferredColorScheme(.dark)
}

#Preview("glassMorphism - Light") {
  ZStack {
    LinearGradient.backgroundGradient.ignoresSafeArea()
    Text("Basic Glass Card")
      .padding(Spacing.xl)
      .frame(maxWidth: 300)
      .glassMorphism()
  }
  .preferredColorScheme(.light)
}
