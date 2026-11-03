//
//  AppTextField.swift
//  CPGAA
//
//  Created by Muath Omarieh on 27/01/2026.
//

import SwiftUI

struct AppTextField: View {
  
  // MARK: - Properties
  let type: TextFieldType
  let placeholder: String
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
  }
  
  // MARK: - Private Properties
  @State private var isSecureTextVisible = false
  
  // MARK: - Body
  var body: some View {
    HStack {
      if type == .password && !isSecureTextVisible {
        SecureField(placeholder, text: $text)
          .foregroundColor(.primary)
          .font(.system(size: 16))
          .autocorrectionDisabled()
          .textInputAutocapitalization(.never)
      } else {
        TextField(placeholder, text: $text, axis: .vertical)
          .foregroundColor(.primary)
          .font(.system(size: 16))
          .keyboardType(type.keyboardType)
          .autocorrectionDisabled(type == .email)
          .textInputAutocapitalization(type == .email ? .never : .words)
          .lineLimit(1...lineLimit)
      }
      
      if type == .password {
        Button(action: {
          isSecureTextVisible.toggle()
        }) {
          Image(systemName: isSecureTextVisible ? "eye.slash.fill" : "eye.fill")
            .foregroundColor(.secondary)
            .font(.system(size: 16))
        }
      }
    }
    .padding(.horizontal)
    .padding(.vertical)
    //.frame(height: 60)
    .background(
      ZStack {
        RoundedRectangle(cornerRadius: 12)
          .fill(Color.white.opacity(0.05))
        
        RoundedRectangle(cornerRadius: 12)
          .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
      }
      
    )
    
  }
}

// MARK: - Previews
#Preview {
  ContentView()
}


struct ContentView: View {
  @State private var email = ""
  @State private var password = ""
  @State private var name = ""
  
  var body: some View {
    VStack(spacing: 16) {
      AppTextField(type: .name, placeholder: "Name", lineLimit: 6, text: $name)
      AppTextField(type: .email, placeholder: "Email", text: $email)
      AppTextField(type: .password, placeholder: "Password", text: $password)
    }
    .padding()
  }
}
