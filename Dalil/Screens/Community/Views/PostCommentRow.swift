//
//  PostCommentRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 21/12/2026.
//

import SwiftUI

/// One comment: author avatar and name, how long ago, and the text. Shows a Delete menu when the
/// viewer may delete it (their own comment, or any comment on their own post).
struct PostCommentRow: View {

  // MARK: - Properties
  let comment: PostComment
  var isMine = false
  var isPostAuthor = false
  var canDelete = false
  var isDeleting = false
  var onDelete: () -> Void = {}

  // MARK: - Private Properties
  @Environment(\.openUserProfile) private var openUserProfile

  // MARK: - Body
  var body: some View {
    HStack(alignment: .top, spacing: Spacing.sm) {
      Button { openUserProfile(comment.author.id) } label: {
        ProfileImage(imageUrl: comment.author.avatarURL, diameter: 36)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(comment.author.displayName)
      .accessibilityHint("Opens the profile")

      VStack(alignment: .leading, spacing: Spacing.xxs) {
        HStack(spacing: Spacing.xs) {
          Button { openUserProfile(comment.author.id) } label: {
            Text(isMine ? String(localized: "You") : comment.author.displayName)
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(Color.textPrimary)
              .lineLimit(1)
          }
          .buttonStyle(.plain)
          if isPostAuthor {
            Text("Author")
              .font(.caption2.weight(.semibold))
              .foregroundStyle(Color.accentBrand)
              .padding(.horizontal, Spacing.xs)
              .padding(.vertical, 2)
              .background(Color.accentBrand.opacity(0.15), in: Capsule())
          }
          // Formatted here: `Text(_:format:)` would swap in the device's locale.
          Text(comment.createdAt.formatted(.relative(presentation: .named).locale(.app)))
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }

        Text(comment.text)
          .font(.subheadline)
          .foregroundStyle(Color.textPrimary)
          .fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled)
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      if isDeleting {
        ProgressView()
          .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
      } else if canDelete {
        Menu {
          Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
        } label: {
          Image(systemName: "ellipsis")
            .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
            .contentShape(.rect)
        }
        .foregroundStyle(.secondary)
        .accessibilityLabel("Comment options")
      }
    }
    .padding(.vertical, Spacing.xs)
    // A deletable comment keeps its options menu reachable as a separate element.
    .accessibilityElement(children: canDelete ? .contain : .combine)
  }
}

// MARK: - Previews
#Preview {
  VStack {
    PostCommentRow(comment: SampleData.comments[0], isPostAuthor: true)
    PostCommentRow(comment: SampleData.comments[1], isMine: true, canDelete: true)
  }
  .padding()
}
