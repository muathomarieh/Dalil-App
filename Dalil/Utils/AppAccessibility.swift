//
//  AppAccessibility.swift
//  Dalil
//
//  Created by Muath Omarieh on 17/12/2026.
//

import SwiftUI
import UIKit

/// Dalil's own accessibility options (Settings → Accessibility), added to the iPhone's own: a bigger
/// minimum text size, bold text and less motion. Saved on this device, since they belong to the
/// person holding it rather than to the account.
enum AppAccessibility {
  static let textSizeKey = "accessibility.textSize"
  static let boldTextKey = "accessibility.boldText"
  static let reduceMotionKey = "accessibility.reduceMotion"
}

/// The smallest text Dalil shows. Larger iPhone settings still win.
enum AppTextSize: String, CaseIterable, Identifiable {
  case system
  case large
  case larger
  case largest

  var id: Self { self }

  var title: LocalizedStringKey {
    switch self {
    case .system: "Same as iPhone"
    case .large: "Large"
    case .larger: "Larger"
    case .largest: "Largest"
    }
  }

  /// The range the iPhone's text size is kept inside.
  var range: ClosedRange<DynamicTypeSize> {
    switch self {
    case .system: .xSmall ... .accessibility5
    case .large: .xLarge ... .accessibility5
    case .larger: .xxxLarge ... .accessibility5
    case .largest: .accessibility2 ... .accessibility5
    }
  }
}

extension EnvironmentValues {
  /// Replace movement with fades (or nothing): the iPhone's Reduce Motion or Dalil's own is on.
  @Entry var reducesMotion = false
}

extension View {
  /// Applies the Settings → Accessibility options to everything inside. Used once, at the app root.
  func appAccessibility() -> some View {
    modifier(AppAccessibilityModifier())
  }
}

// MARK: - Modifier
private struct AppAccessibilityModifier: ViewModifier {
  @AppStorage(AppAccessibility.textSizeKey) private var textSize = AppTextSize.system
  @AppStorage(AppAccessibility.boldTextKey) private var boldText = false
  @AppStorage(AppAccessibility.reduceMotionKey) private var reduceMotion = false
  @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

  func body(content: Content) -> some View {
    content
      .dynamicTypeSize(textSize.range)
      .environment(\.reducesMotion, reduceMotion || systemReduceMotion)
      .onAppear(perform: applyBoldText)
      .onChange(of: boldText, applyBoldText)
  }

  /// Bold text is drawn from the window's traits (as with the iPhone's own Bold Text); SwiftUI's
  /// `legibilityWeight` environment value alone doesn't change how text renders.
  private func applyBoldText() {
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
      if boldText {
        scene.traitOverrides.legibilityWeight = .bold
      } else {
        scene.traitOverrides.remove(UITraitLegibilityWeight.self)
      }
    }
  }
}
