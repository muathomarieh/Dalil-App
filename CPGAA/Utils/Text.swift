//
//  TextStyle.swift
//  CPGAA
//
//  Created by Muath Omarieh on 09/01/2026.
//


struct TextStyle: ViewModifier {
  func body(content: Content) -> some View {
    content
      .font(.system(.body, design: .serif))
      .italic()
      .foregroundColor(.font)
      .lineSpacing(4)
      .fixedSize(horizontal: false, vertical: true)
  }
}

extension Text {
  func customTextStyle() -> some View {
    self.modifier(TextStyle())
  }
}