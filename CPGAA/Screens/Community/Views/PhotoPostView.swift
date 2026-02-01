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
            .foregroundColor(.black)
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
              .foregroundStyle(Color.black)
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
  
  return  HStack {
    PhotoPostView(
      post: travelPost,
      url: ""
    )
    PhotoPostView(
      post: travelPost,
      url: ""
    )
  }
}
