//
//  QuotePostView.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

/// Card front for a text-only post.
struct QuotePostView: View {

  // MARK: - Properties
  let post: Post
  let onLike: () -> Void
  /// `nil` when the post isn't linked to a place.
  let onVisit: (() -> Void)?

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      HStack(spacing: Spacing.xs) {
        ProfileImage(imageUrl: post.author.avatarURL, diameter: 36)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(post.author.displayName)
            .font(.subheadline.bold())
            .foregroundStyle(.primary)
          Text("Explorer · Level \(post.author.level)")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, Spacing.xxs)
            .padding(.vertical, 2)
            .background(Color.purple.opacity(0.12))
            .foregroundStyle(.purple)
            .clipShape(RoundedRectangle(cornerRadius: Radius.xs))
        }
      }
      .accessibilityElement(children: .combine)

      if let title = post.title {
        Text(title)
          .font(.cardTitle)
          .foregroundStyle(.primary)
      }

      Text(post.text)
        .quoteTextStyle()

      HashtagsRow(hashtags: post.hashtags)

      PostMetaRow(post: post)

      HStack {
        if let onVisit {
          Button(action: onVisit) {
            Label("Visit \(post.placeName ?? "This Place")", systemImage: "arrow.right")
              .labelStyle(.titleTrailingIcon)
              .font(.footnote.weight(.bold))
              .padding(.horizontal, Spacing.md)
              .frame(minHeight: Layout.minTapTarget)
              .background(Color.button, in: Capsule())
              .foregroundStyle(.white)
          }
          .buttonStyle(PressableButtonStyle())
        }
        Spacer(minLength: Spacing.xs)
        LikeButton(isLiked: post.likedByMe, count: post.likesCount, action: onLike)
      }
    }
    .padding(Spacing.md)
  }
}

/// Date and location line.
struct PostMetaRow: View {

  // MARK: - Properties
  let post: Post

  // MARK: - Body
  var body: some View {
    HStack(spacing: Spacing.sm) {
      Label(post.createdAt.formatted(.relative(presentation: .named)), systemImage: "calendar")
      if let location = post.location ?? post.placeName {
        Label(location, systemImage: "mappin.and.ellipse")
          .lineLimit(1)
      }
    }
    .font(.caption)
    .foregroundStyle(.secondary)
  }
}

// MARK: - Previews
#Preview {
  QuotePostView(post: SampleData.posts[0], onLike: {}, onVisit: {})
    .padding()
}
