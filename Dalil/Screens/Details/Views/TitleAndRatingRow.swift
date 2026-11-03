//
//  TitleAndRatingRow.swift
//  CPGAA
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct TitleAndRatingRow: View {
  
  // MARK: - Body
  var body: some View {
    
    VStack(alignment: .leading, spacing: 6) {
      Text("Petra - The Rose City")
        .foregroundStyle(.primary)
        .font(.title)
        .fontWeight(.bold)
      
      HStack(spacing: 4) {
        Image(systemName: "star.fill")
          .foregroundColor(.orange)
        Text("4.8")
          .font(.headline)
          .fontWeight(.bold)
          .foregroundStyle(.primary)
        
        Text("(12K reviews)")
          .foregroundStyle(.secondary)
          .font(.subheadline)
        Text("·")
          .foregroundStyle(.secondary)
          .font(.subheadline)
        Text("Historical Site")
          .foregroundStyle(.secondary)
          .font(.subheadline)
        
        Spacer()
      }
    }
    
  }
}
