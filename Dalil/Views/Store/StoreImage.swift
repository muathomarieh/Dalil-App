//
//  StoreImage.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Fills its frame with a product / seller image from any source the store uses:
/// `https://…` (server), `file://…` (in-memory uploads), an asset name (`petra-monastery-above`) or `art:<palette>:<symbol>`.
/// Callers set the frame and clip shape.
struct StoreImage: View {

  // MARK: - Properties
  let source: String?
  var symbolScale: CGFloat = 0.34

  // MARK: - Body
  var body: some View {
    Color.mediumSlate
      .overlay { content }
      .clipped()
  }

  @ViewBuilder
  private var content: some View {
    switch StoreImageSource(source) {
    case .art(let palette, let symbol):
      StoreArtwork(palette: palette, symbol: symbol, symbolScale: symbolScale)
    case .asset(let name):
      Image(name)
        .resizable()
        .scaledToFill()
    case .file(let image):
      Image(uiImage: image)
        .resizable()
        .scaledToFill()
    case .remote(let url):
      AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
        switch phase {
        case .success(let image):
          image.resizable().scaledToFill()
        case .failure:
          StoreArtwork(palette: .dune, symbol: "photo", symbolScale: symbolScale)
        default:
          Color.subtleFill
            .overlay { ProgressView() }
        }
      }
    case .placeholder:
      StoreArtwork(palette: .dune, symbol: "photo", symbolScale: symbolScale)
    }
  }
}

/// Where a store image comes from.
enum StoreImageSource {
  case art(StoreArtPalette, symbol: String)
  case asset(String)
  case file(UIImage)
  case remote(URL)
  case placeholder

  init(_ source: String?) {
    guard let source, !source.isEmpty else { self = .placeholder; return }

    if source.hasPrefix("art:") {
      let parts = source.split(separator: ":").map(String.init)
      let palette = parts.count > 1 ? StoreArtPalette(rawValue: parts[1]) ?? .dune : .dune
      self = .art(palette, symbol: parts.count > 2 ? parts[2] : "sparkles")
    } else if source.hasPrefix("http"), let url = URL(string: source) {
      self = .remote(url)
    } else if source.hasPrefix("file:"), let url = URL(string: source),
              let image = UIImage(contentsOfFile: url.path(percentEncoded: false)) {
      self = .file(image)
    } else if UIImage(named: source) != nil {
      self = .asset(source)
    } else {
      self = .placeholder
    }
  }
}

// MARK: - Previews
#Preview {
  HStack {
    StoreImage(source: "petra-monastery-above").frame(width: 110, height: 140).clipShape(RoundedRectangle(cornerRadius: 16))
    StoreImage(source: "art:aurora:arkit").frame(width: 110, height: 140).clipShape(RoundedRectangle(cornerRadius: 16))
    StoreImage(source: nil).frame(width: 110, height: 140).clipShape(RoundedRectangle(cornerRadius: 16))
  }
}
