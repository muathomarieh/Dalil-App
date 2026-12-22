//
//  PostFooter.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Author avatar + name on the leading side, comment and like buttons with counts on the trailing side.
struct PostFooter: View {

  // MARK: - Properties
  let post: Post
  let onLike: () -> Void
  let onComments: () -> Void

  // MARK: - Private Properties
  @Environment(\.openUserProfile) private var openUserProfile

  // MARK: - Body
  var body: some View {
    HStack(spacing: Spacing.xs) {
      Button {
        openUserProfile(post.author.id)
      } label: {
        HStack(spacing: Spacing.xs) {
          ProfileImage(imageUrl: post.author.avatarURL, diameter: 28)
            .accessibilityHidden(true)
          Text(post.author.displayName)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        .frame(minHeight: Layout.minTapTarget)
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityHint("Opens the profile")

      Spacer(minLength: Spacing.xs)

      CommentButton(count: post.commentsCount, action: onComments)
      LikeButton(isLiked: post.likedByMe, count: post.likesCount, action: onLike)
    }
  }
}

struct CommentButton: View {

  // MARK: - Properties
  let count: Int
  let action: () -> Void

  // MARK: - Body
  var body: some View {
    Button(action: action) {
      HStack(spacing: Spacing.xxs) {
        Image(systemName: "bubble.right")
          .foregroundStyle(Color.secondary)
        Text(count.compactFormatted)
          .foregroundStyle(.primary)
          .monospacedDigit()
          .contentTransition(.numericText())
      }
      .font(.subheadline)
      .frame(minWidth: Layout.minTapTarget, minHeight: Layout.minTapTarget)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .animation(.snappy, value: count)
    .accessibilityLabel("Comments")
    .accessibilityValue("\(count) comments")
  }
}

struct LikeButton: View {

  // MARK: - Properties
  let isLiked: Bool
  let count: Int
  let action: () -> Void

  // MARK: - Body
  var body: some View {
    Button(action: action) {
      HStack(spacing: Spacing.xxs) {
        Image(systemName: isLiked ? "heart.fill" : "heart")
          .foregroundStyle(isLiked ? Color.red : Color.secondary)
          .contentTransition(.symbolEffect(.replace))
        Text(count.compactFormatted)
          .foregroundStyle(.primary)
          .monospacedDigit()
          .contentTransition(.numericText())
      }
      .font(.subheadline)
      .frame(minWidth: Layout.minTapTarget, minHeight: Layout.minTapTarget)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .sensoryFeedback(.selection, trigger: isLiked)
    .animation(.snappy, value: isLiked)
    .accessibilityLabel(isLiked ? "Unlike" : "Like")
    .accessibilityValue("\(count) likes")
  }
}
