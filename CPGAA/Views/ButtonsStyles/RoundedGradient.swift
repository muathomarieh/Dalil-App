//
//  RoundedGradient.swift
//  CPGAA
//
//  Created by Muath Omarieh on 27/01/2026.
//

import SwiftUI

struct RoundedGradient: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack {
      configuration.label
      Image(systemName: "arrow.right")
    }
    .font(.system(size: 20, weight: .semibold))
    .foregroundStyle(.white)
    .frame(maxWidth: .infinity)
    .padding(.vertical, 22)
    .background(
      LinearGradient.coral
    )
    .clipShape(RoundedRectangle(cornerRadius: 16))
    .shadow(color: Color.primaryGradientEnd.opacity(0.4), radius: 15, x: 0, y: 8)
    .opacity(configuration.isPressed ? 0.95 : 1.0)
    .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
  }
}

#Preview {
  Button("Sign In") {
    
  }
  .buttonStyle(RoundedGradient())
  .padding(20)
}
