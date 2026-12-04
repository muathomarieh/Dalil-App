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
  /// The "Listen" control; `nil` while the place has no narration.
  private(set) var narration: NarrationViewModel?
  /// The Reviews tab; loads on first appearance.
  let reviews: ReviewsViewModel

  let placeId: String

  // MARK: - Dependencies
  private let placeService: PlaceServiceProtocol
  private let makeNarrationPlayer: @MainActor () -> NarrationPlayerProtocol

  // MARK: - Init
  init(placeId: String, placeService: PlaceServiceProtocol, reviewService: ReviewServiceProtocol,
       makeNarrationPlayer: @escaping @MainActor () -> NarrationPlayerProtocol = { AVNarrationPlayer() }) {
    self.placeId = placeId
    self.placeService = placeService
    self.makeNarrationPlayer = makeNarrationPlayer
    self.reviews = ReviewsViewModel(placeId: placeId, reviewService: reviewService)
    reviews.onChange = { [weak self] in await self?.refreshRating() }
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
      let place = try await placeService.getPlace(id: placeId)
      self.place = place
      updateNarration(url: place.narrationURL)
    } catch is CancellationError {
    } catch DataError.notFound {
      errorMessage = String(localized: "This place is no longer available.")
    } catch {
      errorMessage = error.localizedDescription
    }
    isLoading = false
  }

  /// The server derives `rating` / `reviewCount` from the reviews: reload them after a write.
  func refreshRating() async {
    guard let fresh = try? await placeService.getPlace(id: placeId) else { return }
    place?.rating = fresh.rating
    place?.reviewCount = fresh.reviewCount
  }

  // MARK: - Narration
  /// Called when the screen goes away.
  func stopNarration() {
    narration?.stop()
  }

  /// A player is created only when there is something to play; a reload keeps the running one.
  private func updateNarration(url: URL?) {
    guard narration?.url != url else { return }
    narration?.stop()
    narration = url.map { NarrationViewModel(url: $0, player: makeNarrationPlayer()) }
  }
}
