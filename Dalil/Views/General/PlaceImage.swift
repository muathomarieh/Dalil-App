//
//  PlaceImage.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Shows a place / post image that is either a bundled asset name or a remote URL.
/// Fills its frame; the caller sets the frame and clipping.
struct PlaceImage: View {

  // MARK: - Properties
  let source: String?

  // MARK: - Body
  var body: some View {
    Color.subtleFill
      .overlay {
        // URLs first: looking up a URL in the asset catalog fails slowly, on every redraw.
        if let source, let url = URL(string: source), url.scheme != nil {
          CachedImage(url: url) { phase in
            switch phase {
            case .success(let image):
              image
                .resizable()
                .scaledToFill()
            case .failure:
              placeholder
            default:
              ProgressView()
            }
          }
        } else if let source, UIImage(named: source) != nil {
          Image(source)
            .resizable()
            .scaledToFill()
        } else {
          placeholder
        }
      }
      .clipped()
      .accessibilityHidden(true)
  }

  // MARK: - Helpers
  private var placeholder: some View {
    Image(systemName: "photo")
      .font(.largeTitle)
      .foregroundStyle(.secondary)
  }
}

// MARK: - Previews
#Preview {
  VStack {
    PlaceImage(source: "petra-monastery-above").frame(height: 160)
    PlaceImage(source: nil).frame(height: 160)
  }
  .padding()
}
