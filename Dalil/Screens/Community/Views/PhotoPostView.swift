//
//  PhotoPostView.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

/// Card front for a post with photos.
struct PhotoPostView: View {

  // MARK: - Properties
  let post: Post
  let onLike: () -> Void

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      PlaceImage(source: post.imageURLs.first)
        .frame(height: 220)
        .overlay(alignment: .bottomLeading) {
          if let location = post.location ?? post.placeName {
            Label(location, systemImage: "mappin.and.ellipse")
              .font(.caption.weight(.semibold))
              .foregroundStyle(.white)
              .padding(.horizontal, Spacing.xs)
              .padding(.vertical, Spacing.xxs)
              .background(.black.opacity(0.45), in: Capsule())
              .padding(Spacing.sm)
          }
        }
        .overlay(alignment: .topTrailing) {
          if post.imageURLs.count > 1 {
            Label("\(post.imageURLs.count)", systemImage: "square.on.square")
              .font(.caption.weight(.semibold))
              .foregroundStyle(.white)
              .padding(.horizontal, Spacing.xs)
              .padding(.vertical, Spacing.xxs)
              .background(.black.opacity(0.45), in: Capsule())
              .padding(Spacing.sm)
              .accessibilityLabel("\(post.imageURLs.count) photos")
          }
        }

      VStack(alignment: .leading, spacing: Spacing.xs) {
        Text(post.title ?? post.text)
          .font(.cardTitle)
          .foregroundStyle(.primary)
          .lineLimit(3)

        HashtagsRow(hashtags: post.hashtags)

        PostFooter(post: post, onLike: onLike)
      }
      .padding([.horizontal, .bottom], Spacing.sm)
    }
  }
}

// MARK: - Previews
#Preview {
  var post = SampleData.posts[0]
  post.imageURLs = ["petra5", "Siq"]
  return PhotoPostView(post: post, onLike: {})
    .padding()
}
