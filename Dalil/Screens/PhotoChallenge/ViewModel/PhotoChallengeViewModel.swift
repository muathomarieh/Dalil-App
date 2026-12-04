//
//  PhotoChallengeViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation

@MainActor
@Observable
final class PhotoChallengeViewModel {

  enum Phase: Equatable {
    /// Waiting for a photo.
    case ready
    case recognizing
    /// The photo shows this place. `confidence` is 0...1.
    case matched(confidence: Double)
    /// The model is confident the photo shows something else.
    case mismatch
    /// The model isn't confident either way.
    case unsure
    case failed(message: String)
  }

  /// Claiming the XP once the photo matched (`rpc/complete_photo_challenge`).
  enum RewardState: Equatable {
    case none
    case claiming
    /// `reward.alreadyCompleted`: this place was done before, no XP this time.
    case claimed(PhotoChallengeReward)
    case failed(message: String)
  }

  // MARK: - Properties
  let place: Place
  private(set) var phase: Phase = .ready
  private(set) var reward: RewardState = .none
  /// The photo being judged, kept for sharing to the community.
  private(set) var photo: ImageUpload?

  /// The model only knows a few places; elsewhere the challenge is just "share a photo".
  var isRecognitionAvailable: Bool {
    recognitionService.supportedPlaceSlugs.contains(placeSlug)
  }

  var canShare: Bool {
    if case .matched = phase { return true }
    return !isRecognitionAvailable && photo != nil
  }

  var isRecognizing: Bool { phase == .recognizing }

  /// XP was credited by this attempt (not a repeat of a completed place).
  var didEarnXP: Bool {
    if case .claimed(let reward) = reward { return !reward.alreadyCompleted }
    return false
  }

  // MARK: - Dependencies
  private let recognitionService: LandmarkRecognitionServiceProtocol
  private let challengeService: PhotoChallengeServiceProtocol

  // MARK: - Init
  init(place: Place, recognitionService: LandmarkRecognitionServiceProtocol, challengeService: PhotoChallengeServiceProtocol) {
    self.place = place
    self.recognitionService = recognitionService
    self.challengeService = challengeService
  }

  // MARK: - Actions

  /// Judges a photo the user just took or picked; a match claims the XP right away.
  func submit(_ photo: ImageUpload) async {
    self.photo = photo
    reward = .none
    guard isRecognitionAvailable else { return }
    phase = .recognizing
    do {
      let prediction = try await recognitionService.recognize(imageData: photo.data)
      phase = Self.phase(for: prediction, placeSlug: placeSlug)
    } catch is CancellationError {
      phase = .ready
    } catch {
      phase = .failed(message: error.localizedDescription)
    }
    if case .matched = phase {
      await claimReward()
    }
  }

  /// Records the success on the server, which pays the XP once per place. Also the retry after a failure.
  func claimReward() async {
    guard case .matched = phase, reward != .claiming else { return }
    reward = .claiming
    do {
      reward = .claimed(try await challengeService.complete(placeId: place.id))
    } catch is CancellationError {
      reward = .none
    } catch {
      reward = .failed(message: error.localizedDescription)
    }
  }

  /// Clears the photo for another attempt.
  func reset() {
    photo = nil
    phase = .ready
    reward = .none
  }

  /// Fills a new community post with the challenge photo, the place tag and a caption.
  func prepareShare(_ addPost: AddPostViewModel) {
    addPost.tag(place)
    if let photo {
      addPost.addImages([photo])
    }
    addPost.text = String(localized: "Photo Challenge complete at \(place.name)! #PhotoChallenge")
  }

  // MARK: - Helpers
  private var placeSlug: String { place.slug ?? place.id }

  static func phase(for prediction: LandmarkPrediction, placeSlug: String) -> Phase {
    guard prediction.isConfident else { return .unsure }
    return prediction.placeSlug == placeSlug ? .matched(confidence: prediction.confidence) : .mismatch
  }
}
