//
//  RatingStars.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import SwiftUI

/// Five stars for a 0...5 rating, with half stars for averages.
struct RatingStars: View {

  // MARK: - Properties
  let rating: Double
  var font: Font = .caption

  // MARK: - Body
  var body: some View {
    HStack(spacing: 2) {
      ForEach(1...5, id: \.self) { index in
        Image(systemName: symbol(for: index))
      }
    }
    .font(font)
    .foregroundStyle(.orange)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(rating.formatted(.number.precision(.fractionLength(0...1)))) out of 5 stars")
  }

  // MARK: - Helpers
  private func symbol(for index: Int) -> String {
    let star = Double(index)
    if rating >= star { return "star.fill" }
    if rating >= star - 0.5 { return "star.leadinghalf.filled" }
    return "star"
  }
}

// MARK: - Previews
#Preview {
  VStack {
    RatingStars(rating: 4.5, font: .title3)
    RatingStars(rating: 3)
    RatingStars(rating: 0)
  }
}
