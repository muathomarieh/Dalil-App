//
//  FloatingButtonView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 01/02/2026.
//

import SwiftUI

struct FloatingButtonView: View {
    // MARK: - Configuration
    let iconName: String
    let diameter: CGFloat
    let buttonColor: Color
    let fontColor: Color
    let action: () -> Void

    // Press feedback
    @GestureState private var isPressed: Bool = false

    init(
        iconName: String = "plus",
        diameter: CGFloat = 70,
        buttonColor: Color = .orangePrime,
        fontColor: Color = .white,
        action: @escaping () -> Void = {}
    ) {
        self.iconName = iconName
        self.diameter = diameter
        self.buttonColor = buttonColor
        self.fontColor = fontColor
        self.action = action
    }

    var body: some View {
      VStack {
        Spacer()
        HStack {
          Spacer()
          
          Button(action: action) {
            Image(systemName: iconName)
              .resizable()
              .scaledToFit()
              .foregroundStyle(fontColor)
              .padding(diameter * 0.28)
              .frame(width: diameter, height: diameter)
              .background(
                Circle()
                  .fill(buttonColor)
                  .shadow(radius: 4, x: 0, y: 4)
              )
              .scaleEffect(isPressed ? 0.95 : 1.0)
              .opacity(isPressed ? 0.97 : 1.0)
              .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isPressed)
          }
          .buttonStyle(.plain)
          .simultaneousGesture(
            DragGesture(minimumDistance: 0)
              .updating($isPressed) { _, state, _ in
                state = true
              }
          )
          .accessibilityLabel(Text("Floating Button"))
        }
      }
    }
}

#Preview {
    ZStack {
        Color(.systemBackground)
            .ignoresSafeArea()
      FloatingButtonView {
        
      }
      .padding(24)
      .padding(.bottom, 20)
    }
}
