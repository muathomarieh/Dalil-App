//
//  EmergencyTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 17/12/2026.
//

import Foundation
import Testing
@testable import Dalil

// The Emergency screen: 911, the user's location to read out or share, and nearby hospitals.

struct EmergencyModelTests {

  @Test func callsJordansEmergencyNumber() {
    #expect(EmergencyNumber.jordan == "911")
    #expect(EmergencyNumber.callURL.absoluteString == "tel://911")
  }

  @Test func hospitalNumbersKeepOnlyWhatADialerUnderstands() {
    #expect(EmergencyNumber.callURL(for: "+962 6 123 4567")?.absoluteString == "tel://+96261234567")
    #expect(EmergencyNumber.callURL(for: "(06) 555-0100")?.absoluteString == "tel://065550100")
    #expect(EmergencyNumber.callURL(for: "—") == nil)
  }

  @Test func realHospitalsAreToldApartFromClinics() {
    #expect(DeviceEmergencyService.isNamedHospital("Al Bashir Hospital"))
    #expect(DeviceEmergencyService.isNamedHospital("مستشفى الأردن"))
    #expect(!DeviceEmergencyService.isNamedHospital("Noor Medical Center"))
    #expect(!DeviceEmergencyService.isNamedHospital("مركز صحي اللويبدة"))
  }

  @Test func locationReadsAsCoordinatesAndAMapsLink() {
    let location = EmergencyLocation(latitude: 31.952201, longitude: 35.933304, address: "King Faisal Street, Amman")
    #expect(location.coordinatesText == "31.95220, 35.93330")
    #expect(location.mapsURL.absoluteString.hasPrefix("https://maps.apple.com/?ll=31.952201,35.933304"))
    #expect(location.shareMessage.contains("King Faisal Street, Amman"))
    #expect(location.shareMessage.contains("31.95220, 35.93330"))
    #expect(location.shareMessage.contains(location.mapsURL.absoluteString))
  }
}

@MainActor
struct EmergencyViewModelTests {

  @Test func findsTheUserThenTheHospitals() async {
    let viewModel = EmergencyViewModel(service: PreviewEmergencyService())
    #expect(viewModel.location == .locating)
    await viewModel.load()
    #expect(viewModel.location == .located(PreviewEmergencyService.sampleLocation))
    #expect(viewModel.currentLocation == PreviewEmergencyService.sampleLocation)
    #expect(viewModel.hospitals == .found(PreviewEmergencyService.sampleHospitals))
  }

  @Test func locationOffOffersSettingsAndSkipsTheSearch() async {
    let viewModel = EmergencyViewModel(service: PreviewEmergencyService(location: .failure(.denied)))
    await viewModel.load()
    #expect(viewModel.location == .denied)
    #expect(viewModel.hospitals == .waiting)
    #expect(viewModel.currentLocation == nil)
  }

  @Test func noFixCanBeRetried() async {
    let viewModel = EmergencyViewModel(service: PreviewEmergencyService(location: .failure(.unavailable)))
    await viewModel.load()
    #expect(viewModel.location == .unavailable)
  }

  @Test func aFailedHospitalSearchStillShowsTheLocation() async {
    struct OfflineSearch: EmergencyServiceProtocol {
      func currentLocation() async throws -> EmergencyLocation { PreviewEmergencyService.sampleLocation }
      func nearbyHospitals(around location: EmergencyLocation) async throws -> [NearbyHospital] { throw DataError.network }
    }
    let viewModel = EmergencyViewModel(service: OfflineSearch())
    await viewModel.load()
    #expect(viewModel.currentLocation != nil)
    #expect(viewModel.hospitals == .failed)
  }
}
