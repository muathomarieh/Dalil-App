//
//  SearchBar.swift
//  Dalil
//
//  Created by Muath Omarieh on 05/02/2026.
//

import SwiftUI

struct SearchBar: View {

  // MARK: - Properties
  @Binding var text: String
  var prompt: LocalizedStringKey = "Search cities or heritage sites..."

  // MARK: - Body
  var body: some View {
    HStack(spacing: Spacing.sm) {
      Image(systemName: "magnifyingglass")
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)

      TextField(prompt, text: $text)
        .autocorrectionDisabled()
        .submitLabel(.search)

      if !text.isEmpty {
        Button {
          text = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(.secondary)
        }
        .accessibilityLabel("Clear search")
      }
    }
    .padding(Spacing.md)
    .background(
      RoundedRectangle(cornerRadius: Radius.sm)
        .fill(Color(.systemGray6))
        .shadow(color: .black.opacity(0.1), radius: 8, y: 4)
    )
  }
}

// MARK: - Previews
#Preview {
  @Previewable @State var text = ""
  SearchBar(text: $text)
    .padding()
}
