//
//  VoiceAgentPanel.swift
//  Dalil
//
//  Created by Muath Omarieh on 08/12/2026.
//

import SwiftUI

/// Live captions next to the floating oryx: what it heard, its answer as it speaks, and a hint for
/// what to do next.
struct VoiceAgentPanel: View {

  // MARK: - Properties
  let phase: VoiceAgentViewModel.Phase
  let heard: String
  let reply: String
  let placeName: String?
  let showsIntro: Bool
  let isFollowUp: Bool
  let isWakeWordEnabled: Bool
  var isDownloadingModel = false
  let needsMicrophoneSettings: Bool
  let onClose: () -> Void
  let onOpenSettings: () -> Void

  private static let closePadding: CGFloat = 8

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      header

      if showsIntro {
        intro
      } else {
        if !heard.isEmpty {
          Text(heard)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(3)
            .transition(.opacity)
        }

        if !reply.isEmpty {
          ScrollView {
            Text(reply)
              .font(.body)
              .foregroundStyle(.primary)
              .frame(maxWidth: .infinity, alignment: .leading)
              .contentTransition(.opacity)
          }
          .frame(maxHeight: 180)
          .fixedSize(horizontal: false, vertical: true)
          .defaultScrollAnchor(.bottom)
        } else if phase == .thinking {
          TypingDots()
        }

        if case .problem(let message) = phase {
          Text(message)
            .font(.subheadline)
            .foregroundStyle(.primary)
          if needsMicrophoneSettings {
            Button("Open Settings", action: onOpenSettings)
              .buttonStyle(.borderedProminent)
              .tint(Color.accentBrand)
              .controlSize(.small)
          }
        }

        if let hint {
          Text(hint)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
    }
    .padding(Spacing.md)
    .frame(maxWidth: .infinity, alignment: .leading)
    .glassEffect(.regular, in: .rect(cornerRadius: Radius.xl))
    .animation(.smooth(duration: 0.25), value: heard)
    .animation(.smooth(duration: 0.25), value: phase)
    .accessibilityElement(children: .contain)
  }

  // MARK: - Subviews
  private var header: some View {
    HStack(spacing: Spacing.xs) {
      Text(title)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Color.accentBrand)
      if phase == .listening { MicrophoneBars() }
      if let placeName, !showsIntro {
        Text(placeName)
          .font(.caption.weight(.medium))
          .padding(.horizontal, Spacing.xs)
          .padding(.vertical, 2)
          .background(Color.subtleFill, in: .capsule)
          .lineLimit(1)
      }
      Spacer(minLength: Spacing.xs)
      Button(action: onClose) {
        Image(systemName: "xmark")
          .font(.caption.weight(.bold))
          .foregroundStyle(.secondary)
          .frame(width: 28, height: 28)
          .background(Color.subtleFill, in: .circle)
          // A finger needs 44 pt; the circle stays small and the layout as it is.
          .padding(Self.closePadding)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .padding(-Self.closePadding)
      .accessibilityLabel("Close")
    }
  }

  private var intro: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      Text("Hi, I'm Dalil! Tap me and ask anything about Jordan's heritage sites.")
        .font(.body)
      Group {
        if isWakeWordEnabled {
          Text("You can also say “Hey Dalil” anytime.")
        } else {
          Text("Turn on “Hey Dalil” in Settings to ask hands-free.")
        }
      }
      .font(.caption)
      .foregroundStyle(.secondary)
    }
  }

  private var title: LocalizedStringKey {
    if showsIntro { return "Your voice guide" }
    switch phase {
    case .idle, .waitingForWakeWord: return "Dalil"
    case .preparing: return "Getting ready…"
    case .listening: return isFollowUp ? "Anything else?" : "Listening…"
    // The answer can be on screen before the voice starts.
    case .thinking: return reply.isEmpty ? "Thinking…" : "Dalil"
    case .speaking: return "Dalil"
    case .problem: return "Oops"
    }
  }

  private var hint: LocalizedStringKey? {
    switch phase {
    case .listening where isFollowUp:
      return "Ask a follow-up, or tap me to finish."
    case .listening where heard.isEmpty:
      return "Go ahead, I'm listening."
    case .listening:
      return "Tap me when you're done."
    case .speaking,
         .thinking where !reply.isEmpty:
      return "Tap me to interrupt."
    case .preparing where isDownloadingModel:
      return "The first time, the speech model downloads. This takes a moment."
    default:
      return nil
    }
  }
}

// MARK: - Microphone Bars
/// Five bars that follow the user's voice. Reads the level itself, as it changes many times a second.
private struct MicrophoneBars: View {

  // MARK: - Private Properties
  @Environment(VoiceAgentViewModel.self) private var viewModel

  private let weights: [CGFloat] = [0.5, 0.8, 1, 0.8, 0.5]

  // MARK: - Body
  var body: some View {
    HStack(spacing: 2.5) {
      ForEach(weights.indices, id: \.self) { bar in
        Capsule()
          .fill(Color.accentBrand)
          .frame(width: 3, height: 4 + 14 * weights[bar] * CGFloat(viewModel.microphoneLevel))
      }
    }
    .frame(height: 18)
    .animation(.easeOut(duration: 0.12), value: viewModel.microphoneLevel)
    .accessibilityHidden(true)
  }
}

// MARK: - Typing Dots
private struct TypingDots: View {

  // MARK: - Private Properties
  @State private var isAnimating = false

  // MARK: - Body
  var body: some View {
    HStack(spacing: 5) {
      ForEach(0..<3, id: \.self) { dot in
        Circle()
          .fill(Color.secondary)
          .frame(width: 7, height: 7)
          .opacity(isAnimating ? 1 : 0.3)
          .animation(.easeInOut(duration: 0.5).repeatForever().delay(Double(dot) * 0.15), value: isAnimating)
      }
    }
    .padding(.vertical, Spacing.xxs)
    .onAppear { isAnimating = true }
    .accessibilityLabel("Thinking")
  }
}

// MARK: - Previews
#Preview {
  VStack(spacing: Spacing.lg) {
    VoiceAgentPanel(phase: .speaking, heard: "When was Petra built?",
                    reply: "Petra was carved by the Nabataeans more than 2,000 years ago, around the 4th century BC.",
                    placeName: "Petra", showsIntro: false, isFollowUp: false, isWakeWordEnabled: true,
                    needsMicrophoneSettings: false, onClose: {}, onOpenSettings: {})
    VoiceAgentPanel(phase: .problem("Allow the microphone in Settings so I can hear you."), heard: "", reply: "",
                    placeName: nil, showsIntro: false, isFollowUp: false, isWakeWordEnabled: false,
                    needsMicrophoneSettings: true, onClose: {}, onOpenSettings: {})
  }
  .padding()
  .background(Color.appBackground)
}
