//
//  WatchVoiceScreen.swift
//  DalilWatch
//
//  Created by Muath Omarieh on 15/12/2026.
//

import SwiftUI

/// Talk to the oryx: it listens as soon as this opens, answers out loud and shows the words.
/// Tap the oryx to send early, to interrupt it, or to ask again.
struct WatchVoiceScreen: View {

  // MARK: - Properties
  let viewModel: WatchVoiceViewModel

  // MARK: - Body
  var body: some View {
    VStack(spacing: Spacing.xxs) {
      header

      ScrollViewReader { proxy in
        ScrollView {
          VStack(spacing: Spacing.xs) {
            captions

            if let hint {
              Text(hint)
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            Color.clear
              .frame(height: 1)
              .id(Self.bottom)
          }
          .multilineTextAlignment(.center)
          .frame(maxWidth: .infinity)
        }
        .onChange(of: viewModel.reply) {
          proxy.scrollTo(Self.bottom, anchor: .bottom)
        }
      }
    }
    .onChange(of: viewModel.isSignedIn) { viewModel.accountChanged() }
    .animation(.smooth(duration: 0.25), value: viewModel.phase)
  }

  /// The oryx stays in view (and tappable) while the words scroll under it.
  private var header: some View {
    HStack(spacing: Spacing.xs) {
      Button(action: viewModel.oryxTapped) {
        OryxAvatar(phase: viewModel.phase, emotion: viewModel.emotion,
                   isTalking: viewModel.isTalking, level: viewModel.level)
          .frame(width: 58, height: 58)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(oryxAccessibilityLabel)

      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.headline)
          .foregroundStyle(Color.accentBrand)
          .contentTransition(.opacity)
        if let place = viewModel.place {
          Label(place.name, systemImage: "mappin.and.ellipse")
            .font(.caption2.weight(.medium))
            .lineLimit(1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  // MARK: - Subviews
  @ViewBuilder
  private var captions: some View {
    if !viewModel.heard.isEmpty {
      Text(verbatim: "“\(viewModel.heard)”")
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    if !viewModel.reply.isEmpty {
      Text(viewModel.reply)
        .font(.body)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    switch viewModel.phase {
    case .problem(let message):
      Text(message)
        .font(.footnote)
    case .needsPhone:
      VStack(spacing: Spacing.xs) {
        Text("Open Dalil on your iPhone to connect your watch.")
          .font(.footnote)
        if let message = viewModel.phoneMessage {
          Text(message)
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        Button("Try Again", action: viewModel.oryxTapped)
          .tint(Color.accentBrand)
      }
    default:
      EmptyView()
    }
  }

  // MARK: - Private Properties
  private static let bottom = "bottom"

  private var title: LocalizedStringKey {
    switch viewModel.phase {
    case .idle: return "Dalil"
    case .listening: return viewModel.isFollowUp ? "Anything else?" : "Listening…"
    case .transcribing: return "Got it…"
    case .thinking: return "Thinking…"
    case .speaking: return "Dalil"
    case .needsPhone: return "Connect your iPhone"
    case .problem: return "Oops"
    }
  }

  private var hint: LocalizedStringKey? {
    switch viewModel.phase {
    case .idle: return "Tap me to ask."
    case .listening where viewModel.isFollowUp: return "Ask a follow-up, or just wait."
    case .listening: return "Tap me when you're done."
    case .speaking: return "Tap me to interrupt."
    case .problem: return "Tap me to try again."
    default: return nil
    }
  }

  private var oryxAccessibilityLabel: Text {
    switch viewModel.phase {
    case .listening: Text("Send question")
    case .speaking: Text("Interrupt")
    default: Text("Ask the oryx")
    }
  }
}

// MARK: - Previews
#Preview {
  WatchVoiceScreen(viewModel: WatchContainer.inMemory().makeVoiceViewModel())
}
