//
//  EmergencyLocationCard.swift
//  Dalil
//
//  Created by Muath Omarieh on 17/12/2026.
//

import SwiftUI
import UIKit

/// Where the user is, in words and coordinates to read to the operator, with Share and Copy.
struct EmergencyLocationCard: View {

  // MARK: - Properties
  let state: EmergencyViewModel.LocationState
  let retry: () -> Void

  // MARK: - Private Properties
  @Environment(\.openURL) private var openURL
  @State private var didCopy = false

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      switch state {
      case .locating:
        HStack(spacing: Spacing.sm) {
          ProgressView()
          Text("Finding your location…")
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
      case .located(let location):
        located(location)
      case .denied:
        message("Location is off for Dalil. Turn it on to see where you are and the nearest hospitals.",
                action: "Open Settings", systemImage: "gear") {
          if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
      case .unavailable:
        message("Couldn't find your location. Move near a window or outside and try again.",
                action: "Try Again", systemImage: "arrow.clockwise", perform: retry)
      }
    }
    .padding(Spacing.md)
    .frame(maxWidth: .infinity, alignment: .leading)
    .glassMorphism(cornerRadius: Radius.md)
  }

  // MARK: - States
  private func located(_ location: EmergencyLocation) -> some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        if let address = location.address {
          Label(address, systemImage: "mappin.and.ellipse")
            .font(.headline)
        }
        Text(location.coordinatesText)
          .font(.subheadline.monospacedDigit())
          .foregroundStyle(.secondary)
          .textSelection(.enabled)
          .environment(\.layoutDirection, .leftToRight)
          .accessibilityLabel("Coordinates \(location.coordinatesText)")
      }
      .accessibilityElement(children: .combine)

      Text("Read this to the operator, or send it to someone you trust.")
        .font(.caption)
        .foregroundStyle(.secondary)

      HStack(spacing: Spacing.sm) {
        ShareLink(item: location.shareMessage) {
          buttonLabel("Share My Location", systemImage: "square.and.arrow.up")
            .foregroundStyle(.white)
            .background(LinearGradient.coral, in: RoundedRectangle(cornerRadius: Radius.md))
        }
        Button {
          UIPasteboard.general.string = location.shareMessage
          didCopy = true
        } label: {
          buttonLabel(didCopy ? "Copied" : "Copy", systemImage: didCopy ? "checkmark" : "doc.on.doc")
            .foregroundStyle(Color.accentBrand)
            .background(Color.accentBrand.opacity(0.15), in: RoundedRectangle(cornerRadius: Radius.md))
        }
        .accessibilityLabel(didCopy ? "Copied" : "Copy location")
      }
      .buttonStyle(PressableButtonStyle())
    }
  }

  private func message(_ text: LocalizedStringKey, action: LocalizedStringKey, systemImage: String,
                       perform: @escaping () -> Void) -> some View {
    VStack(alignment: .leading, spacing: Spacing.sm) {
      Text(text)
        .font(.subheadline)
        .foregroundStyle(.secondary)
      Button(action: perform) {
        Label(action, systemImage: systemImage)
          .font(.subheadline.weight(.semibold))
      }
      .tint(Color.accentBrand)
    }
  }

  private func buttonLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
    Label(title, systemImage: systemImage)
      .font(.subheadline.weight(.semibold))
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      .frame(maxWidth: .infinity, minHeight: Layout.minTapTarget + 4)
  }
}

// MARK: - Previews
#Preview {
  VStack(spacing: Spacing.lg) {
    EmergencyLocationCard(state: .located(PreviewEmergencyService.sampleLocation)) {}
    EmergencyLocationCard(state: .locating) {}
    EmergencyLocationCard(state: .denied) {}
  }
  .padding()
  .background(Color.appBackground)
}
