//
//  StoreArtwork.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Dalil's illustrated placeholder: a mesh gradient in a desert / sea / night palette with an SF Symbol.
/// Used for digital items, logos and any listing without a photo.
struct StoreArtwork: View {

  // MARK: - Properties
  let palette: StoreArtPalette
  let symbol: String
  /// Symbol size relative to the shorter side.
  var symbolScale: CGFloat = 0.34

  // MARK: - Body
  var body: some View {
    GeometryReader { proxy in
      let side = min(proxy.size.width, proxy.size.height)
      ZStack {
        MeshGradient(
          width: 3, height: 3,
          points: [
            [0, 0], [0.5, 0], [1, 0],
            [0, 0.5], [0.62, 0.42], [1, 0.5],
            [0, 1], [0.45, 1], [1, 1]
          ],
          colors: palette.meshColors
        )

        /// Oversized, faded echo of the symbol for texture.
        Image(systemName: symbol)
          .font(.system(size: side * 0.95, weight: .ultraLight))
          .foregroundStyle(.white.opacity(0.07))
          .rotationEffect(.degrees(-14))
          .offset(x: proxy.size.width * 0.28, y: proxy.size.height * 0.22)

        Image(systemName: symbol)
          .font(.system(size: max(12, side * symbolScale), weight: .regular))
          .symbolRenderingMode(.hierarchical)
          .foregroundStyle(.white.opacity(0.92))
          .shadow(color: .black.opacity(0.25), radius: side * 0.04, y: side * 0.02)
      }
      .frame(width: proxy.size.width, height: proxy.size.height)
      .clipped()
    }
    .accessibilityHidden(true)
  }
}

/// Colour stories for `StoreArtwork`, named after Jordanian places and crafts.
enum StoreArtPalette: String, CaseIterable {
  case silver, mosaic, sea, dune, night, spice, loom, aurora, gold, rose

  private var stops: [Color] {
    switch self {
    case .silver: return [Color(hex: "1E2430"), Color(hex: "4A5568"), Color(hex: "9AA7B8"), Color(hex: "D9DEE6")]
    case .mosaic: return [Color(hex: "5C1F14"), Color(hex: "C8553D"), Color(hex: "1F6F78"), Color(hex: "F2A65A")]
    case .sea: return [Color(hex: "072A40"), Color(hex: "0E7C86"), Color(hex: "6EC5C9"), Color(hex: "E3F4F1")]
    case .dune: return [Color(hex: "3D1E6D"), Color(hex: "C8553D"), Color(hex: "F28F3B"), Color(hex: "FFD5A5")]
    case .night: return [Color(hex: "070B1F"), Color(hex: "1B2A6B"), Color(hex: "5B3E96"), Color(hex: "E0B1CB")]
    case .spice: return [Color(hex: "4A1F08"), Color(hex: "B5541C"), Color(hex: "E9A23B"), Color(hex: "F6D57A")]
    case .loom: return [Color(hex: "3A0B24"), Color(hex: "9E2A2B"), Color(hex: "2B3A67"), Color(hex: "E09F3E")]
    case .aurora: return [Color(hex: "120E2B"), Color(hex: "4B1D8F"), Color(hex: "EE6710"), Color(hex: "FF7F50")]
    case .gold: return [Color(hex: "2E2008"), Color(hex: "8A6A1F"), Color(hex: "E8C468"), Color(hex: "FFF1C1")]
    case .rose: return [Color(hex: "4A1820"), Color(hex: "B5525C"), Color(hex: "E8A598"), Color(hex: "F7D6C9")]
    }
  }

  /// Nine colours for a 3×3 mesh: dark top-left, light bottom-right.
  var meshColors: [Color] {
    let c = stops
    return [c[0], c[0], c[1],
            c[0], c[1], c[2],
            c[1], c[2], c[3]]
  }

  /// A stable palette for any string (e.g. a category name).
  static func stable(for key: String) -> StoreArtPalette {
    let sum = key.unicodeScalars.reduce(0) { $0 + Int($1.value) }
    return allCases[sum % allCases.count]
  }
}

// MARK: - Previews
#Preview {
  LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))], spacing: 12) {
    ForEach(StoreArtPalette.allCases, id: \.self) { palette in
      StoreArtwork(palette: palette, symbol: "sparkles")
        .frame(height: 120)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
  }
  .padding()
}
