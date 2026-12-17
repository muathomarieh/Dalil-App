//
//  OryxAvatar.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import SwiftUI

/// The oryx on the watch. The Rive mascot doesn't run on watchOS, so these are stills of it in
/// each mood; the mouth flips between two frames while it talks, it breathes while idle and rings
/// follow your voice while it listens.
struct OryxAvatar: View {

  // MARK: - Properties
  let phase: WatchVoiceViewModel.Phase
  let emotion: MascotEmotion
  let isTalking: Bool
  /// Microphone loudness 0…1.
  let level: Float

  // MARK: - Private Properties
  @State private var isBreathing = false

  // MARK: - Body
  var body: some View {
    ZStack {
      if phase == .listening {
        Circle()
          .fill(Color.accentBrand.opacity(0.25))
          .scaleEffect(1 + CGFloat(level) * 0.35)
          .animation(.easeOut(duration: 0.12), value: level)
        Circle()
          .strokeBorder(Color.accentBrand, lineWidth: 3)
      }

      face
        .clipShape(Circle())
        .padding(phase == .listening ? 5 : 0)
        .scaleEffect(isBreathing && phase == .idle ? 1.04 : 1)
        .overlay(alignment: .bottomTrailing) {
          badge
        }
    }
    .aspectRatio(1, contentMode: .fit)
    .animation(.spring(response: 0.35, dampingFraction: 0.7), value: phase)
    .onAppear {
      withAnimation(.easeInOut(duration: 1.8).repeatForever()) { isBreathing = true }
    }
    .accessibilityHidden(true)
  }

  // MARK: - Subviews
  @ViewBuilder
  private var face: some View {
    if isTalking {
      TimelineView(.periodic(from: .now, by: 0.16)) { context in
        let open = Int(context.date.timeIntervalSinceReferenceDate / 0.16) % 2 == 0
        Image(open ? .oryxTalkOpen : .oryxTalkClosed)
          .resizable()
          .scaledToFit()
      }
    } else {
      Image(still)
        .resizable()
        .scaledToFit()
        .contentTransition(.opacity)
    }
  }

  private var still: ImageResource {
    switch phase {
    case .listening: return .oryxListening
    case .transcribing, .thinking: return .oryxThinking
    case .problem: return .oryxSad
    default:
      switch emotion {
      case .happy: return .oryxHappy
      case .sad: return .oryxSad
      case .thinking: return .oryxThinking
      case .listening: return .oryxListening
      case .idle: return .oryxIdle
      }
    }
  }

  @ViewBuilder
  private var badge: some View {
    switch phase {
    case .listening:
      badge(systemImage: "mic.fill", tint: .accentBrand)
    case .transcribing, .thinking:
      badge(systemImage: "ellipsis", tint: .accentBrand)
    case .speaking:
      badge(systemImage: "speaker.wave.2.fill", tint: .accentBrand)
    case .problem:
      badge(systemImage: "exclamationmark", tint: .red)
    case .needsPhone:
      badge(systemImage: "iphone", tint: .gray)
    case .idle:
      EmptyView()
    }
  }

  private func badge(systemImage: String, tint: Color) -> some View {
    Image(systemName: systemImage)
      .font(.system(size: 11, weight: .bold))
      .foregroundStyle(.white)
      .symbolEffect(.pulse, isActive: phase == .listening || phase == .thinking || phase == .transcribing)
      .frame(width: 24, height: 24)
      .background(tint, in: .circle)
      .overlay(Circle().stroke(.black, lineWidth: 2))
  }
}

// MARK: - Previews
#Preview {
  HStack {
    OryxAvatar(phase: .listening, emotion: .listening, isTalking: false, level: 0.6)
    OryxAvatar(phase: .speaking, emotion: .happy, isTalking: true, level: 0)
  }
  .padding()
}
