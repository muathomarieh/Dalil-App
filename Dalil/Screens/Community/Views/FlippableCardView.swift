//
//  FlippableCardView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

struct FlippableCardView<Front: View, Back: View>: View {
  
  // MARK: - Properties
  let decoration: Decoration
  let front: () -> Front
  let back: () -> Back
  
  // MARK: - Private Properties
  @State private var isFlipped = false
  @Namespace private var nameSpace
  
  // MARK: - Body
  var body: some View {
    
    ZStack(alignment: .top) {
      
      ZStack {
        Group {
          if !isFlipped {
            front()
          } else {
            back()
              .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
          }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        
      }
      .overlay(
        RoundedRectangle(cornerRadius: 16)
          .stroke(
            LinearGradient(
              colors: [
                Color.primary.opacity(0.7),
                Color.primary.opacity(0.2),
              ],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            ),
            lineWidth: 1
          )
      )
      .background {
//        LinearGradient.backgroundGradient.opacity(0.6)
//          .blendMode(.softLight)
//          .blur(radius: 10)
        Color(.systemGray6)
      }
      .clipShape(RoundedRectangle(cornerRadius: 16))
      .shadow(color: Color.black.opacity(0.2), radius: 5, x: 0, y: 2)
      .rotation3DEffect(
        .degrees(isFlipped ? 180 : 0),
        axis: (x: 0, y: 1, z: 0),
        anchor: .center,
        perspective: 0.8
      )
      .onTapGesture {
        withAnimation(.easeInOut(duration: 3)) {
          isFlipped.toggle()
        }
      }
      
      decorationView
    }
    //.rotationEffect(.degrees(Double.random(in: -2...2)))
    
  }
  
  @ViewBuilder
  var decorationView: some View {
    switch decoration {
    case .pin(let color):
      Image(systemName: "pin.fill")
        .resizable()
        .aspectRatio(contentMode: .fit)
        .frame(height: 24)
        .foregroundColor(color)
        .rotationEffect(.degrees(Double.random(in: -15...15)))
        .shadow(color: .black.opacity(0.2), radius: 1, x: 1, y: 1)
        .offset(x: 20, y: 0)
        .zIndex(1)
        .allowsHitTesting(false)
    case .tape:
      Rectangle()
        .fill(Color.yellow.opacity(0.4))
        .frame(width: 60, height: 15)
        .rotationEffect(.degrees(-3))
        .offset(y: 6)
        .zIndex(1)
        .allowsHitTesting(false)
      
    case .none:
      EmptyView()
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
