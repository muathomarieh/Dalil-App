//
//  AITextField.swift
//  Dalil
//
//  Created by Muath Omarieh on 11/01/2026.
//

import SwiftUI

/// Expanding chat composer: a pill when idle, a multi-line card while typing.
struct AITextField: View {

  // MARK: - Properties
  @Binding var text: String
  var isSendEnabled: Bool = true
  var onSend: () -> Void = {}
  /// `true` while the keyboard is up for this field; the screen sets it to `false` to close it.
  @FocusState.Binding var isFocused: Bool

  // MARK: - Private Properties
  private let fillColor = Color.subtleFill

  // MARK: - Body
  var body: some View {
    AnimatedBottomBarAdvanced(hint: "Ask about places in Jordan…", text: $text, isFocused: $isFocused) {
      Button {
        isFocused = false
      } label: {
        Image(systemName: "keyboard.chevron.compact.down")
          .font(.body)
          .foregroundStyle(Color.secondary)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .accessibilityLabel("Hide keyboard")
      .accessibilityHidden(!isFocused)
    } trailingAction: {
      Button {
        onSend()
      } label: {
        Image(systemName: "arrow.up")
          .fontWeight(.semibold)
          .foregroundStyle(.white)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(LinearGradient.coral, in: .circle)
          .opacity(isSendEnabled ? 1 : 0.4)
      }
      .disabled(!isSendEnabled)
      .accessibilityLabel("Send")
    } mainAction: {
      Button {
        isFocused = true
      } label: {
        Image(systemName: "keyboard")
          .font(.body)
          .foregroundStyle(Color.primary)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .accessibilityLabel("Write a message")
    }
    .padding(.horizontal, 15)
    .padding(.vertical)
    .background(Color.appBackground)
  }
}

// MARK: - Previews
#Preview {
  @Previewable @State var text = ""
  @Previewable @FocusState var isFocused: Bool
  AITextField(text: $text, isFocused: $isFocused)
}
