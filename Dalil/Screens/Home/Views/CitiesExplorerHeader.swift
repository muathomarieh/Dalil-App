//
//  CitiesExplorerHeader.swift
//  Dalil
//
//  Created by Muath Omarieh on 05/02/2026.
//

import SwiftUI

/// Full-bleed hero at the top of Home; Home extends it under the status bar.
struct CitiesExplorerHeader: View {

  // MARK: - Body
  var body: some View {
    Color.clear
      .frame(height: 180)
      .background {
        // The image reaches under the status bar; the header's layout stays 180pt below it.
        Color.black
          .overlay {
            Image(.petraMonasteryCaveFrame)
              .resizable()
              .scaledToFill()
              .accessibilityHidden(true)
          }
          .overlay {
            LinearGradient(
              stops: [
                .init(color: .clear, location: 0.3),
                .init(color: .black.opacity(0.65), location: 1)
              ],
              startPoint: .top,
              endPoint: .bottom
            )
          }
          .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: Radius.lg, bottomTrailingRadius: Radius.lg, style: .continuous))
          .ignoresSafeArea(edges: .top)
      }
      .overlay(alignment: .bottomLeading) {
        Text("Explore the \(Text("Kingdom").foregroundStyle(Color.accentBrand))")
          .foregroundStyle(.white)
          .font(.screenTitle)
          .minimumScaleFactor(0.7)
          .lineLimit(2)
          // Already a large title on a fixed-height photo; past this it runs into the SOS button.
          .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
          .padding(.horizontal, Spacing.lg)
          .padding(.bottom, 44)
          .accessibilityAddTraits(.isHeader)
      }
  }
}

// MARK: - Previews
#Preview {
  CitiesExplorerHeader()
    .padding()
}
