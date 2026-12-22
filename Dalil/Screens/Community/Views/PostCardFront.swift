//
//  PostCardFront.swift
//  Dalil
//
//  Created by Muath Omarieh on 01/12/2026.
//

import SwiftUI

/// Front of a community card: photo, title, hashtags, author, comments and likes.
struct PostCardFront: View {

  // MARK: - Properties
  let post: Post
  let onLike: () -> Void
  var onComments: () -> Void = {}

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      // Only a post with a photo gets a cover; a text-only story starts with its words.
      if let image = post.imageURLs.first {
        cover(image)
          // Grows when the back of the card is taller, so both faces share one height.
          .frame(minHeight: 260, maxHeight: .infinity)
          .clipped()
      }

      VStack(alignment: .leading, spacing: Spacing.xs) {
        if post.imageURLs.isEmpty {
          // The card is as tall as its back; the story sits in the middle of the spare height.
          Spacer(minLength: 0)
          story
          HashtagsRow(hashtags: post.hashtags)
          Spacer(minLength: Spacing.md)
        } else {
          Text(headline)
            .font(.title3.bold())
            .foregroundStyle(Color.textPrimary)
            .lineLimit(2)
          HashtagsRow(hashtags: post.hashtags)
        }

        PostFooter(post: post, onLike: onLike, onComments: onComments)
      }
      .padding(.horizontal, Spacing.md)
      .padding(.top, post.imageURLs.isEmpty ? Spacing.lg : Spacing.sm)
      .padding(.bottom, Spacing.xs)
      .frame(maxHeight: post.imageURLs.isEmpty ? .infinity : nil, alignment: .top)
    }
  }

  // MARK: - Cover
  private func cover(_ image: String) -> some View {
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
  }

  /// A text-only post: its title (when it has one) and its story.
  private var story: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      if let title = post.title {
        Text(title)
          .font(.title3.bold())
          .foregroundStyle(Color.textPrimary)
          .lineLimit(2)
      }
      Text(post.text)
        .font(.system(.body, design: .serif))
        .foregroundStyle(Color.textPrimary)
        .lineLimit(post.title == nil ? 8 : 6)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  // MARK: - Helpers

  /// Title, or the story's first line when the author left it empty.
  private var headline: String {
    if let title = post.title { return title }
    return post.text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
  }
}

// MARK: - Previews
#Preview {
  PostCardFront(post: SampleData.posts[0], onLike: {})
    .background(Color.surface)
    .padding()
}
