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
        ProfileImage(
          imageUrl: nil,
          level: nil,
          diameter: 34
        )
        VStack(alignment: .leading, spacing: 0) {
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

#Preview("FlippableCardView - Dark Mode") {

  let samplePost = TravelPost(
    type: .quote(text: "A short quote to show on the front."),
    title: "Sample Title",
    authorName: "Preview User",
    authorImage: "person.circle",
    decoration: .pin(color: .red),
    location: "Preview City",
    tags: ["Preview", "Sample"],
    backDescription: "This is the back of the card. Add more detailed information or trip notes here for preview purposes."
  )
  
  ZStack {
    Color.darkSlate.ignoresSafeArea()
    VStack(spacing: 24) {
      FlippableCardView(
        decoration: .pin(color: .blue),
        front: QuotePostView(post: samplePost, quote: "Front: Tap to flip me!"),
        back: CardBackView(post: samplePost)
      )
      .frame(height: 300)
      .padding()
      
      FlippableCardView(
        decoration: .tape,
        front: PhotoPostView(post: samplePost, url: "https://images.unsplash.com/photo-1544015759-83e0dd35ebfb?q=80&w=600&auto=format&fit=crop"),
        back: QuotePostView(post: samplePost, quote: "Front: Tap to flip me!"),
      )
      .frame(height: 300)
      .padding()
    }
  }
  .preferredColorScheme(.dark)
}

#Preview("FlippableCardView - Light Mode") {

  let samplePost = TravelPost(
    type: .quote(text: "A short quote to show on the front."),
    title: "Sample Title",
    authorName: "Preview User",
    authorImage: "person.circle",
    decoration: .pin(color: .red),
    location: "Preview City",
    tags: ["Preview", "Sample"],
    backDescription: "This is the back of the card. Add more detailed information or trip notes here for preview purposes."
  )
  
  ZStack {
    Color.darkSlate.ignoresSafeArea()
    VStack(spacing: 24) {
      FlippableCardView(
        decoration: .pin(color: .blue),
        front: QuotePostView(post: samplePost, quote: "Front: Tap to flip me!"),
        back: CardBackView(post: samplePost)
      )
      .frame(height: 300)
      .padding()
      
      FlippableCardView(
        decoration: .tape,
        front: PhotoPostView(post: samplePost, url: "https://images.unsplash.com/photo-1544015759-83e0dd35ebfb?q=80&w=600&auto=format&fit=crop"),
        back: QuotePostView(post: samplePost, quote: "Front: Tap to flip me!"),
      )
      .frame(height: 300)
      .padding()
    }
  }
  .preferredColorScheme(.light)
}
