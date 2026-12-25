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
  /// How far the finger has moved the oryx; `nil` when it isn't dragged. Resets itself even when the
  /// system cancels the drag.
  @GestureState(resetTransaction: Transaction(animation: Self.snap)) private var dragTranslation: CGSize?

  private let bubbleSize: CGFloat = 76
  private let edgeMargin: CGFloat = 14
  private static let snap = Animation.spring(response: 0.45, dampingFraction: 0.75)

  // MARK: - Body
  var body: some View {
    GeometryReader { proxy in
      let size = proxy.size
      let center = bubbleCenter(in: size)

      ZStack {
        if viewModel.isPanelVisible && dragTranslation == nil {
          panel(bubbleCenter: center, in: size)
            .transition(.scale(scale: 0.85, anchor: isOnRight ? .bottomTrailing : .bottomLeading).combined(with: .opacity))
        }

        // Not a `Button`: it moves with the finger, so the end of a drag would count as a tap on it.
        VoiceOryxBubble(
          phase: viewModel.phase,
          emotion: viewModel.mascotEmotion,
          isTalking: viewModel.isMascotTalking,
          waveCount: viewModel.mascotWaveCount,
          size: bubbleSize
        )
        .background {
          if viewModel.isListening { MicrophoneHalo(size: bubbleSize) }
        }
        .contentShape(.circle)
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Voice guide")
        .accessibilityHint(accessibilityHint)
        .accessibilityAction { viewModel.oryxTapped() }
        .position(x: center.x + (dragTranslation?.width ?? 0), y: center.y + (dragTranslation?.height ?? 0))
        .gesture(dragGesture(in: size).exclusively(before: TapGesture().onEnded { viewModel.oryxTapped() }))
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
  @ViewBuilder
  private func panel(bubbleCenter center: CGPoint, in size: CGSize) -> some View {
    if viewModel.showsIntro {
      // The first-launch hello is a small tip beside the oryx, at its height, so it doesn't cover
      // the content of the screen (the oryx rests just above the tab bar).
      let width = min(size.width - bubbleSize - edgeMargin - 2 * Spacing.md, 270)
      let offset = bubbleSize / 2 + Spacing.xs + width / 2
      panelContent
        .frame(width: width)
        .position(x: isOnRight ? center.x - offset : center.x + offset, y: center.y)
    } else {
      let width = min(size.width - 2 * Spacing.md, 340)
      // Above the oryx when it sits low on the screen, below it otherwise.
      let isAbove = center.y > size.height * 0.45
      let gap = bubbleSize / 2 + Spacing.xs

      panelContent
        .frame(width: width)
        .frame(maxWidth: .infinity, maxHeight: .infinity,
               alignment: isAbove ? (isOnRight ? .bottomTrailing : .bottomLeading) : (isOnRight ? .topTrailing : .topLeading))
        .padding(.horizontal, Spacing.md)
        .padding(.bottom, isAbove ? max(size.height - center.y + gap, 0) : 0)
        .padding(.top, isAbove ? 0 : center.y + gap)
    }
  }

  private var panelContent: some View {
    VoiceAgentPanel(
      phase: viewModel.phase,
      heard: viewModel.heard,
      reply: viewModel.reply,
      placeName: viewModel.place?.name,
      showsIntro: viewModel.showsIntro,
      isFollowUp: viewModel.isFollowUp,
      isWakeWordEnabled: viewModel.isWakeWordEnabled,
      isDownloadingModel: viewModel.isDownloadingModel,
      needsMicrophoneSettings: viewModel.needsMicrophoneSettings,
      onClose: viewModel.closePanel,
      onOpenSettings: {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
      }
    )
    .environment(\.layoutDirection, layoutDirection)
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
      .updating($dragTranslation) { value, translation, _ in
        translation = value.translation
      }
      .onEnded { value in
        let center = bubbleCenter(in: size)
        let endX = center.x + value.predictedEndTranslation.width
        let endY = center.y + value.translation.height
        withAnimation(Self.snap) {
          storedSide = endX > size.width / 2 ? "right" : "left"
          bottomOffset = clampedBottom(Double(size.height - endY), in: size)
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

// MARK: - Microphone Halo
/// Grows with the user's voice behind the oryx, so they see that they are heard. Reads the level itself,
/// as it changes many times a second.
private struct MicrophoneHalo: View {

  // MARK: - Properties
  let size: CGFloat

  // MARK: - Private Properties
  @Environment(VoiceAgentViewModel.self) private var viewModel

  // MARK: - Body
  var body: some View {
    Circle()
      .fill(Color.accentBrand.opacity(0.35))
      .frame(width: size, height: size)
      .scaleEffect(1.05 + 0.6 * CGFloat(viewModel.microphoneLevel))
      .animation(.easeOut(duration: 0.12), value: viewModel.microphoneLevel)
      .accessibilityHidden(true)
  }
}

// MARK: - Previews
#Preview {
  Color.appBackground
    .ignoresSafeArea()
    .overlay { VoiceAgentOverlay() }
    .previewEnvironment()
}
