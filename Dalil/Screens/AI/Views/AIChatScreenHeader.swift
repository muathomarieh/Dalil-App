//
//  AIChatScreenHeader.swift
//  Dalil
//
//  Created by Muath Omarieh on 07/02/2026.
//

import SwiftUI

struct AIChatScreenHeader: View {

  // MARK: - Properties
  /// The place the chat is about, if it was opened from one.
  var placeName: String? = nil
  /// `nil` hides the back button.
  var onBack: (() -> Void)? = nil
  var onNewChat: () -> Void = {}

  // MARK: - Body
  var body: some View {
    HStack(spacing: Spacing.sm) {
      if let onBack {
        Button(action: onBack) {
          Image(systemName: "chevron.backward")
            .font(.title3.weight(.semibold))
            .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
        }
        .accessibilityLabel("Back")
      }

      // The oryx mascot (`dalil.riv`) as the assistant's avatar: rendered larger, framed on its head.
      OryxMascotView(emotion: .idle, isTalking: false, waveCount: 0, pausesWhileTyping: true)
        .frame(width: 90, height: 90)
        .offset(y: 13)
        .frame(width: 44, height: 44)
        .background(Circle().fill(Color.subtleFill))
        .clipShape(Circle())

      VStack(alignment: .leading, spacing: 2) {
        Text("Dalil Assistant")
          .font(.headline)
          .accessibilityAddTraits(.isHeader)
        Group {
          if let placeName {
            Text("Ask me about \(placeName)")
          } else {
            Text("Ask about Petra and the desert castles")
          }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .lineLimit(1)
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
    .padding(.leading, onBack == nil ? Spacing.screen : Spacing.sm)
    .padding(.trailing, Spacing.sm)
    .padding(.vertical, Spacing.xs)
    .background(.bar)
  }
}

// MARK: - Previews
#Preview {
  AIChatScreenHeader()
}

#Preview("From a place") {
  AIChatScreenHeader(placeName: "Petra", onBack: {})
}
