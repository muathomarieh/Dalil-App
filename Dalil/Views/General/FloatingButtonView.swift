//
//  FloatingButtonView.swift
//  Dalil
//
//  Created by Muath Omarieh on 01/02/2026.
//

import SwiftUI

/// Circular action button pinned to the bottom-trailing corner of its container.
struct FloatingButtonView: View {

  // MARK: - Properties
  let iconName: String
  let accessibilityLabel: LocalizedStringKey
  let diameter: CGFloat
  let buttonColor: Color
  let fontColor: Color
  let action: () -> Void

  // MARK: - Init
  init(
    iconName: String = "plus",
    accessibilityLabel: LocalizedStringKey,
    diameter: CGFloat = 64,
    buttonColor: Color = .accentBrand,
    fontColor: Color = .white,
    action: @escaping () -> Void = {}
  ) {
    self.iconName = iconName
    self.accessibilityLabel = accessibilityLabel
    self.diameter = diameter
    self.buttonColor = buttonColor
    self.fontColor = fontColor
    self.action = action
  }

  // MARK: - Body
  var body: some View {
    Button(action: action) {
      Image(systemName: iconName)
        .resizable()
        .scaledToFit()
        .fontWeight(.semibold)
        .foregroundStyle(fontColor)
        .padding(diameter * 0.3)
        .frame(width: diameter, height: diameter)
        .background(
          Circle()
            .fill(buttonColor)
            .shadow(color: .black.opacity(0.25), radius: 6, x: 0, y: 4)
        )
    }
    .buttonStyle(PressableButtonStyle())
    .accessibilityLabel(accessibilityLabel)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
  }
}

// MARK: - Previews
#Preview {
  ZStack {
    Color.appBackground.ignoresSafeArea()
    FloatingButtonView(accessibilityLabel: "New post")
      .padding(Spacing.xl)
  }
}
