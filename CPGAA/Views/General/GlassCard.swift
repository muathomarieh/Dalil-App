//
//  GlassCard.swift
//  CPGAA
//
//  Created by Muath Omarieh on 30/01/2026.
//

import SwiftUI

struct GlassMorphismModifier: ViewModifier {
  @Environment(\.colorScheme) var colorScheme
  
  // MARK: - Properties
  var cornerRadius: CGFloat = 24
  var blurRadius: CGFloat = 20
  var borderOpacity: Double = 0.2
  var lightColor: Color = Color.white.opacity(0.15)
  var lightRadius: CGFloat = 100
  
  func body(content: Content) -> some View {
    ZStack {
      content
        .overlay(
          RoundedRectangle(cornerRadius: cornerRadius)
            .stroke(
              LinearGradient(
                colors: [
                  Color.primary.opacity(0.7),
                  Color.primary.opacity(0.2),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              ),
              lineWidth: 1
            )
        )
        .background {
          if colorScheme == .dark {
            LinearGradient.backgroundGradient.opacity(0.6)
              .blendMode(.softLight)
              .blur(radius: blurRadius)
          }
        }
        .glassEffect(.regular.tint(.primaryInverse), in: RoundedRectangle(cornerRadius: cornerRadius))
        //.glassEffect(.clear, in: RoundedRectangle(cornerRadius: cornerRadius))
        .shadow(
          color: Color.black.opacity(colorScheme == .dark ? 0.9 : 0.1),
          radius: blurRadius,
          x: 0,
          y: 10
        )
    }
  }
}

extension View {
  func glassMorphism(
    cornerRadius: CGFloat = 24,
    blurRadius: CGFloat = 40,
    borderOpacity: Double = 0.2,
    lightColor: Color = Color.white.opacity(0.15),
    lightRadius: CGFloat = 100
  ) -> some View {
    self.modifier(
      GlassMorphismModifier(
        cornerRadius: cornerRadius,
        blurRadius: blurRadius,
        borderOpacity: borderOpacity,
        lightColor: lightColor,
        lightRadius: lightRadius
      )
    )
  }
}


// MARK: - Previews
#Preview("glassMorphism - Dark") {
  ZStack {
    LinearGradient.backgroundGradient.ignoresSafeArea()
    
    VStack(spacing: 20) {
      Text("Basic Glass Card")
        .padding(24)
        .frame(maxWidth: 300)
        .glassMorphism()
    }
  }
  .preferredColorScheme(.dark)
}

#Preview("glassMorphism - Light") {
  ZStack {
    LinearGradient.backgroundGradient.ignoresSafeArea()
    
    VStack(spacing: 20) {
      Text("Basic Glass Card")
        .padding(24)
        .frame(maxWidth: 300)
        .glassMorphism(lightColor: Color.black.opacity(0.4))
    }
  }
  .preferredColorScheme(.light)
}
