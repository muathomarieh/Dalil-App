//
//  AIChatScreenHeader.swift
//  Dalil
//
//  Created by Muath Omarieh on 07/02/2026.
//

import SwiftUI

struct AIChatScreenHeader: View {

  // MARK: - Properties
  var onBack: () -> Void = {}
  var onNewChat: () -> Void = {}

  // MARK: - Body
  var body: some View {
    HStack(spacing: Spacing.sm) {
      Button(action: onBack) {
        Image(systemName: "chevron.left")
          .font(.title3.weight(.semibold))
          .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
      }
      .accessibilityLabel("Back")

      Image(.cute3DRobotJo)
        .resizable()
        .scaledToFit()
        .frame(width: 44, height: 44)
        .background(Circle().fill(Color.subtleFill))
        .accessibilityHidden(true)

      VStack(alignment: .leading, spacing: 2) {
        Text("Dalil Assistant")
          .font(.headline)
          .accessibilityAddTraits(.isHeader)
        Text("Ask about places, food and history")
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }

      Spacer(minLength: 0)

      Button(action: onNewChat) {
        Image(systemName: "square.and.pencil")
          .font(.title3)
          .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
      }
      .accessibilityLabel("New chat")
    }
    .foregroundStyle(.primary)
    .padding(.horizontal, Spacing.sm)
    .padding(.vertical, Spacing.xs)
    .background(.bar)
  }
}

// MARK: - Previews
#Preview {
  AIChatScreenHeader()
}
