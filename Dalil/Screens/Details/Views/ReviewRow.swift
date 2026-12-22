//
//  ReviewRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import SwiftUI

/// One review: author avatar and name, date, stars and text. The user's own review gets an
/// Edit / Delete menu.
struct ReviewRow: View {

  // MARK: - Properties
  let review: Review
  var isMine = false
  var onEdit: () -> Void = {}
  var onDelete: () -> Void = {}

  // MARK: - Private Properties
  @Environment(\.openUserProfile) private var openUserProfile

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      HStack(spacing: Spacing.sm) {
        Button { openUserProfile(review.author.id) } label: {
          ProfileImage(imageUrl: review.author.avatarURL, diameter: 40)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(review.author.displayName)
        .accessibilityHint("Opens the profile")

        VStack(alignment: .leading, spacing: 2) {
          Text(isMine ? String(localized: "You") : review.author.displayName)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .lineLimit(1)
          Text(review.createdAt.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(.app)))
            .font(.caption)
            .foregroundStyle(.secondary)
        }

        Spacer(minLength: Spacing.xs)

        RatingStars(rating: Double(review.rating))

        if isMine {
          Menu {
            Button("Edit", systemImage: "pencil", action: onEdit)
            Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
          } label: {
            Image(systemName: "ellipsis")
              .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
              .contentShape(.rect)
          }
          .foregroundStyle(.secondary)
          .accessibilityLabel("Review options")
        }
      }

      if !review.text.isEmpty {
        Text(review.text)
          .font(.subheadline)
          .foregroundStyle(.primary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(Spacing.md)
    .frame(maxWidth: .infinity, alignment: .leading)
    .glassMorphism(cornerRadius: Radius.md, shadowRadius: 0)
    // The own review keeps its options menu reachable as a separate element.
    .accessibilityElement(children: isMine ? .contain : .combine)
  }
}

// MARK: - Previews
#Preview {
  VStack {
    ReviewRow(review: SampleData.reviews[0])
    ReviewRow(review: SampleData.reviews[2], isMine: true)
  }
  .padding()
}
