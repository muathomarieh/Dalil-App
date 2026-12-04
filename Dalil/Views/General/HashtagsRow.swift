//
//  HashtagsRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// `#tag` chips.
struct HashtagsRow: View {

  // MARK: - Properties
  let hashtags: [String]

  // MARK: - Body
  var body: some View {
    if !hashtags.isEmpty {
      ScrollView(.horizontal) {
        HStack(spacing: Spacing.xs) {
          ForEach(hashtags, id: \.self) { tag in
            Text(verbatim: "#\(tag)")
              .font(.caption)
              .padding(.horizontal, Spacing.xs)
              .padding(.vertical, Spacing.xxs)
              .background(Color.accentBrand.opacity(0.15))
              .foregroundStyle(Color.accentBrand)
              .clipShape(RoundedRectangle(cornerRadius: Radius.xs))
          }
        }
      }
      .scrollIndicators(.hidden)
    }
  }
}

// MARK: - Previews
#Preview {
  HashtagsRow(hashtags: ["petra", "sunrise"])
    .padding()
}
