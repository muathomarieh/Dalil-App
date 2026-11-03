//
//  SidedDividedText.swift
//  Dalil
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
      
      Text("Or continue with")
        .overlineStyle()
        .fixedSize()
      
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
