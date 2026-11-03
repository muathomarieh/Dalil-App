//
//  ARSectionView.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/02/2026.
//

import SwiftUI

struct ARSectionView: View {

  // MARK: - Properties
  var onStart: () -> Void = {}

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xl) {
      Text("Step Back in Time")
        .font(.sectionTitle)
        .foregroundStyle(.primary)
        .accessibilityAddTraits(.isHeader)

      Text("Place a 3D model of the monument around you, walk around it and see it from every angle.")
        .foregroundStyle(.secondary)

      Spacer()

      Button(action: onStart) {
        HStack {
          Image(.augmentedReality)
            .resizable()
            .renderingMode(.template)
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)

          Text("Start AR Experience")
        }
      }
      .buttonStyle(RoundedGradientButtonStyle())
    }
    .padding(.vertical, Spacing.xl)
  }
}

// MARK: - Previews
#Preview {
  ARSectionView()
    .padding()
}
