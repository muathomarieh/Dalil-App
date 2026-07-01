//
//  AIChatScreenHeader.swift
//  CPGAA
//
//  Created by Muath Omarieh on 07/02/2026.
//

import SwiftUI

struct AIChatScreenHeader: View {
  var body: some View {
    VStack {
      ZStack(alignment: .bottom) {
        Color.clear
          .glassEffect(in: .rect)
        
        HStack(spacing: 16) {
          Button {
            // Back action
          } label: {
            Image(.rightArrow)
              .resizable()
              .renderingMode(.template)
              .frame(width: 24, height: 24)
              .rotationEffect(Angle(degrees: 180))
          }
          .foregroundStyle(.primary)
          
          ProfileImage(imageUrl: nil, diameter: 48)
          
          VStack(alignment: .leading, spacing: 4) {
            Text("AI Chatbot")
              .font(.title3)
              .fontWeight(.semibold)
            
            Text("Touch to start a new chat")
              .font(.subheadline)
              .fontWeight(.regular)
              .foregroundStyle(.secondary)
          }
          
          Spacer(minLength: 0)
          
          Button {
            // Menu action
          } label: {
            Image(.dots)
              .resizable()
              .renderingMode(.template)
              .frame(width: 32, height: 32)
          }
          .foregroundStyle(.primary)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
      }
      .frame(height: 130)
      
      Spacer()
    }
    .ignoresSafeArea()
    
  }
}

#Preview {
  AIChatScreenHeader()
}
