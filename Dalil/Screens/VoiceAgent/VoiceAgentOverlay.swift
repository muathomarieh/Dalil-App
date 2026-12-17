//
//  VoiceAgentOverlay.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import SwiftUI

/// The floating oryx and its captions, over every pushed screen. Drag it anywhere: it snaps to the
/// nearest side and remembers where it was. Tap it to talk; tap again to send early or to interrupt.
struct VoiceAgentOverlay: View {

  // MARK: - Private Properties
  @Environment(VoiceAgentViewModel.self) private var viewModel
  @Environment(\.layoutDirection) private var layoutDirection
  @Environment(\.openURL) private var openURL
  /// "left" / "right"; empty until first dragged (then the side of the reading direction's end).
  @AppStorage("voiceGuide.side") private var storedSide = ""
  /// Distance from the bottom edge to the oryx's center.
  @AppStorage("voiceGuide.bottom") private var bottomOffset = 150.0
  @State private var dragTranslation: CGSize = .zero
  @State private var isDragging = false

  private let bubbleSize: CGFloat = 76
  private let edgeMargin: CGFloat = 14

  // MARK: - Body
  var body: some View {
    GeometryReader { proxy in
      let size = proxy.size
      let center = bubbleCenter(in: size)

      ZStack {
        if viewModel.isPanelVisible && !isDragging {
          panel(bubbleCenter: center, in: size)
            .transition(.scale(scale: 0.85, anchor: isOnRight ? .bottomTrailing : .bottomLeading).combined(with: .opacity))
        }

        Button(action: viewModel.oryxTapped) {
          VoiceOryxBubble(
            phase: viewModel.phase,
            emotion: viewModel.mascotEmotion,
            isTalking: viewModel.isMascotTalking,
            waveCount: viewModel.mascotWaveCount,
            size: bubbleSize
          )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Voice guide")
        .accessibilityHint(accessibilityHint)
        .position(x: center.x + dragTranslation.width, y: center.y + dragTranslation.height)
        .simultaneousGesture(dragGesture(in: size))
      }
      // Positions are computed left-to-right; the panel's text goes back to the app's direction.
      .environment(\.layoutDirection, .leftToRight)
    }
    .ignoresSafeArea(.keyboard)
    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: viewModel.isPanelVisible)
    .sensoryFeedback(trigger: viewModel.phase) { old, new in
      switch (old, new) {
      case (_, .listening) where old != .listening: .start
      case (.listening, .thinking): .success
      case (_, .problem): .error
      default: nil
      }
    }
  }

  // MARK: - Panel
  private func panel(bubbleCenter center: CGPoint, in size: CGSize) -> some View {
    let width = min(size.width - 2 * Spacing.md, 340)
    // Above the oryx when it sits low on the screen, below it otherwise.
    let isAbove = center.y > size.height * 0.45
    let gap = bubbleSize / 2 + Spacing.xs

    return VoiceAgentPanel(
      phase: viewModel.phase,
      heard: viewModel.heard,
      reply: viewModel.reply,
      placeName: viewModel.place?.name,
      showsIntro: viewModel.showsIntro,
      isFollowUp: viewModel.isFollowUp,
      isWakeWordEnabled: viewModel.isWakeWordEnabled,
      needsMicrophoneSettings: viewModel.needsMicrophoneSettings,
      onClose: viewModel.closePanel,
      onOpenSettings: {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
      }
    )
    .environment(\.layoutDirection, layoutDirection)
    .frame(width: width)
    .frame(maxWidth: .infinity, maxHeight: .infinity,
           alignment: isAbove ? (isOnRight ? .bottomTrailing : .bottomLeading) : (isOnRight ? .topTrailing : .topLeading))
    .padding(.horizontal, Spacing.md)
    .padding(.bottom, isAbove ? max(size.height - center.y + gap, 0) : 0)
    .padding(.top, isAbove ? 0 : center.y + gap)
  }

  // MARK: - Position
  private var isOnRight: Bool {
    switch storedSide {
    case "left": false
    case "right": true
    // Default: where the thumb rests at the end of a line (right in English, left in Arabic).
    default: layoutDirection == .leftToRight
    }
  }

  private func bubbleCenter(in size: CGSize) -> CGPoint {
    let x = isOnRight ? size.width - edgeMargin - bubbleSize / 2 : edgeMargin + bubbleSize / 2
    let y = size.height - clampedBottom(bottomOffset, in: size)
    return CGPoint(x: x, y: y)
  }

  private func clampedBottom(_ value: Double, in size: CGSize) -> Double {
    let minimum = Double(bubbleSize / 2 + 8)
    let maximum = max(Double(size.height - bubbleSize / 2 - 8), minimum)
    return min(max(value, minimum), maximum)
  }

  private func dragGesture(in size: CGSize) -> some Gesture {
    DragGesture(minimumDistance: 10)
      .onChanged { value in
        isDragging = true
        dragTranslation = value.translation
      }
      .onEnded { value in
        let center = bubbleCenter(in: size)
        let endX = center.x + value.predictedEndTranslation.width
        let endY = center.y + value.translation.height
        withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
          storedSide = endX > size.width / 2 ? "right" : "left"
          bottomOffset = clampedBottom(Double(size.height - endY), in: size)
          dragTranslation = .zero
          isDragging = false
        }
      }
  }

  private var accessibilityHint: LocalizedStringKey {
    switch viewModel.phase {
    case .listening: "Sends your question"
    case .thinking, .speaking: "Stops the answer and listens again"
    default: "Starts listening for a question"
    }
  }
}

// MARK: - Previews
#Preview {
  Color.appBackground
    .ignoresSafeArea()
    .overlay { VoiceAgentOverlay() }
    .previewEnvironment()
}
