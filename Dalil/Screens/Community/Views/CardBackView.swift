//
//  CardBackView.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

/// Back of a community card: the full story and where it happened.
struct CardBackView: View {

  // MARK: - Properties
  let post: Post
  let onVisit: (() -> Void)?

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      Label("Trip Details", systemImage: "info.circle.fill")
        .font(.headline)
        .foregroundStyle(Color.accentBrand)
        .accessibilityAddTraits(.isHeader)

      Divider()

      Text(post.text)
        .font(.body)
        .foregroundStyle(.primary)
        .fixedSize(horizontal: false, vertical: true)

      PostMetaRow(post: post)

      if let onVisit, let placeName = post.placeName {
        Button(action: onVisit) {
          Label("Open \(placeName)", systemImage: "map")
            .font(.subheadline.weight(.semibold))
            .frame(minHeight: Layout.minTapTarget)
        }
        .tint(Color.accentBrand)
      }

      Spacer(minLength: 0)

      Text("Tap to flip back")
        .font(.caption)
        .italic()
        .foregroundStyle(.tertiary)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
    .padding(Spacing.lg)
    .frame(minHeight: 220, alignment: .top)
  }
}

// MARK: - Previews
#Preview {
  CardBackView(post: SampleData.posts[0], onVisit: {})
    .padding()
}
