//
//  ToggleRow.swift
//  Dalil
//
//  Created by Muath Omarieh on 10/02/2026.
//

import SwiftUI

struct ToggleRow: View {

  // MARK: - Properties
  let icon: String
  let title: LocalizedStringKey
  @Binding var isOn: Bool

  // MARK: - Private Properties
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  // MARK: - Body
  var body: some View {
    Toggle(isOn: $isOn) {
      HStack(spacing: Spacing.md) {
        // The decorative icon gives its room to the words at accessibility text sizes.
        if !dynamicTypeSize.isAccessibilitySize {
          SettingIcon(systemName: icon)
        }
        Text(title)
          .font(.body.weight(.medium))
          .foregroundStyle(.primary)
      }
    }
    .tint(Color.accentBrand)
    .padding(.vertical, Spacing.sm)
    .padding(.horizontal, Spacing.md)
  }
}
