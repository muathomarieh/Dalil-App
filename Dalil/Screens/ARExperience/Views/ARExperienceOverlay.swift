//
//  ARExperienceOverlay.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/10/2026.
//

import SwiftUI

struct ARExperienceOverlay: View {

  // MARK: - Properties
  let title: String
  let subtitle: String
  let instruction: String?
  var showsReset: Bool = false
  var onClose: () -> Void
  var onReset: () -> Void = {}

  // MARK: - Body
  var body: some View {
    VStack {

      /// Top bar
      HStack(alignment: .center, spacing: 12) {
        Button(action: onClose) {
          Image(systemName: "xmark")
            .font(.headline.weight(.bold))
            .foregroundStyle(.primary)
        }
        .buttonStyle(CircleButton(diameter: 20))
        .accessibilityLabel("Close")

        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(.headline)
            .fontWeight(.bold)
            .foregroundStyle(.primary)
          Text(subtitle)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassMorphism(cornerRadius: 18)

        Spacer()

        if showsReset {
          Button(action: onReset) {
            Image(systemName: "arrow.counterclockwise")
              .font(.headline.weight(.bold))
              .foregroundStyle(.primary)
          }
          .buttonStyle(CircleButton(diameter: 20))
          .accessibilityLabel("Reset")
          .accessibilityHint("Lets you place the monument again")
          .transition(.scale.combined(with: .opacity))
        }
      }

      Spacer()

      /// Instruction
      if let instruction {
        Text(instruction)
          .font(.subheadline)
          .fontWeight(.semibold)
          .foregroundStyle(.primary)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 20)
          .padding(.vertical, 14)
          .glassMorphism(cornerRadius: 20)
          .contentTransition(.opacity)
          .padding(.bottom, 24)
      }
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 12)
    .animation(.easeInOut, value: instruction)
    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: showsReset)
  }
}

// MARK: - Previews
#Preview {
  ZStack {
    LinearGradient.backgroundGradient.ignoresSafeArea()
    ARExperienceOverlay(
      title: "Al-Khazneh",
      subtitle: "The Treasury of Petra",
      instruction: "Tap on the surface to place the monument",
      showsReset: true,
      onClose: {}
    )
  }
  .preferredColorScheme(.dark)
}
