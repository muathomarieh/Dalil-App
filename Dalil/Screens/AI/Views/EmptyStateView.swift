//
//  EmptyStateView.swift
//  Dalil
//
//  Created by Muath Omarieh on 07/02/2026.
//

import SwiftUI

/// Greeting shown under the mascot before the first message.
struct EmptyStateView: View {
  
  var body: some View {
    
    VStack(spacing: 24) {
      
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
