//
//  EmergencyServiceProtocol.swift
//  Dalil
//
//  Created by Muath Omarieh on 17/12/2026.
//

import Foundation

// MARK: - Emergency Service Protocol
/// The Emergency screen's device side: where the user is and the hospitals around them. iPhone only
/// (kept out of the shared `ServiceProtocols.swift`, which the watch also compiles).
protocol EmergencyServiceProtocol: Sendable {
  /// The user's location, asking for permission the first time.
  /// - Throws: `EmergencyLocationError.denied` when location is off, `.unavailable` with no fix in time.
  func currentLocation() async throws -> EmergencyLocation
  /// Hospitals around `location`, nearest first.
  func nearbyHospitals(around location: EmergencyLocation) async throws -> [NearbyHospital]
}
