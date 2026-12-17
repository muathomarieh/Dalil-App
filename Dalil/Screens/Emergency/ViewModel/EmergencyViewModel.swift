//
//  EmergencyViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 17/12/2026.
//

import Foundation

/// The Emergency screen: calling 911 needs nothing from here; this finds where the user is (to read
/// out or share) and the nearest hospitals.
@Observable
final class EmergencyViewModel {

  enum LocationState: Equatable {
    case locating
    case located(EmergencyLocation)
    /// Location is off for Dalil: the screen offers Settings.
    case denied
    case unavailable
  }

  enum HospitalsState: Equatable {
    /// Waiting for the user's location.
    case waiting
    case searching
    case found([NearbyHospital])
    case failed
  }

  // MARK: - Properties
  private(set) var location: LocationState = .locating
  private(set) var hospitals: HospitalsState = .waiting

  /// The located spot, if there is one.
  var currentLocation: EmergencyLocation? {
    if case .located(let location) = location { location } else { nil }
  }

  // MARK: - Dependencies
  private let service: EmergencyServiceProtocol

  // MARK: - Init
  init(service: EmergencyServiceProtocol) {
    self.service = service
  }

  // MARK: - Methods
  /// Finds the user, then the hospitals around them. Safe to call again ("Try Again").
  func load() async {
    location = .locating
    hospitals = .waiting
    let found: EmergencyLocation
    do {
      found = try await service.currentLocation()
    } catch {
      location = error as? EmergencyLocationError == .denied ? .denied : .unavailable
      return
    }
    location = .located(found)
    hospitals = .searching
    do {
      hospitals = .found(try await service.nearbyHospitals(around: found))
    } catch {
      hospitals = .failed
    }
  }
}
