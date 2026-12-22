//
//  PostCardBack.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

/// Back of a community card: who wrote it, the story, when and where, and a link to the place.
struct PostCardBack: View {

  // MARK: - Properties
  let post: Post
  /// `nil` when the post isn't linked to one of Dalil's places.
  let onVisit: (() -> Void)?

  // MARK: - Private Properties
  @Environment(\.openUserProfile) private var openUserProfile

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.md) {
      author

      Text(story)
        .font(.system(.title3, design: .serif))
        .italic()
        .foregroundStyle(Color.textPrimary)
        .lineSpacing(4)
        .fixedSize(horizontal: false, vertical: true)

      Spacer(minLength: 0)

      meta

      if let onVisit {
        Button(action: onVisit) {
          HStack {
            Text("Visit This")
            Spacer()
            Image(systemName: "plus")
          }
          .font(.headline)
          .foregroundStyle(.white)
          .padding(.horizontal, Spacing.lg)
          .frame(maxWidth: .infinity, minHeight: 52)
          .background(Color.accentBrand, in: Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(post.placeName.map { Text("Visit \($0)") } ?? Text("Visit this place"))
      }
    }
    .padding(Spacing.lg)
    .padding(.top, Spacing.xs)
  }

  // MARK: - Author
  private var author: some View {
    Button {
      openUserProfile(post.author.id)
    } label: {
      authorLabel
    }
    .buttonStyle(.plain)
    .accessibilityHint("Opens the profile")
  }

  private var authorLabel: some View {
    HStack(spacing: Spacing.sm) {
      ProfileImage(imageUrl: post.author.avatarURL, diameter: 48)
        .overlay(Circle().stroke(Color.accentBrand, lineWidth: 2))

      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text(post.author.displayName)
          .font(.headline)
          .foregroundStyle(Color.textPrimary)
          .lineLimit(1)
        Text("Explorer Lvl \(post.author.level)")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.purple)
          .padding(.horizontal, Spacing.xs)
          .padding(.vertical, 3)
          .background(Color.purple.opacity(0.18), in: RoundedRectangle(cornerRadius: Radius.xs))
      }
    }
    .accessibilityElement(children: .combine)
  }

  // MARK: - Meta
  private var meta: some View {
    HStack(spacing: Spacing.md) {
      Label(post.createdAt.formatted(.dateTime.month(.abbreviated).day().locale(.app)), systemImage: "calendar")
      if let location = post.location ?? post.placeName {
        Label(location, systemImage: "mappin.and.ellipse")
          .lineLimit(1)
      }
    }
    .font(.subheadline)
    .foregroundStyle(.secondary)
  }

  // MARK: - Helpers

  /// Photo posts may have no text; fall back to the title so the back is never empty.
  private var story: String {
    post.text.isEmpty ? (post.title ?? "") : post.text
  }
}

// MARK: - Previews
#Preview {
  PostCardBack(post: SampleData.posts[0], onVisit: {})
    .background(Color.surface)
    .padding()
}
