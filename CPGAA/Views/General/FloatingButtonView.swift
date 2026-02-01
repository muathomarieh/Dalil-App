//
//  FloatingButtonView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 01/02/2026.
//

import SwiftUI

struct FloatingButtonView: View {
  
    var body: some View {
      VStack {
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
}

#Preview {
    FloatingButtonView()
}
