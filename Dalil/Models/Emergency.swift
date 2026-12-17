//
//  Emergency.swift
//  Dalil
//
//  Created by Muath Omarieh on 17/12/2026.
//

import Foundation

/// Jordan's one emergency number: police, ambulance and civil defense (fire) all answer 911.
nonisolated enum EmergencyNumber {
  static let jordan = "911"
  static let callURL = URL(string: "tel://911")!

  /// A `tel:` link for `phone`, keeping only the characters a dialer understands; `nil` when nothing is left.
  static func callURL(for phone: String) -> URL? {
    let digits = phone.filter { $0.isASCII && ($0.isNumber || $0 == "+") }
    return digits.isEmpty ? nil : URL(string: "tel://\(digits)")
  }
}

/// Where the user is, to read out to the operator or send to someone.
nonisolated struct EmergencyLocation: Equatable, Sendable {
  let latitude: Double
  let longitude: Double
  /// Street, area and city when the map knows them.
  var address: String?

  /// "31.95220, 35.93330": five decimals is about one meter.
  var coordinatesText: String {
    String(format: "%.5f, %.5f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)
  }

  /// Opens a pin on this spot in Apple Maps (or the browser on other phones).
  var mapsURL: URL {
    URL(string: "https://maps.apple.com/?ll=\(latitude),\(longitude)&q=\(latitude),\(longitude)")!
  }

  /// The message "Share My Location" sends.
  var shareMessage: String {
    let place = address.map { "\($0)\n" } ?? ""
    return String(localized: "I need help. I'm here:") + "\n\(place)\(coordinatesText)\n\(mapsURL.absoluteString)"
  }
}

/// A hospital near the user, from Apple Maps.
nonisolated struct NearbyHospital: Identifiable, Equatable, Sendable {
  let name: String
  let phone: String?
  let latitude: Double
  let longitude: Double
  /// Straight-line distance from the user, in meters.
  let distance: Double

  var id: String { "\(name)|\(latitude)|\(longitude)" }
  var callURL: URL? { phone.flatMap(EmergencyNumber.callURL(for:)) }
}

/// Why the emergency screen couldn't find the user.
nonisolated enum EmergencyLocationError: Error, Equatable {
  /// Location is off for Dalil (or for the whole phone).
  case denied
  /// No fix in time (indoors, no signal).
  case unavailable
}
