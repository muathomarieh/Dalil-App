//
//  EmptyStateView.swift
//  Dalil
//
//  Created by Muath Omarieh on 07/02/2026.
//

import SwiftUI

struct EmptyStateView: View {
  
  var body: some View {
    
    VStack(spacing: 24) {
      
      ZStack {
        
        Circle()
          .fill(
            RadialGradient.gradientGlowBehindRobot
          )
          .frame(width: 260, height: 260)
          .blur(radius: 28)
          .accessibilityHidden(true)
          .shadow(color: Color.blue.opacity(0.25), radius: 30, x: 0, y: 10)
        
        Image(.cute3DRobotJo)
          .resizable()
          .scaledToFit()
          .frame(width: 180, height: 180)
          .shadow(color: .black.opacity(0.25), radius: 1, x: 0, y: 10)
          .accessibilityHidden(true)
      }
      
      VStack(spacing: 12) {
        Text("Hi! I'm your Dalil guide")
          .font(.title2.bold())
          .foregroundStyle(.primary)
        
        Text("Ask me about places to visit, local food or the history behind a site.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 40)
      }
      
    }
    
  }
  
}

// MARK: - Previews
#Preview {
  EmptyStateView()
}
