//
//  PagingImageView.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/02/2026.
//

import SwiftUI

/// Swipeable photo gallery with page dots.
struct PagingImageView: View {

  // MARK: - Properties
  /// Bundled asset names or URLs.
  let images: [String]

  // MARK: - Private Properties
  @State private var currentID: Int? = 0

  // MARK: - Body
  var body: some View {
    ScrollView(.horizontal) {
      LazyHStack(spacing: 0) {
        ForEach(images.indices, id: \.self) { index in
          PlaceImage(source: images[index])
            .containerRelativeFrame(.horizontal)
            .id(index)
        }
      }
      .scrollTargetLayout()
    }
    .scrollIndicators(.hidden)
    .scrollTargetBehavior(.paging)
    .scrollPosition(id: $currentID)
    .overlay(alignment: .bottom) {
      if images.count > 1 {
        HStack(spacing: Spacing.xs) {
          ForEach(images.indices, id: \.self) { index in
            Circle()
              .frame(width: 8, height: 8)
              .foregroundStyle(currentID == index ? .white : .white.opacity(0.5))
          }
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, 6)
        .background(.black.opacity(0.25), in: Capsule())
        .padding(.bottom, Spacing.xxl + Spacing.md)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Photo \((currentID ?? 0) + 1) of \(images.count)")
      }
    }
    .accessibilityElement(children: .contain)
  }
}

// MARK: - Previews
#Preview {
  VStack {
    PagingImageView(images: ["petra-monastery-above", "petra-monastery-cave-frame", "petra-treasury-camels"])
      .frame(height: 300)
    Spacer()
  }
}
