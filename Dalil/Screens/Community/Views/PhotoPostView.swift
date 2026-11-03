//
//  PhotoPostView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

struct PhotoPostView: View {
  
  // MARK: - Properties
  let post: TravelPost
  let url: String
  
  // MARK: - Private Properties
  @State private var loveIt: Bool = false
  
  // MARK: - Body
  var body: some View {
    
    VStack(alignment: .leading, spacing: 10) {
      
      ZStack(alignment: .bottomLeading) {
        
        AsyncImage(url: URL(string: url)) { phase in
          switch phase {
          case .success(let image):
            image
              .resizable()
              .aspectRatio(contentMode: .fill)
          default:
            Image(.petra5)
              .resizable()
          }
        }
        .frame(height: 220)
        .clipped()
      }
      
      VStack(alignment: .leading, spacing: 6) {
        if let title = post.title {
          Text(title)
            .font(.headline)
            .foregroundColor(.primary)
            .fixedSize(horizontal: false, vertical: true)
        }
        
        if !post.tags.isEmpty {
          HStack {
            ForEach(post.tags, id: \.self) { tag in
              Text("#\(tag)")
                .font(.caption2)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.orange.opacity(0.15))
                .foregroundColor(.orange)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
          }
        }
        
        HStack {
          ProfileImage(
            imageUrl: nil,
            level: nil,
            diameter: 24
          )
          
          
          Text(post.authorName)
            .font(.subheadline)
            .foregroundColor(.gray)

          Spacer()
          
          HStack {
            Image(systemName: loveIt ? "heart.fill" : "heart")
              .foregroundStyle(loveIt ? .red : .gray)
              .font(.subheadline)
              .onTapGesture {apGesture in
                withAnimation {
                  loveIt.toggle()
                }
              }
            Text(post.likesCount.formattedKMB())
              .foregroundStyle(Color.primary)
              .font(Font.subheadline.weight(.light))
              
          }
        }
        .padding(.top, 4)
      }
      .padding([.horizontal, .bottom], 12)
    }
    
  }
}

// MARK: - Previews
#Preview("FlippableCardView - Dark Mode") {
  Group {
    let samplePost = TravelPost(
      type: .quote(text: "A short quote to show on the front."),
      title: "Sample Title",
      quote: "Front: Tap to flip me!",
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
        FlippableCardView(decoration: .pin(color: .red)) {
          QuotePostView(post: samplePost)
        } back: {
          CardBackView(post: samplePost)
        }
        .padding()

        FlippableCardView(decoration: .tape) {
          PhotoPostView(post: samplePost, url: "https://images.unsplash.com/photo-1544015759-83e0dd35ebfb?q=80&w=600&auto=format&fit=crop")
        } back: {
          QuotePostView(post: samplePost)
        }
        .padding()
      }
    }
    .preferredColorScheme(.dark)
  }
}

#Preview("FlippableCardView - Light Mode") {
  Group {
    let samplePost = TravelPost(
      type: .quote(text: "A short quote to show on the front."),
      title: "Sample Title",
      quote: "Front: Tap to flip me!",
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
        FlippableCardView(decoration: .pin(color: .red)) {
          QuotePostView(post: samplePost)
        } back: {
          CardBackView(post: samplePost)
        }
        .padding()

        FlippableCardView(decoration: .tape) {
          PhotoPostView(post: samplePost, url: "https://images.unsplash.com/photo-1544015759-83e0dd35ebfb?q=80&w=600&auto=format&fit=crop")
        } back: {
          QuotePostView(post: samplePost)
        }
        .padding()
      }
    }
    .preferredColorScheme(.light)
  }
}
