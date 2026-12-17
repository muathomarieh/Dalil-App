//
//  DeviceEmergencyService.swift
//  Dalil
//
//  Created by Muath Omarieh on 17/12/2026.
//

import CoreLocation
import MapKit

/// Core Location for where the user is and Apple Maps for the address and nearby hospitals. Location is
/// asked for only when the Emergency screen opens, and only while it is open.
nonisolated final class DeviceEmergencyService: EmergencyServiceProtocol {

  // MARK: - Private Properties
  /// How long to wait for a fix (including the permission prompt) before giving up.
  private let timeout: Duration
  /// How far to look for hospitals, in meters.
  private let searchRadius: CLLocationDistance = 25_000
  private let maxHospitals = 6

  // MARK: - Init
  init(timeout: Duration = .seconds(30)) {
    self.timeout = timeout
  }

  // MARK: - Methods
  func currentLocation() async throws -> EmergencyLocation {
    let timeout = timeout
    let fix = try await withThrowingTaskGroup(of: CLLocation.self) { group in
      group.addTask { try await Self.firstFix() }
      group.addTask {
        try await Task.sleep(for: timeout)
        throw EmergencyLocationError.unavailable
      }
      defer { group.cancelAll() }
      guard let fix = try await group.next() else { throw EmergencyLocationError.unavailable }
      return fix
    }
    return EmergencyLocation(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude,
                             address: await Self.address(of: fix))
  }

  func nearbyHospitals(around location: EmergencyLocation) async throws -> [NearbyHospital] {
    let here = CLLocation(latitude: location.latitude, longitude: location.longitude)
    // Apple Maps' hospital category also holds clinics and medical centers; the "hospital" text search
    // finds the real hospitals further out, so both run and named hospitals are listed first.
    let around = MKLocalPointsOfInterestRequest(center: here.coordinate, radius: searchRadius)
    around.pointOfInterestFilter = MKPointOfInterestFilter(including: [.hospital])
    let named = MKLocalSearch.Request()
    named.naturalLanguageQuery = "hospital"
    named.resultTypes = .pointOfInterest
    named.pointOfInterestFilter = MKPointOfInterestFilter(including: [.hospital])
    named.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: searchRadius * 2,
                                      longitudinalMeters: searchRadius * 2)
    async let nearby = Self.search(MKLocalSearch(request: around))
    async let hospitals = Self.search(MKLocalSearch(request: named))
    let items = try await nearby + hospitals

    var seen = Set<String>()
    let found = items.compactMap { item -> NearbyHospital? in
      guard let name = item.name, !name.isEmpty else { return nil }
      let spot = item.location
      let hospital = NearbyHospital(name: name, phone: item.phoneNumber,
                                    latitude: spot.coordinate.latitude, longitude: spot.coordinate.longitude,
                                    distance: spot.distance(from: here))
      guard hospital.distance <= searchRadius, seen.insert(hospital.id).inserted else { return nil }
      return hospital
    }
    let ranked = found.sorted { lhs, rhs in
      let (left, right) = (Self.isNamedHospital(lhs.name), Self.isNamedHospital(rhs.name))
      return left != right ? left : lhs.distance < rhs.distance
    }
    return Array(ranked.prefix(maxHospitals))
  }

  // MARK: - Private Methods
  /// The search's places; none found is an empty list, any other failure is offline.
  private static func search(_ search: MKLocalSearch) async throws -> [MKMapItem] {
    do {
      return try await search.start().mapItems
    } catch let error as MKError where error.code == .placemarkNotFound {
      return []
    } catch {
      throw DataError.network
    }
  }

  /// "Hospital" in the name, in English or Arabic (not a clinic or medical center).
  static func isNamedHospital(_ name: String) -> Bool {
    name.localizedCaseInsensitiveContains("hospital") || name.contains("مستشفى") || name.contains("مستشفي")
  }

  /// The first reasonably accurate fix (within 100 m), or the best of the first few.
  private static func firstFix() async throws -> CLLocation {
    let session = CLServiceSession(authorization: .whenInUse)
    defer { session.invalidate() }
    var best: CLLocation?
    var fixes = 0
    for try await update in CLLocationUpdate.liveUpdates() {
      try Task.checkCancellation()
      if update.authorizationDenied || update.authorizationDeniedGlobally { throw EmergencyLocationError.denied }
      guard let location = update.location, location.horizontalAccuracy >= 0 else { continue }
      if location.horizontalAccuracy <= 100 { return location }
      if location.horizontalAccuracy < best?.horizontalAccuracy ?? .infinity { best = location }
      fixes += 1
      if fixes >= 5, let best { return best }
    }
    throw EmergencyLocationError.unavailable
  }

  /// A short street address for `location`; `nil` when Apple Maps doesn't know it (or is offline).
  private static func address(of location: CLLocation) async -> String? {
    guard let request = MKReverseGeocodingRequest(location: location),
          let item = try? await request.mapItems.first else { return nil }
    return item.address?.shortAddress ?? item.address?.fullAddress
  }
}
