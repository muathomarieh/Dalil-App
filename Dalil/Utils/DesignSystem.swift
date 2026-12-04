//
//  DesignSystem.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

// Design tokens shared by every screen. Use these instead of raw numbers / colors so
// spacing, corners and text stay consistent and adapt to light, dark and Dynamic Type.

// MARK: - Spacing
/// 4-pt spacing scale.
enum Spacing {
  static let xxs: CGFloat = 4
  static let xs: CGFloat = 8
  static let sm: CGFloat = 12
  static let md: CGFloat = 16
  static let lg: CGFloat = 20
  static let xl: CGFloat = 24
  static let xxl: CGFloat = 32
  static let xxxl: CGFloat = 48

  /// Horizontal margin of full-width screen content.
  static let screen: CGFloat = 20
}

// MARK: - Radius
enum Radius {
  /// Tags, small badges
  static let xs: CGFloat = 4
  /// Fields, info tiles
  static let sm: CGFloat = 12
  /// Buttons, post cards
  static let md: CGFloat = 16
  /// Image cards, sheets
  static let lg: CGFloat = 20
  /// Glass section cards
  static let xl: CGFloat = 24
}

// MARK: - Layout
enum Layout {
  /// Apple HIG minimum tap target.
  static let minTapTarget: CGFloat = 44
}

// MARK: - Semantic Colors
/// Semantic names mapped onto the asset catalog. Every asset has a light and a dark variant.
extension Color {
  /// Screen background (`DarkSlate`: warm off-white in light, deep slate in dark).
  static var appBackground: Color { .darkSlate }
  /// Raised surface such as a field or a chip (`SecondaryBackground`).
  static var surface: Color { .secondaryBackground }
  /// Brand accent for icons, selected states and links.
  static var accentBrand: Color { .orangePrime }
  /// Primary body text with the brand's warm tint.
  static var textPrimary: Color { .font }
  /// Secondary text with the brand's warm tint.
  static var textSecondary: Color { .secondaryText }
  /// Hairline separators and outlines.
  static var hairline: Color { .primary.opacity(0.12) }
  /// Low-emphasis fill for tracks, chips and placeholders.
  static var subtleFill: Color { .primary.opacity(0.08) }
}

// MARK: - Typography
/// Text styles built on Dynamic Type sizes, so they scale with the user's setting.
extension Font {
  /// Large screen headline ("Explore the Kingdom").
  static var screenTitle: Font { .title.bold() }
  /// Section heading inside a screen ("Key Facts").
  static var sectionTitle: Font { .title3.bold() }
  /// Card titles.
  static var cardTitle: Font { .headline }
  /// Uppercase field labels and section captions; pair with `.overlineStyle()`.
  static var overline: Font { .caption.weight(.semibold) }
}

extension View {
  /// Uppercase, tracked, secondary caption used above fields and settings sections.
  func overlineStyle() -> some View {
    font(.overline)
      .textCase(.uppercase)
      .latinTracking(1.2)
      .foregroundStyle(.secondary)
  }
}

// MARK: - Letter Spacing

extension View {
  /// Letter spacing for Latin captions. Arabic is cursive, so spacing would break the joined letters:
  /// in right-to-left layouts no tracking is applied.
  func latinTracking(_ tracking: CGFloat) -> some View {
    modifier(LatinTracking(tracking: tracking))
  }
}

private struct LatinTracking: ViewModifier {
  let tracking: CGFloat
  @Environment(\.layoutDirection) private var layoutDirection

  func body(content: Content) -> some View {
    content.tracking(layoutDirection == .rightToLeft ? 0 : tracking)
  }
}
