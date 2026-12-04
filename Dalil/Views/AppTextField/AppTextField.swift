//
//  AppTextField.swift
//  Dalil
//
//  Created by Muath Omarieh on 27/01/2026.
//

import SwiftUI

struct AppTextField: View {

  // MARK: - Properties
  let type: TextFieldType
  let placeholder: LocalizedStringKey
  var lineLimit: Int = 1
  @Binding var text: String

  enum TextFieldType: String, CaseIterable, Identifiable {
    case email, password, name

    var id: Self { self }

    var keyboardType: UIKeyboardType {
      switch self {
      case .email: return .emailAddress
      default: return .default
      }
    }

    /// Enables AutoFill / password manager suggestions.
    var contentType: UITextContentType {
      switch self {
      case .email: return .emailAddress
      case .password: return .password
      case .name: return .name
      }
    }
  }

  // MARK: - Private Properties
  @State private var isSecureTextVisible = false

  // MARK: - Body
  var body: some View {
    HStack {
      Group {
        if type == .password && !isSecureTextVisible {
          SecureField(placeholder, text: $text)
            .textInputAutocapitalization(.never)
        } else {
          TextField(placeholder, text: $text, axis: .vertical)
            .keyboardType(type.keyboardType)
            .textInputAutocapitalization(type == .name ? .words : .never)
            .lineLimit(1...lineLimit)
        }
      }
      .font(.body)
      .foregroundStyle(.primary)
      .textContentType(type.contentType)
      .autocorrectionDisabled(type != .name)

      if type == .password {
        Button {
          isSecureTextVisible.toggle()
        } label: {
          Image(systemName: isSecureTextVisible ? "eye.slash.fill" : "eye.fill")
            .foregroundStyle(.secondary)
            .frame(minWidth: Layout.minTapTarget, minHeight: Layout.minTapTarget)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isSecureTextVisible ? "Hide password" : "Show password")
        .padding(.vertical, -Spacing.sm)
      }
    }
    .padding(Spacing.md)
    .background(
      RoundedRectangle(cornerRadius: Radius.sm)
        .fill(Color.subtleFill.opacity(0.5))
    )
    .overlay(
      RoundedRectangle(cornerRadius: Radius.sm)
        .stroke(Color.hairline, lineWidth: 1)
    )
  }
}

// MARK: - Previews
#Preview {
  @Previewable @State var name = ""
  @Previewable @State var email = ""
  @Previewable @State var password = ""

  VStack(spacing: Spacing.md) {
    AppTextField(type: .name, placeholder: "Name", lineLimit: 6, text: $name)
    AppTextField(type: .email, placeholder: "Email", text: $email)
    AppTextField(type: .password, placeholder: "Password", text: $password)
  }
  .padding()
}
