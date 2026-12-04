//
//  StoreFormField.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import SwiftUI

/// Labelled text field with an inline validation message (checkout, seller onboarding, listing editor).
struct StoreFormField: View {

  // MARK: - Properties
  let label: LocalizedStringKey
  let placeholder: LocalizedStringKey
  @Binding var text: String
  var error: String? = nil
  var axis: Axis = .horizontal
  var keyboard: UIKeyboardType = .default
  var contentType: UITextContentType? = nil
  var capitalization: TextInputAutocapitalization = .sentences
  var prefix: String? = nil

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label)
        .textCase(.uppercase)
        .font(.caption.weight(.semibold))
        .latinTracking(0.6)
        .foregroundStyle(Color.textSecondary)

      HStack(spacing: 8) {
        if let prefix {
          Text(prefix)
            .font(.body.weight(.semibold))
            .foregroundStyle(Color.textSecondary)
        }
        TextField(placeholder, text: $text, axis: axis)
          .lineLimit(axis == .vertical ? 3...8 : 1...1)
          .keyboardType(keyboard)
          .textContentType(contentType)
          .textInputAutocapitalization(capitalization)
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 13)
      .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.subtleFill))
      .overlay(
        RoundedRectangle(cornerRadius: 14, style: .continuous)
          .strokeBorder(error == nil ? Color.hairline : Color.red.opacity(0.8), lineWidth: 1)
      )
      .accessibilityLabel(label)
      .accessibilityHint(error ?? "")

      if let error {
        Label(error, systemImage: "exclamationmark.circle.fill")
          .font(.caption)
          .foregroundStyle(.red)
          .transition(.opacity.combined(with: .move(edge: .top)))
      }
    }
    .animation(.easeOut(duration: 0.2), value: error)
  }
}

/// Labelled menu picker styled like `StoreFormField`.
struct StoreFormPicker<Value: Hashable>: View {

  // MARK: - Properties
  let label: LocalizedStringKey
  @Binding var selection: Value
  let options: [Value]
  let title: (Value) -> String
  var error: String? = nil

  // MARK: - Body
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label)
        .textCase(.uppercase)
        .font(.caption.weight(.semibold))
        .latinTracking(0.6)
        .foregroundStyle(Color.textSecondary)

      Menu {
        Picker(label, selection: $selection) {
          ForEach(options, id: \.self) { option in
            Text(title(option)).tag(option)
          }
        }
      } label: {
        HStack {
          Text(title(selection))
            .foregroundStyle(.primary)
          Spacer()
          Image(systemName: "chevron.up.chevron.down")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.textSecondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.subtleFill))
        .overlay(
          RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(error == nil ? Color.hairline : Color.red.opacity(0.8), lineWidth: 1)
        )
      }
      .tint(.primary)
      .accessibilityLabel(label)
      .accessibilityValue(title(selection))

      if let error {
        Label(error, systemImage: "exclamationmark.circle.fill")
          .font(.caption)
          .foregroundStyle(.red)
      }
    }
  }
}
