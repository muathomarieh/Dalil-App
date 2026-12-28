//
//  EmptyStateView.swift
//  Dalil
//
//  Created by Muath Omarieh on 07/02/2026.
//

import SwiftUI

/// Greeting shown under the mascot before the first message.
struct EmptyStateView: View {

  // MARK: - Properties
  var placeName: String? = nil

  // MARK: - Body
  var body: some View {
    
    VStack(spacing: 24) {
      
      VStack(spacing: 12) {
        Text("Hi! I'm your Dalil guide")
          .font(.title2.bold())
          .foregroundStyle(.primary)
        
        Group {
          if let placeName {
            Text("Ask me anything about \(placeName): its history, what to see, tickets or the best time to visit.")
          } else {
            Text("Ask me about Petra, Wadi Rum or any other place in Jordan: its history, what to see and when to visit.")
          }
        }
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 40)

        Text("I can also open places and screens for you, or write a post draft.")
          .font(.footnote)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 40)
      }
      // Never cut short to make room for the keyboard.
      .fixedSize(horizontal: false, vertical: true)
      
    }
    
  }
  
}

// MARK: - Previews
#Preview {
  EmptyStateView()
}

#Preview("From a place") {
  EmptyStateView(placeName: "Qasr Kharana")
}
