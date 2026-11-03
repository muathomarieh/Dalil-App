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
    case .silver: return [rgb(0x1E2430), rgb(0x4A5568), rgb(0x9AA7B8), rgb(0xD9DEE6)]
    case .mosaic: return [rgb(0x5C1F14), rgb(0xC8553D), rgb(0x1F6F78), rgb(0xF2A65A)]
    case .sea: return [rgb(0x072A40), rgb(0x0E7C86), rgb(0x6EC5C9), rgb(0xE3F4F1)]
    case .dune: return [rgb(0x3D1E6D), rgb(0xC8553D), rgb(0xF28F3B), rgb(0xFFD5A5)]
    case .night: return [rgb(0x070B1F), rgb(0x1B2A6B), rgb(0x5B3E96), rgb(0xE0B1CB)]
    case .spice: return [rgb(0x4A1F08), rgb(0xB5541C), rgb(0xE9A23B), rgb(0xF6D57A)]
    case .loom: return [rgb(0x3A0B24), rgb(0x9E2A2B), rgb(0x2B3A67), rgb(0xE09F3E)]
    case .aurora: return [rgb(0x120E2B), rgb(0x4B1D8F), rgb(0xEE6710), rgb(0xFF7F50)]
    case .gold: return [rgb(0x2E2008), rgb(0x8A6A1F), rgb(0xE8C468), rgb(0xFFF1C1)]
    case .rose: return [rgb(0x4A1820), rgb(0xB5525C), rgb(0xE8A598), rgb(0xF7D6C9)]
    }
  }

  private func rgb(_ value: UInt32) -> Color {
    Color(
      red: Double((value >> 16) & 0xFF) / 255,
      green: Double((value >> 8) & 0xFF) / 255,
      blue: Double(value & 0xFF) / 255
    )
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
