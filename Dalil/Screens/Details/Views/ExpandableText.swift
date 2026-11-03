//
//  ExpandableText.swift
//  CPGAA
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct ExpandableText: View {
  
  // MARK: - Properties
  let text: String
  let lineLimit: Int
  
  // MARK: - Private Properties
  @State private var isExpanded: Bool = false
  @State private var isTruncated: Bool = false
  
  // MARK: - Body
  var body: some View {
    
    VStack(alignment: .leading, spacing: 12) {
      
      Text(text)
        .font(.body)
        .foregroundStyle(.secondary)
        .lineLimit(isExpanded ? nil : lineLimit)
        .lineSpacing(6)
      
      Button(action: {
        withAnimation(.easeInOut(duration: 0.3)) {
          isExpanded.toggle()
        }
      }) {
        HStack(spacing: 4) {
          Text(isExpanded ? "Read Less" : "Read More")
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.primaryCoral)
          
          Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(.primaryCoral)
            .rotationEffect(.degrees(isExpanded ? 0 : 0))
            .animation(.easeInOut(duration: 0.3), value: isExpanded)
        }
      }
      
    }
    
  }
}

// MARK: - Preview

#Preview {
  
  ExpandableText(
    text: "Petra (Arabic: ٱلْبَتْراء‎, romanized: Al-Batrāʾ; Ancient Greek: Πέτρα, lit. 'Rock'), originally known to its inhabitants as Raqmu (Nabataean Aramaic: 𐢛𐢚𐢒‎ or 𐢛𐢚𐢓𐢈‎, *Raqēmō), is an ancient city and archaeological site in southern Jordan. Famous for its rock-cut architecture and water conduit systems, Petra is also called the \"Rose City\" because of the colour of the sandstone from which it is carved. The city is one of the New 7 Wonders of the World and a UNESCO World Heritage Site.",
    lineLimit: 3
  )
  .padding()
  .glassMorphism()
  .padding()
}
