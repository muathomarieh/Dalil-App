//
//  QuotePostView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

struct QuotePostView: View {
  let post: TravelPost
  let quote: String
  
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      
      HStack {
        Circle()
          .fill(Color.orange.opacity(0.2))
          .frame(width: 36, height: 36)
          .overlay(Image(systemName: post.authorImage))
        
        VStack(alignment: .leading) {
          Text(post.authorName)
            .font(.subheadline)
            .fontWeight(.bold)
          Text("Explorer Lvl 5")
            .font(.caption2)
            .padding(2)
            .background(Color.purple.opacity(0.1))
            .foregroundColor(.purple)
            .cornerRadius(4)
        }
      }
      
      Text(quote)
        .customTextStyle()
        
      HStack {
        Image(systemName: "calendar")
        Text("Oct 20")
        if let loc = post.location {
          Image(systemName: "mappin.and.ellipse")
          Text(loc)
        }
      }
      .font(.caption)
      .foregroundColor(.gray)
      .padding(.vertical, 4)
      
      Button(action: {}) {
        HStack {
          Text("Visit This")
          Spacer()
          Image(systemName: "plus")
        }
        .font(.footnote.weight(.bold))
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
        .background(Color.button)
        .foregroundColor(.white)
        .cornerRadius(25)
      }
    }
    .padding(16)
  }
}

// MARK: - Previews

#Preview {
  // Build a TravelPost with the correct initializer signature
  let travelPost = TravelPost(
    type: .quote(text: "Exploring the hidden gems of Berlin this weekend!"),
    title: nil,
    authorName: "Muath Omarieh",
    authorImage: "person.crop.circle",
    decoration: .pin(color: .purple),
    location: "Berlin, Germany",
    tags: ["Inspiration", "City"],
    backDescription: "Some behind-the-scenes details about this Berlin adventure."
  )
  
  return QuotePostView(
    post: travelPost,
    quote: "Exploring the hidden gems of Berlin this weekend!"
  )
}
