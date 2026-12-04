//
//  ImageBackGroundView.swift
//  Dalil
//
//  Created by Muath Omarieh on 31/01/2026.
//

import SwiftUI

/// Full-bleed decorative photo with a bottom scrim.
struct ImageBackGroundView: View {

  // MARK: - Properties
  let image: ImageResource

  // MARK: - Body
  var body: some View {
    Color.black
      .overlay {
        Image(image)
          .resizable()
          .scaledToFill()
      }
      .clipped()
      .overlay {
        LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
      }
      .ignoresSafeArea()
      .accessibilityHidden(true)
  }
}

// MARK: - Previews
#Preview {
  ImageBackGroundView(image: .petraTreasuryCamels)
}
