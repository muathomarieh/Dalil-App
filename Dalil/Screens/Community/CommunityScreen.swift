//
//  ContentView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

struct CommunityScreen: View {
  
  // MARK: - Private Properties
  @Environment(AppViewModel.self) private var appViewModel
  @State private var selectedCategory: CommunityCategories = .Trending
  @State private var isSearching: Bool = false
  @State private var searchText: String = ""
  @Namespace var searchAnimation
  
  let leftColumn: [TravelPost] = [
    TravelPost(
      type: .photo(url: "https://images.unsplash.com/photo-1544015759-83e0dd35ebfb?q=80&w=600&auto=format&fit=crop"),
      title: "Floating feeling is surreal 🌊", quote: "quote",
      authorName: "Lima K.",
      authorImage: "person.circle.fill",
      decoration: .tape,
      location: "DEAD SEA",
      tags: [],
      backDescription: "The salt concentration here is 34%, making you float effortlessly. We stayed at the Kempinski and went for a mud bath at sunset."
    ),
    TravelPost(
      type: .photo(url: "https://images.unsplash.com/photo-1579606863001-c88c22272e50?q=80&w=600&auto=format&fit=crop"), // Petra
      title: "The Treasury at dawn", quote: "quote",
      authorName: "Mike T.",
      authorImage: "mustache.fill",
      decoration: .pin(color: .blue),
      location: "Petra",
      tags: [],
      backDescription: "Arrived at 6 AM to beat the crowds. The light hitting the Al-Khazneh is magical. Make sure to wear comfortable shoes for the hike up."
    ),
    TravelPost(
      type: .photo(url: "https://images.unsplash.com/photo-1544015759-83e0dd35ebfb?q=80&w=600&auto=format&fit=crop"),
      title: "Floating feeling is surreal 🌊", quote: "quote",
      authorName: "Lima K.",
      authorImage: "person.circle.fill",
      decoration: .tape,
      location: "DEAD SEA",
      tags: [],
      backDescription: "The salt concentration here is 34%, making you float effortlessly. We stayed at the Kempinski and went for a mud bath at sunset."
    ),
    TravelPost(
      type: .photo(url: "https://images.unsplash.com/photo-1579606863001-c88c22272e50?q=80&w=600&auto=format&fit=crop"), // Petra
      title: "The Treasury at dawn", quote: "quote",
      authorName: "Mike T.",
      authorImage: "mustache.fill",
      decoration: .pin(color: .blue),
      location: "Petra",
      tags: [],
      backDescription: "Arrived at 6 AM to beat the crowds. The light hitting the Al-Khazneh is magical. Make sure to wear comfortable shoes for the hike up."
    ),
  ]
  
  let rightColumn: [TravelPost] = [
    TravelPost(
      type: .photo(url: "https://images.unsplash.com/photo-1626804475297-411d863b5285?q=80&w=600&auto=format&fit=crop"), // Food
      title: "Best Mansaf in Amman!", quote: "quote",
      authorName: "John D.",
      authorImage: "person.crop.circle",
      decoration: .pin(color: .green),
      location: "Amman",
      tags: ["Foodie", "Local"],
      backDescription: "Mansaf is the national dish of Jordan. Lamb cooked in fermented dried yogurt (jameed) and served with rice. Absolutely delicious."
    ),
    TravelPost(
      type: .quote(text: "Spent the night under a billion stars. The Bedouin tea was sweet and the silence was golden. Highly recommend the bubble tent experience!"),
      title: nil, quote: "quote",
      authorName: "Alex M.",
      authorImage: "person.fill",
      decoration: .pin(color: .purple),
      location: "Wadi Rum",
      tags: [],
      backDescription: "We booked a bubble tent in Wadi Rum. It gets cold at night, so bring layers! The jeep tour in the morning was the highlight."
    ),
    TravelPost(
      type: .quote(text: "Spent the night under a billion stars. The Bedouin tea was sweet and the silence was golden. Highly recommend the bubble tent experience!"),
      title: nil, quote: "quote",
      authorName: "Alex M.",
      authorImage: "person.fill",
      decoration: .pin(color: .purple),
      location: "Wadi Rum",
      tags: [],
      backDescription: "We booked a bubble tent in Wadi Rum. It gets cold at night, so bring layers! The jeep tour in the morning was the highlight."
    ),
    TravelPost(
      type: .photo(url: "https://images.unsplash.com/photo-1626804475297-411d863b5285?q=80&w=600&auto=format&fit=crop"), // Food
      title: "Best Mansaf in Amman!", quote: "quote",
      authorName: "John D.",
      authorImage: "person.crop.circle",
      decoration: .pin(color: .green),
      location: "Amman",
      tags: ["Foodie", "Local"],
      backDescription: "Mansaf is the national dish of Jordan. Lamb cooked in fermented dried yogurt (jameed) and served with rice. Absolutely delicious."
    ),
    TravelPost(
      type: .quote(text: "Spent the night under a billion stars. The Bedouin tea was sweet and the silence was golden. Highly recommend the bubble tent experience!"),
      title: nil, quote: "quote",
      authorName: "Alex M.",
      authorImage: "person.fill",
      decoration: .pin(color: .purple),
      location: "Wadi Rum",
      tags: [],
      backDescription: "We booked a bubble tent in Wadi Rum. It gets cold at night, so bring layers! The jeep tour in the morning was the highlight."
    ),
    TravelPost(
      type: .quote(text: "Spent the night under a billion stars. The Bedouin tea was sweet and the silence was golden. Highly recommend the bubble tent experience!"),
      title: nil, quote: "quote",
      authorName: "Alex M.",
      authorImage: "person.fill",
      decoration: .pin(color: .purple),
      location: "Wadi Rum",
      tags: [],
      backDescription: "We booked a bubble tent in Wadi Rum. It gets cold at night, so bring layers! The jeep tour in the morning was the highlight."
    )
  ]
  
  // MARK: - Body
  var body: some View {
    ZStack {
      VStack(spacing: 0) {
        
        
        TopBarView(userImageUrl: appViewModel.user?.avatarURL, hasNotifications: true, isSearching: $isSearching, searchAnimation: searchAnimation) {
          /// Notification
          
        } onProfileTap: {
          appViewModel.router.push(.profile)
        }
        
        if isSearching {
          SearchBar(text: $searchText)
            .matchedGeometryEffect(id: "SearchBar", in: searchAnimation)
            .padding()
        }
        
        CategoriesView(selectedCategory: $selectedCategory)
        
        ScrollView {
          HStack(alignment: .top, spacing: 16) {
            
            LazyVStack(spacing: 24) {
              ForEach(leftColumn) { post in
                renderFlippableCard(post)
              }
            }
            
//            LazyVStack(spacing: 24) {
//              ForEach(rightColumn) { post in
//                renderFlippableCard(post)
//              }
//            }
          }
          .padding()
        }
        .scrollIndicators(.hidden)
      }
      
      FloatingButtonView {
        appViewModel.router.push(.addPost)
      }
      .padding(24)
      .padding(.bottom, 20)
    }
    .background(Color.darkSlate.edgesIgnoringSafeArea(.all))
    
  }
  
  @ViewBuilder
  func renderFlippableCard(_ post: TravelPost) -> some View {
    FlippableCardView(decoration: post.decoration) {
      renderFrontContent(post)
    } back: {
      QuotePostView(post: post)
    }
  }
  
  @ViewBuilder
  func renderFrontContent(_ post: TravelPost) -> some View {
    switch post.type {
    case .photo(let url):
      PhotoPostView(post: post, url: url)
    case .quote(let text):
      QuotePostView(post: post)
    }
  }
}

// MARK: - Previews
#Preview("CommunityScreen - Dark Mode") {
  CommunityScreen()
    .preferredColorScheme(.dark)
    .environment(DependencyContainer.shared.makeAppViewModel())
}
#Preview("CommunityScreen - Light Mode") {
  CommunityScreen()
    .preferredColorScheme(.light)
    .environment(DependencyContainer.shared.makeAppViewModel())
}
