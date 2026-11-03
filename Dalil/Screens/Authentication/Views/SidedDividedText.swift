//
//  SidedDividedText.swift
//  CPGAA
//
//  Created by Muath Omarieh on 28/01/2026.
//

import SwiftUI

struct SidedDividedText: View {
  
  // MARK: - Body
  var body: some View {
    
    HStack {
      Rectangle()
        .fill(Color.secondary.opacity(0.3))
        .frame(height: 1)
        .frame(maxWidth: .infinity)
      
      Text("QUICK ACCESS")
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.secondary)
        .tracking(1.5)
      
      Rectangle()
        .fill(Color.secondary.opacity(0.3))
        .frame(height: 1)
        .frame(maxWidth: .infinity)
    }
    .padding(.horizontal)
    
  }
}

// MARK: - Previews
#Preview {
  SidedDividedText()
}
