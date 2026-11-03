//
//  PressableButtonStyle.swift
//  Dalil
//
//  Created by Muath Omarieh on 06/02/2026.
//

import SwiftUI

struct PressableButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
      .opacity(configuration.isPressed ? 0.8 : 1.0)
      .animation(.easeInOut(duration: 0.2), value: configuration.isPressed)
  }
}
