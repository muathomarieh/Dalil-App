//
//  SectionHeader.swift
//  Dalil
//
//  Created by Muath Omarieh on 10/02/2026.
//

import SwiftUI

struct SectionHeader: View {

  // MARK: - Properties
  let title: LocalizedStringKey

  // MARK: - Body
  var body: some View {
    Text(title)
      .overlineStyle()
      .padding(.leading, Spacing.xs)
      .accessibilityAddTraits(.isHeader)
  }
}
