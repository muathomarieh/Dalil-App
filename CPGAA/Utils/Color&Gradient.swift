//
//  Color.swift
//  CPGAA
//
//  Created by Muath Omarieh on 09/01/2026.
//

import SwiftUI

extension Color {
  
  init(hex: String) {
    let scanner = Scanner(string: hex)
    _ = scanner.scanString("#")
    var rgb: UInt64 = 0
    scanner.scanHexInt64(&rgb)
    let r = Double((rgb >> 16) & 0xFF) / 255.0
    let g = Double((rgb >> 8) & 0xFF) / 255.0
    let b = Double(rgb & 0xFF) / 255.0
    self.init(red: r, green: g, blue: b)
  }
  
}

extension LinearGradient {
  static let coral = LinearGradient(
    gradient: Gradient(colors: [.primaryCoral, .primaryGradientEnd]),
    startPoint: .topLeading,
    endPoint: .bottomTrailing
  )
  
  static let backgroundGradient = LinearGradient(
    gradient: Gradient(
      colors: [
        Color.darkSlate,
        Color.mediumSlate,
        Color.lightSlate
      ]
    ),
    startPoint: .topLeading,
    endPoint: .bottomTrailing
  )
  
  static let gradientOverlay = LinearGradient(
    stops: [
      .init(color: .black.opacity(0.0), location: 0.0),
      .init(color: .black.opacity(0.15), location: 0.25),
      .init(color: .black.opacity(0.45), location: 0.55),
      .init(color: .black.opacity(0.75), location: 0.8),
      .init(color: .black.opacity(0.8), location: 1.0)
    ],
    startPoint: .top,
    endPoint: .bottom
  )
}
