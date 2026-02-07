//
//  TabContentScroll.swift
//  CPGAA
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct AboutSectionView: View {
  
  // MARK: - Body
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        ExpandableText(
          text: "Petra (Arabic: ٱلْبَتْراء‎, romanized: Al-Batrāʾ; Ancient Greek: Πέτρα, lit. 'Rock'), originally known to its inhabitants as Raqmu (Nabataean Aramaic: 𐢛𐢚𐢒‎ or 𐢛𐢚𐢓𐢈‎, *Raqēmō), is an ancient city and archaeological site in southern Jordan. Famous for its rock-cut architecture and water conduit systems, Petra is also called the \"Rose City\" because of the colour of the sandstone from which it is carved. The city is one of the New 7 Wonders of the World and a UNESCO World Heritage Site.",
          lineLimit: 3
        )
        .padding()
        .glassMorphism(shadowRadius: 0)
        
        KeyFactsSection()
        
        /// Photo Challenge Card
        
        PhotoChallengeCard()
        
        Divider()
        
        
        
      }
      .padding(.bottom, 40)
      .padding(.top)
    }
    .scrollIndicators(.hidden)
    
    Button {
      
    } label: {
      HStack {
        Image(.ticket)
          .resizable()
          .renderingMode(.template)
          .frame(width: 24, height: 24)

        Text("Book Ticket")
      }
    }
    .buttonStyle(RoundedGradientButtonStyle())
    
  }
}

struct KeyFactsSection: View {
  
  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Key Facts")
        .font(.title3)
        .fontWeight(.bold)
        .foregroundStyle(.primary)
      
      ForEach(0..<3) { _ in
        KeyFactRow()
      }
    }
  }
}

struct KeyFactRow: View {
  
  // MARK: - Body
  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "star")
        .foregroundColor(.orangePrime)
        .font(.system(size: 14))
      Text("Built in")
        .font(.subheadline)
        .foregroundColor(.secondary)
      Text("5th Century BCE")
        .font(.subheadline)
        .foregroundColor(.primary)
        .fontWeight(.bold)
    }
  }
}
