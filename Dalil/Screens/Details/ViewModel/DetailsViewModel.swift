//
//  DetailsViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

@MainActor
@Observable
final class DetailsViewModel {

  // MARK: - Properties
  private(set) var place: Place?
  private(set) var isLoading = false
  private(set) var errorMessage: String?

  let placeId: String

  // MARK: - Dependencies
  private let placeService: PlaceServiceProtocol

  // MARK: - Init
  init(placeId: String, placeService: PlaceServiceProtocol) {
    self.placeId = placeId
    self.placeService = placeService
  }

  // MARK: - Load
  func load() async {
    guard place == nil, !isLoading else { return }
    await reload()
  }

  func reload() async {
    isLoading = true
    errorMessage = nil
    do {
      place = try await placeService.getPlace(id: placeId)
    } catch is CancellationError {
    } catch DataError.notFound {
      errorMessage = "This place is no longer available."
    } catch {
      errorMessage = error.localizedDescription
    }
    isLoading = false
  }
}
