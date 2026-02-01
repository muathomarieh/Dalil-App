//
//  CircleButton.swift
//  CPGAA
//
//  Created by Muath Omarieh on 27/01/2026.
//

import SwiftUI

struct CircleButton: ButtonStyle {
  
  var diameter: CGFloat = 25
  var fontColor: Color = .primaryInverse
  var buttonColor: Color = .secondaryBackground
  var iconName: ImageResource = .google
  
  func makeBody(configuration: Configuration) -> some View {
    Image(iconName)
      .resizable()
      .foregroundStyle(fontColor)
      .frame(width: diameter, height: diameter)
      .padding()
      .background(
        Circle()
          .fill(buttonColor)
          .shadow(radius: 4, x: 0, y: 4)
      )
      .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
      .opacity(configuration.isPressed ? 0.97 : 1.0)
  }
}

#Preview {
  Button("") {
    
  }
  .buttonStyle(CircleButton())
}
