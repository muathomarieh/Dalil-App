//
//  SettingRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 10/02/2026.
//

import SwiftUI

/// Icon + title row with an optional trailing accessory (picker, toggle) or chevron.
struct SettingRow<Accessory: View>: View {

  // MARK: - Properties
  let icon: String
  let title: LocalizedStringKey
  var textColor: Color = .primary
  var accent: Color = .accentBrand
  var showsChevron: Bool = false
  @ViewBuilder var accessory: () -> Accessory

  // MARK: - Private Properties
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  // MARK: - Body
  var body: some View {
    HStack(spacing: Spacing.md) {
      // At accessibility text sizes the decorative icon gives its room to the words, and the value
      // goes under the title.
      if !dynamicTypeSize.isAccessibilitySize {
        SettingIcon(systemName: icon, accent: accent)
      }

      let layout = dynamicTypeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
        : AnyLayout(HStackLayout(spacing: Spacing.md))
      layout {
        Text(title)
          .font(.body.weight(.medium))
          .foregroundStyle(textColor)
          .fixedSize(horizontal: false, vertical: true)

        if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.xs) }

        accessory()
      }

      if dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }

      if showsChevron {
        Image(systemName: "chevron.forward")
          .font(.footnote.bold())
          .foregroundStyle(.tertiary)
          .accessibilityHidden(true)
      }
    }
    .padding(.vertical, Spacing.sm)
    .padding(.horizontal, Spacing.md)
    .frame(minHeight: Layout.minTapTarget)
    .contentShape(.rect)
  }
}

extension SettingRow where Accessory == EmptyView {
  init(icon: String, title: LocalizedStringKey, textColor: Color = .primary, accent: Color = .accentBrand, showsChevron: Bool = false) {
    self.init(icon: icon, title: title, textColor: textColor, accent: accent, showsChevron: showsChevron) { EmptyView() }
  }
}

/// Tinted circular icon used by settings rows.
struct SettingIcon: View {
  let systemName: String
  var accent: Color = .accentBrand

  var body: some View {
    Image(systemName: systemName)
      .foregroundStyle(accent)
      .frame(width: 38, height: 38)
      .background(Circle().fill(Color.mediumSlate))
      .accessibilityHidden(true)
  }
}
