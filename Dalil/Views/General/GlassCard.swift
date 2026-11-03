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
  let cornerRadius: CGFloat
  var shadowRadius: CGFloat
  var blurRadius: CGFloat
  var borderOpacity: Double
  var lightColor: Color
  var lightRadius: CGFloat
  
  // MARK: - Body
  func body(content: Content) -> some View {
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
      .shadow(
        color: Color.black.opacity(colorScheme == .dark ? 0.4 : 0.1),
        radius: shadowRadius,
        x: 0,
        y: 10
      )
  }
}

extension View {
  func glassMorphism(
    cornerRadius: CGFloat = 24,
    shadowRadius: CGFloat = 1,
    blurRadius: CGFloat = 40,
    borderOpacity: Double = 0.2,
    lightColor: Color = Color.white.opacity(0.15),
    lightRadius: CGFloat = 100
  ) -> some View {
    self.modifier(
      GlassMorphismModifier(
        cornerRadius: cornerRadius,
        shadowRadius: shadowRadius,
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
