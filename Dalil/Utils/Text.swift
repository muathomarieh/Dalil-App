//
//  TextStyle.swift
//  CPGAA
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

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

extension Double {
    func formattedKMB() -> String {
        let absValue = abs(self)

        switch absValue {
        case 1_000_000_000...:
            return "\(format(absValue / 1_000_000_000))B"
        case 1_000_000...:
            return "\(format(absValue / 1_000_000))M"
        case 1_000...:
            return "\(format(absValue / 1_000))K"
        default:
            return "\(format(absValue))"
        }
    }

    private func format(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.maximumFractionDigits = 1
        formatter.minimumFractionDigits = value.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 1
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}

