//
//  DeepLink.swift
//  Dalil
//
//  Created by Muath Omarieh on 17/12/2026.
//

import Foundation

/// The `dalil://` links the widgets (and Control Center) open the app with.
nonisolated enum DeepLink: Equatable, Sendable {
  /// `dalil://place/<id>`: a place's page.
  case place(id: String)
  /// `dalil://emergency`: call 911, your location, nearby hospitals.
  case emergency
  /// `dalil://ask`: the oryx starts listening for a question.
  case askGuide

  static let scheme = "dalil"

  init?(url: URL) {
    guard url.scheme?.lowercased() == Self.scheme else { return nil }
    let parts = url.pathComponents.filter { $0 != "/" }
    switch url.host()?.lowercased() {
    case "place":
      guard let id = parts.first, !id.isEmpty else { return nil }
      self = .place(id: id)
    case "emergency":
      self = .emergency
    case "ask":
      self = .askGuide
    default:
      return nil
    }
  }

  var url: URL {
    switch self {
    case .place(let id):
      var components = URLComponents()
      components.scheme = Self.scheme
      components.host = "place"
      components.path = "/\(id)"
      return components.url!
    case .emergency:
      return URL(string: "\(Self.scheme)://emergency")!
    case .askGuide:
      return URL(string: "\(Self.scheme)://ask")!
    }
  }
}
