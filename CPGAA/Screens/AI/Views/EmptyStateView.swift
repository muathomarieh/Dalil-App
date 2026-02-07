//
//  EmptyStateView.swift
//  CPGAA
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
          .shadow(color: Color.blue.opacity(0.25), radius: 30, x: 0, y: 10)
        
        Image(.cute3DRobotJo)
          .resizable()
          .scaledToFit()
          .frame(width: 180, height: 180)
          .shadow(color: .black.opacity(0.25), radius: 1, x: 0, y: 10)
      }
      
      VStack(spacing: 12) {
        Text("Hi! I'm Fisca")
          .font(.title2)
          .fontWeight(.bold)
          .foregroundStyle(
            LinearGradient(
              gradient: Gradient(stops: [
                .init(color: .white, location: 0.0),
                .init(color: .white.opacity(0.95), location: 0.4),
                .init(color: Color(red: 0.80, green: 0.90, blue: 1.0), location: 0.75),
                .init(color: .white.opacity(0.9), location: 1.0)
              ]),
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            )
          )
        
        Text("How can I help you today?")
          .font(.subheadline)
          .foregroundColor(.secondary)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 40)
      }
      
    }
    
  }
  
}
