//
//  StoreStyle.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

// Typography and small building blocks shared by the Store and Seller screens.
// Editorial serif for display text, system for UI; `accentBrand` on `appBackground` (see Utils/DesignSystem.swift).

extension Font {
  /// Serif display face for screen and section titles.
  static func storeDisplay(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
    .system(style, design: .serif).weight(weight)
  }
}

// MARK: - Eyebrow

/// Small uppercase label above titles ("DALIL EXCLUSIVES").
struct Eyebrow: View {
  private let text: Text
  private let color: Color

  init(text: LocalizedStringKey, color: Color = .accentBrand) {
    self.text = Text(text)
    self.color = color
  }

  /// For text that is already localized (or is user / backend content).
  init(verbatim: String, color: Color = .accentBrand) {
    self.text = Text(verbatim: verbatim)
    self.color = color
  }

  var body: some View {
    text
      .textCase(.uppercase)
      .font(.caption2.weight(.bold))
      .latinTracking(1.4)
      .foregroundStyle(color)
  }
}

// MARK: - Section Title

/// Eyebrow + serif title with an optional trailing action.
struct StoreSectionTitle: View {
  let eyebrow: LocalizedStringKey?
  let title: LocalizedStringKey
  var actionTitle: LocalizedStringKey? = nil
  var action: (() -> Void)? = nil

  var body: some View {
    HStack(alignment: .lastTextBaseline) {
      VStack(alignment: .leading, spacing: 4) {
        if let eyebrow {
          Eyebrow(text: eyebrow)
        }
        Text(title)
          .font(.storeDisplay(.title2))
          .foregroundStyle(.primary)
          .accessibilityAddTraits(.isHeader)
      }
      Spacer(minLength: 12)
      if let actionTitle, let action {
        Button(actionTitle, action: action)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Color.accentBrand)
      }
    }
  }
}

// MARK: - Rating

struct RatingLabel: View {
  let rating: Double
  let reviewCount: Int
  var compact = false

  var body: some View {
    HStack(spacing: 3) {
      Image(systemName: "star.fill")
        .foregroundStyle(Color.accentBrand)
        .imageScale(.small)
      Text(rating, format: .number.precision(.fractionLength(1)))
        .fontWeight(.semibold)
        .foregroundStyle(.primary)
      if !compact {
        Text("(\(reviewCount.formatted(.number.notation(.compactName))))")
          .foregroundStyle(Color.textSecondary)
      }
    }
    .font(.caption)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Rated \(rating.formatted(.number.precision(.fractionLength(1)))) out of 5, \(reviewCount) reviews")
  }
}

// MARK: - Verified

struct VerifiedSeal: View {
  var body: some View {
    Image(systemName: "checkmark.seal.fill")
      .symbolRenderingMode(.palette)
      .foregroundStyle(.white, Color.accentBrand)
      .accessibilityLabel("Verified seller")
  }
}

// MARK: - Owned Badge

struct OwnedBadge: View {
  var body: some View {
    Label("Owned", systemImage: "checkmark.circle.fill")
      .font(.caption.weight(.bold))
      .foregroundStyle(.white)
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
      .background(Capsule().fill(Color.green.gradient))
  }
}

// MARK: - Surface

extension View {
  /// Card surface used across the store: slate fill, hairline gradient border, soft shadow.
  func storeCard(cornerRadius: CGFloat = 20) -> some View {
    modifier(StoreCardModifier(cornerRadius: cornerRadius))
  }
}

private struct StoreCardModifier: ViewModifier {
  @Environment(\.colorScheme) private var colorScheme
  let cornerRadius: CGFloat

  func body(content: Content) -> some View {
    content
      .background(Color.mediumSlate, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .strokeBorder(
            LinearGradient(
              colors: [Color.primary.opacity(colorScheme == .dark ? 0.22 : 0.10), Color.primary.opacity(0.03)],
              startPoint: .topLeading, endPoint: .bottomTrailing
            ),
            lineWidth: 1
          )
      )
      .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.08), radius: 14, y: 8)
  }
}

// MARK: - CTA Button

/// Coral gradient capsule; scales with Dynamic Type (unlike `RoundedGradientButtonStyle`'s fixed font).
struct StoreCTAButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled
  var prominent = true

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.headline)
      .foregroundStyle(prominent ? .white : Color.accentBrand)
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity, minHeight: 52)
      .padding(.horizontal, 16)
      .background {
        if prominent {
          Capsule().fill(LinearGradient.coral)
            .shadow(color: Color.primaryGradientEnd.opacity(isEnabled ? 0.35 : 0), radius: 12, y: 6)
        } else {
          Capsule().strokeBorder(Color.accentBrand.opacity(0.7), lineWidth: 1.5)
        }
      }
      .opacity(isEnabled ? (configuration.isPressed ? 0.9 : 1) : 0.45)
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
  }
}

// MARK: - Glass Circle Button

/// Circular Liquid Glass icon button for toolbars over imagery.
struct GlassIconLabel: View {
  let systemName: String
  var size: CGFloat = 44

  var body: some View {
    Image(systemName: systemName)
      .font(.body.weight(.semibold))
      .foregroundStyle(.primary)
      .frame(width: size, height: size)
      .glassEffect(.regular.interactive(), in: Circle())
      .contentShape(Circle())
  }
}
