//
//  CardBackView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

struct CardBackView: View {
  
  // MARK: - Properties
  let post: TravelPost
  
  // MARK: - Body
  var body: some View {
    
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Image(systemName: "info.circle.fill")
          .foregroundColor(.orange)
        Text("Trip Details")
          .font(.headline)
          .foregroundColor(.gray)
        Spacer()
      }
      
      Divider()
      
      Text(post.backDescription)
        .font(.body)
        .foregroundColor(Color.black.opacity(0.8))
        .multilineTextAlignment(.leading)
      
      Spacer()
      
      HStack {
        Spacer()
        Text("Tap to flip back")
          .font(.caption)
          .italic()
          .foregroundColor(.gray.opacity(0.5))
        Spacer()
      }
    }
    .padding(20)
    .frame(minHeight: 250)
    
  }
}
