//
//  PostCardFront.swift
//  Dalil
//
//  Created by Muath Omarieh on 01/12/2026.
//

import SwiftUI

/// Front of a community card: photo, title, hashtags, author and likes.
struct PostCardFront: View {

  // MARK: - Properties
  let post: Post
  let onLike: () -> Void

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      cover
        // Grows when the back of the card is taller, so both faces share one height.
        .frame(minHeight: 260, maxHeight: .infinity)
        .clipped()

      VStack(alignment: .leading, spacing: Spacing.xs) {
        Text(headline)
          .font(.title3.bold())
          .foregroundStyle(Color.textPrimary)
          .lineLimit(2)

        HashtagsRow(hashtags: post.hashtags)

        PostFooter(post: post, onLike: onLike)
      }
      .padding(.horizontal, Spacing.md)
      .padding(.top, Spacing.sm)
      .padding(.bottom, Spacing.xs)
    }
  }

  // MARK: - Cover
  @ViewBuilder
  private var cover: some View {
    if let image = post.imageURLs.first {
      PlaceImage(source: image)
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
        .accessibilityHidden(true)
    } else {
      // Text-only story: an opening line on the category's colors instead of a photo.
      LinearGradient.coral
        .overlay {
          VStack(spacing: Spacing.sm) {
            Image(systemName: categoryIcon)
              .font(.largeTitle)
            Text(post.text)
              .font(.system(.title3, design: .serif))
              .italic()
              .multilineTextAlignment(.center)
              .lineLimit(4)
          }
          .foregroundStyle(.white)
          .padding(Spacing.xl)
        }
    }
  }

  // MARK: - Helpers

  /// Title, or the story's first line when the author left it empty.
  private var headline: String {
    if let title = post.title { return title }
    return post.text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
  }

  private var categoryIcon: String {
    CommunityCategories.allCases.first { $0.postCategory == post.category }?.icon ?? "text.quote"
  }
}

// MARK: - Previews
#Preview {
  PostCardFront(post: SampleData.posts[0], onLike: {})
    .background(Color.surface)
    .padding()
}
