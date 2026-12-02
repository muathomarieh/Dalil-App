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
            Text("Ask me about Petra, Qusayr Amra or Qasr Kharana: their history, what to see and when to visit.")
          }
        }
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

#Preview("From a place") {
  EmptyStateView(placeName: "Qasr Kharana")
}
