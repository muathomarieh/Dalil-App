//
//  CitiesExplorerHeader.swift
//  Dalil
//
//  Created by Muath Omarieh on 05/02/2026.
//

import SwiftUI

/// Hero card at the top of Home. Sits below the status bar so the clock stays readable in both color schemes.
struct CitiesExplorerHeader: View {

  // MARK: - Body
  var body: some View {
    Color.black
      .overlay {
        Image(.gateForPetra)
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
      .overlay(alignment: .bottomLeading) {
        Text("Explore the \(Text("Kingdom").foregroundStyle(Color.accentBrand))")
          .foregroundStyle(.white)
          .font(.screenTitle)
          .minimumScaleFactor(0.7)
          .lineLimit(2)
          .padding(.horizontal, Spacing.lg)
          .padding(.bottom, 44)
          .accessibilityAddTraits(.isHeader)
      }
      .frame(height: 180)
      .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
  }
}

// MARK: - Previews
#Preview {
  CitiesExplorerHeader()
    .padding()
}
