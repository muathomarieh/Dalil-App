//
//  RoundedGradient.swift
//  Dalil
//
//  Created by Muath Omarieh on 27/01/2026.
//

import SwiftUI

/// Full-width coral call-to-action button.
struct RoundedGradientButtonStyle: ButtonStyle {

  func makeBody(configuration: Configuration) -> some View {
    RoundedGradientButton(configuration: configuration)
  }

  /// A view, so it can read `isEnabled` and dim the disabled state.
  private struct RoundedGradientButton: View {
    let configuration: Configuration
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
      configuration.label
        .font(.title3.weight(.semibold))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget)
        .padding(.vertical, Spacing.md)
        .background(LinearGradient.coral)
        .clipShape(RoundedRectangle(cornerRadius: Radius.md))
        .shadow(color: Color.primaryGradientEnd.opacity(isEnabled ? 0.4 : 0), radius: 15, x: 0, y: 8)
        .opacity(isEnabled ? (configuration.isPressed ? 0.95 : 1) : 0.5)
        .scaleEffect(configuration.isPressed ? 0.98 : 1)
        .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
  }
}

// MARK: - Previews
#Preview {
  VStack(spacing: Spacing.lg) {
    Button {} label: {
      Label("Sign In", systemImage: "arrow.forward")
    }
    Button("Disabled") {}
      .disabled(true)
  }
  .buttonStyle(RoundedGradientButtonStyle())
  .padding(Spacing.lg)
}
