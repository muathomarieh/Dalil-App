//
//  NarrationControl.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import SwiftUI

/// "Listen" row above a place's description: play / pause button, progress bar and time.
struct NarrationControl: View {

  // MARK: - Properties
  let viewModel: NarrationViewModel

  // MARK: - Private Properties
  private var timeText: String {
    let shown = viewModel.state == .idle ? viewModel.duration : viewModel.elapsed
    return shown > 0 ? Self.clock(shown) : ""
  }

  // MARK: - Body
  var body: some View {
    HStack(spacing: Spacing.sm) {
      Button(action: viewModel.togglePlayback) {
        ZStack {
          Circle()
            .fill(LinearGradient.coral)
          if viewModel.state == .loading {
            ProgressView()
              .tint(.white)
          } else {
            Image(systemName: viewModel.isActive ? "pause.fill" : "play.fill")
              .font(.headline)
              .foregroundStyle(.white)
          }
        }
        .frame(width: Layout.minTapTarget, height: Layout.minTapTarget)
      }
      .buttonStyle(PressableButtonStyle())
      .accessibilityLabel(viewModel.isActive ? "Pause narration" : "Listen to the description")
      .accessibilityHint(viewModel.isActive ? Text(verbatim: "") : Text("Plays a spoken version of this description"))

      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text(viewModel.errorMessage ?? String(localized: "Listen"))
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(viewModel.state == .failed ? Color.secondary : Color.primary)

        ProgressView(value: viewModel.progress)
          .tint(Color.accentBrand)
          .accessibilityLabel("Narration progress")
          .accessibilityValue(accessibilityProgress)
      }

      Text(timeText)
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }
  }

  // MARK: - Helpers
  private var accessibilityProgress: String {
    guard viewModel.duration > 0 else { return String(localized: "Not started") }
    return String(localized: "\(Self.clock(viewModel.elapsed)) of \(Self.clock(viewModel.duration))")
  }

  /// 75 → "1:15".
  private static func clock(_ seconds: TimeInterval) -> String {
    Duration.seconds(Int(seconds.rounded())).formatted(.time(pattern: .minuteSecond))
  }
}

// MARK: - Previews
#Preview {
  NarrationControl(viewModel: NarrationViewModel(
    url: URL(string: "https://example.com/narration.en.mp3"),
    player: AVNarrationPlayer()
  ))
  .padding()
}
