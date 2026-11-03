//
//  TitleTrailingIconLabelStyle.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// "Title →" label layout for call-to-action buttons.
struct TitleTrailingIconLabelStyle: LabelStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: Spacing.xs) {
      configuration.title
      configuration.icon
    }
  }
}

extension LabelStyle where Self == TitleTrailingIconLabelStyle {
  static var titleTrailingIcon: TitleTrailingIconLabelStyle { TitleTrailingIconLabelStyle() }
}
