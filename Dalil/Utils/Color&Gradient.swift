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
  
  static let backgroundGradient = LinearGradient(colors: [
    Color.darkSlate,
    Color.mediumSlate,
    Color.lightSlate
  ], startPoint: .top, endPoint: .bottom)
  
  
  static let backGroundShadowingGradient = LinearGradient(
    gradient: Gradient(colors: [
      Color.darkSlate.opacity(0.35),
      Color.darkSlate.opacity(0)
    ]),
    startPoint: .top,
    endPoint: .bottom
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
  
  static let borderGradient = LinearGradient(
    colors: [
      Color.primary.opacity(0.7),
      Color.primary.opacity(0.2),
    ],
    startPoint: .topLeading,
    endPoint: .bottomTrailing
  )
  
}

extension RadialGradient {
  static let gradientGlowBehindRobot = RadialGradient(
    gradient: Gradient(stops: [
      .init(color: Color(red: 0.65, green: 0.80, blue: 1.0).opacity(0.9), location: 0.0),
      .init(color: Color(red: 0.50, green: 0.70, blue: 1.0).opacity(0.7), location: 0.25),
      .init(color: Color(red: 0.52, green: 0.86, blue: 0.98).opacity(0.6), location: 0.5),                 .init(color: Color(red: 0.62, green: 0.40, blue: 1.0).opacity(0.45), location: 0.75),
      .init(color: Color(red: 0.20, green: 0.30, blue: 0.60).opacity(0.25), location: 1.0)
    ]),
    center: .center,
    startRadius: 10,
    endRadius: 180
  )
}
