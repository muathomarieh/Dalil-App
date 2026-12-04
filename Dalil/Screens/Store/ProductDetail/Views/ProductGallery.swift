//
//  ProductGallery.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Paging photo gallery with capsule page indicator.
struct ProductGallery: View {

  // MARK: - Properties
  let images: [String]
  var height: CGFloat = 440

  @State private var page = 0

  // MARK: - Body
  var body: some View {
    TabView(selection: $page) {
      ForEach(Array(sources.enumerated()), id: \.offset) { index, source in
        StoreImage(source: source, symbolScale: 0.28)
          .tag(index)
          .accessibilityLabel("Photo \(index + 1) of \(sources.count)")
      }
    }
    .tabViewStyle(.page(indexDisplayMode: .never))
    .frame(height: height)
    .overlay(alignment: .bottom) {
      if sources.count > 1 {
        HStack(spacing: 6) {
          ForEach(sources.indices, id: \.self) { index in
            Capsule()
              .fill(.white.opacity(index == page ? 1 : 0.5))
              .frame(width: index == page ? 18 : 6, height: 6)
          }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .glassEffect(.regular.tint(.black.opacity(0.2)), in: Capsule())
        .padding(.bottom, 44)
        .animation(.snappy, value: page)
        .accessibilityHidden(true)
      }
    }
  }

  private var sources: [String?] {
    images.isEmpty ? [nil] : images.map(Optional.some)
  }
}

// MARK: - Previews
#Preview {
  ProductGallery(images: ["petra-monastery-above", "petra-monastery-cave-frame", "art:dune:sun.horizon.fill"])
}
