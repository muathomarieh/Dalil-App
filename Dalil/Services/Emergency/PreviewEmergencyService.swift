//
//  PreviewEmergencyService.swift
//  Dalil
//
//  Created by Muath Omarieh on 17/12/2026.
//

import Foundation

/// A fixed spot in downtown Amman and two hospitals, for `#Preview`s and tests. Never asks for location.
nonisolated final class PreviewEmergencyService: EmergencyServiceProtocol {

  // MARK: - Properties
  static let sampleLocation = EmergencyLocation(latitude: 31.95220, longitude: 35.93330,
                                                address: "King Faisal Street, Amman")
  static let sampleHospitals = [
    NearbyHospital(name: "Al Bashir Hospital", phone: nil, latitude: 31.94410, longitude: 35.94060, distance: 1_150),
    NearbyHospital(name: "Jordan Hospital", phone: nil, latitude: 31.96820, longitude: 35.89650, distance: 3_850)
  ]

  // MARK: - Private Properties
  private let location: Result<EmergencyLocation, EmergencyLocationError>
  private let hospitals: [NearbyHospital]

  // MARK: - Init
  init(location: Result<EmergencyLocation, EmergencyLocationError> = .success(sampleLocation),
       hospitals: [NearbyHospital] = sampleHospitals) {
    self.location = location
    self.hospitals = hospitals
  }

  // MARK: - Methods
  func currentLocation() async throws -> EmergencyLocation {
    try location.get()
  }

  func nearbyHospitals(around location: EmergencyLocation) async throws -> [NearbyHospital] {
    hospitals
  }
}
