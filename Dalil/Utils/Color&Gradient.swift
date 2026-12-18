//
//  Color&Gradient.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

// `@MainActor` computed properties: the generated asset colors are main-actor isolated, so a
// nonisolated `static let` initializer could not read them.

@MainActor
extension LinearGradient {
  /// Brand gradient for primary buttons, badges and the user's chat bubbles.
  static var coral: LinearGradient {
    LinearGradient(
      colors: [.primaryCoral, .primaryGradientEnd],
      startPoint: .topLeading,
      endPoint: .bottomTrailing
    )
  }

  /// Emergency red: the SOS buttons and the Call 911 button.
  static var emergency: LinearGradient {
    LinearGradient(
      colors: [Color(red: 0.86, green: 0.15, blue: 0.15), Color(red: 0.70, green: 0.07, blue: 0.10)],
      startPoint: .topLeading,
      endPoint: .bottomTrailing
    )
  }

  static var backgroundGradient: LinearGradient {
    LinearGradient(
      colors: [.darkSlate, .mediumSlate, .lightSlate],
      startPoint: .top,
      endPoint: .bottom
    )
  }

  /// Darkens the bottom of a full-bleed photo so white text stays legible.
  static var gradientOverlay: LinearGradient {
    LinearGradient(
      stops: [
        .init(color: .black.opacity(0.0), location: 0.0),
        .init(color: .black.opacity(0.15), location: 0.25),
        .init(color: .black.opacity(0.45), location: 0.55),
        .init(color: .black.opacity(0.75), location: 0.8),
        .init(color: .black.opacity(0.8), location: 1.0)
      ],
      startPoint: .top,
      endPoint: .bottom
    )
  }

  /// Hairline border for glass cards.
  static var borderGradient: LinearGradient {
    LinearGradient(
      colors: [.primary.opacity(0.5), .primary.opacity(0.1)],
      startPoint: .topLeading,
      endPoint: .bottomTrailing
    )
  }
}

@MainActor
extension RadialGradient {
  static var gradientGlowBehindRobot: RadialGradient {
    RadialGradient(
      gradient: Gradient(stops: [
        .init(color: Color(red: 0.65, green: 0.80, blue: 1.0).opacity(0.9), location: 0.0),
        .init(color: Color(red: 0.50, green: 0.70, blue: 1.0).opacity(0.7), location: 0.25),
        .init(color: Color(red: 0.52, green: 0.86, blue: 0.98).opacity(0.6), location: 0.5),
        .init(color: Color(red: 0.62, green: 0.40, blue: 1.0).opacity(0.45), location: 0.75),
        .init(color: Color(red: 0.20, green: 0.30, blue: 0.60).opacity(0.25), location: 1.0)
      ]),
      center: .center,
      startRadius: 10,
      endRadius: 180
    )
  }
}
