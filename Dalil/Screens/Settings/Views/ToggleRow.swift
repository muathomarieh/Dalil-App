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

  // MARK: - Body
  var body: some View {
    Toggle(isOn: $isOn) {
      HStack(spacing: Spacing.md) {
        SettingIcon(systemName: icon)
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
