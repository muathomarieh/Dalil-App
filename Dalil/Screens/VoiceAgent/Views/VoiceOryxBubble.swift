//
//  VoiceOryxBubble.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import SwiftUI

/// The round, glassy oryx that floats over the app. Rings pulse while it listens; a small badge
/// shows what it is doing.
struct VoiceOryxBubble: View {

  // MARK: - Properties
  let phase: VoiceAgentViewModel.Phase
  let emotion: MascotEmotion
  let isTalking: Bool
  let waveCount: Int
  var size: CGFloat = 76

  // MARK: - Body
  var body: some View {
    ZStack {
      if phase == .listening {
        ListeningRings(size: size)
      }

      OryxMascotView(emotion: emotion, isTalking: isTalking, waveCount: waveCount,
                     pausesWhileTyping: phase == .idle || phase == .waitingForWakeWord)
        .frame(width: size * 1.25, height: size * 1.25)
        .offset(y: size * 0.06)
        .frame(width: size, height: size)
        .clipShape(Circle())
        .glassEffect(.regular.interactive(), in: .circle)
        .overlay {
          Circle()
            .strokeBorder(Color.accentBrand.opacity(phase == .listening ? 0.9 : 0), lineWidth: 2.5)
        }
        .overlay(alignment: .bottomTrailing) {
          StatusBadge(phase: phase)
            .offset(x: 4, y: 4)
        }
        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
        .scaleEffect(phase == .listening ? 1.08 : 1)
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: phase == .listening)
    }
    .frame(width: size, height: size)
  }
}

// MARK: - Listening Rings
private struct ListeningRings: View {

  // MARK: - Properties
  let size: CGFloat

  // MARK: - Private Properties
  @State private var isAnimating = false
  @Environment(\.reducesMotion) private var reducesMotion

  // MARK: - Body
  var body: some View {
    ZStack {
      ForEach(0..<2, id: \.self) { ring in
        Circle()
          .stroke(Color.accentBrand.opacity(0.5), lineWidth: 2)
          .frame(width: size, height: size)
          .scaleEffect(isAnimating ? 1.7 : 1)
          .opacity(isAnimating ? 0 : 0.8)
          .animation(.easeOut(duration: 1.4).repeatForever(autoreverses: false).delay(Double(ring) * 0.7), value: isAnimating)
      }
    }
    // With Reduce Motion the rings stay still around the oryx.
    .onAppear { isAnimating = !reducesMotion }
    .onChange(of: reducesMotion) { isAnimating = !reducesMotion }
    .accessibilityHidden(true)
  }
}

// MARK: - Status Badge
private struct StatusBadge: View {

  // MARK: - Properties
  let phase: VoiceAgentViewModel.Phase

  // MARK: - Body
  var body: some View {
    Group {
      switch phase {
      case .idle:
        EmptyView()
      case .waitingForWakeWord:
        Circle()
          .fill(Color.green)
          .frame(width: 12, height: 12)
          .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 2))
      case .preparing:
        badge { ProgressView().controlSize(.mini).tint(.white) }
      case .listening:
        badge { Image(systemName: "mic.fill").symbolEffect(.pulse) }
      case .thinking:
        badge { Image(systemName: "ellipsis").symbolEffect(.variableColor.iterative) }
      case .speaking:
        badge { Image(systemName: "speaker.wave.2.fill").symbolEffect(.variableColor.iterative) }
      case .problem:
        badge(tint: .red) { Image(systemName: "exclamationmark") }
      }
    }
    .accessibilityHidden(true)
  }

  private func badge(tint: Color = .accentBrand, @ViewBuilder content: () -> some View) -> some View {
    content()
      .font(.system(size: 11, weight: .bold))
      .foregroundStyle(.white)
      .frame(width: 24, height: 24)
      .background(tint, in: .circle)
      .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 1.5))
  }
}

// MARK: - Previews
#Preview {
  HStack(spacing: Spacing.xl) {
    VoiceOryxBubble(phase: .waitingForWakeWord, emotion: .idle, isTalking: false, waveCount: 0)
    VoiceOryxBubble(phase: .listening, emotion: .listening, isTalking: false, waveCount: 0)
    VoiceOryxBubble(phase: .speaking, emotion: .idle, isTalking: true, waveCount: 0)
  }
  .padding(40)
  .background(Color.appBackground)
}
