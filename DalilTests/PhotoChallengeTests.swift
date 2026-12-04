//
//  PhotoChallengeTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 02/12/2026.
//

import CoreML
import Foundation
import Testing
import UIKit
@testable import Dalil

// MARK: - View Model

@MainActor
struct PhotoChallengeViewModelTests {

  private let photo = ImageUpload(data: Data([0xFF, 0xD8, 0xFF]), contentType: .jpeg)
  private var petra: Place { SampleData.places.first { $0.id == "petra" }! }

  @Test func confidentMatchCompletesTheChallenge() async {
    let service = FakeLandmarkRecognitionService(.success(.of("petra", 0.91)))
    let viewModel = PhotoChallengeViewModel(place: petra, recognitionService: service, challengeService: FakePhotoChallengeService())
    #expect(viewModel.isRecognitionAvailable)
    #expect(!viewModel.canShare)

    await viewModel.submit(photo)

    #expect(viewModel.phase == .matched(confidence: 0.91))
    #expect(viewModel.canShare)
    #expect(service.recognizedImages == [photo.data])
  }

  @Test func confidentOtherAnswerIsAMismatch() async {
    let service = FakeLandmarkRecognitionService(.success(.of(nil, 0.95)), .success(.of("qasr-kharana", 0.88)))
    let viewModel = PhotoChallengeViewModel(place: petra, recognitionService: service, challengeService: FakePhotoChallengeService())

    await viewModel.submit(photo)
    #expect(viewModel.phase == .mismatch)

    await viewModel.submit(photo)
    #expect(viewModel.phase == .mismatch, "another supported place is still not this place")
    #expect(!viewModel.canShare)
  }

  @Test func lowConfidenceIsUnsureEvenWhenTheTopAnswerIsRight() async {
    let service = FakeLandmarkRecognitionService(.success(.of("petra", 0.69)), .success(.of(nil, 0.4)))
    let viewModel = PhotoChallengeViewModel(place: petra, recognitionService: service, challengeService: FakePhotoChallengeService())

    await viewModel.submit(photo)
    #expect(viewModel.phase == .unsure)

    await viewModel.submit(photo)
    #expect(viewModel.phase == .unsure)
    #expect(!viewModel.canShare)
  }

  @Test func thresholdIsInclusive() {
    #expect(PhotoChallengeViewModel.phase(for: .of("petra", 0.7), placeSlug: "petra") == .matched(confidence: 0.7))
    #expect(PhotoChallengeViewModel.phase(for: .of("petra", 0.699), placeSlug: "petra") == .unsure)
  }

  @Test func matchesBySlugWhenTheIdIsAUUID() async {
    let remote = petra.with(id: "0f0e2c4e-6a71-4a55-8f0e-4d1a3e9b6c21", slug: "petra")
    let viewModel = PhotoChallengeViewModel(place: remote, recognitionService: FakeLandmarkRecognitionService(.success(.of("petra", 0.9))), challengeService: FakePhotoChallengeService())
    #expect(viewModel.isRecognitionAvailable)

    await viewModel.submit(photo)
    #expect(viewModel.phase == .matched(confidence: 0.9))
  }

  @Test func errorsAreShownAndResetClearsThePhoto() async {
    let service = FakeLandmarkRecognitionService(.failure(LandmarkRecognitionError.modelUnavailable))
    let viewModel = PhotoChallengeViewModel(place: petra, recognitionService: service, challengeService: FakePhotoChallengeService())

    await viewModel.submit(photo)
    #expect(viewModel.phase == .failed(message: "Photo recognition isn't available right now."))
    #expect(viewModel.photo == photo)

    viewModel.reset()
    #expect(viewModel.phase == .ready)
    #expect(viewModel.photo == nil)
  }

  @Test func unsupportedPlaceSkipsRecognitionButCanShare() async {
    let service = FakeLandmarkRecognitionService()
    let viewModel = PhotoChallengeViewModel(place: petra.with(id: "wadi-rum", slug: "wadi-rum"), recognitionService: service, challengeService: FakePhotoChallengeService())
    #expect(!viewModel.isRecognitionAvailable)

    await viewModel.submit(photo)
    #expect(viewModel.phase == .ready)
    #expect(service.recognizedImages.isEmpty)
    #expect(viewModel.canShare)
  }

  @Test func shareFillsThePostWithPhotoPlaceAndCaption() async {
    let store = SampleData.makeStore(signedIn: true)
    let addPost = AddPostViewModel(
      postService: PostService(repository: InMemoryPostRepository(store: store), uploads: InMemoryUploadRepository()),
      placeService: PlaceService(repository: InMemoryPlaceRepository(store: store))
    )
    let viewModel = PhotoChallengeViewModel(place: petra, recognitionService: FakeLandmarkRecognitionService(.success(.of("petra", 0.97))), challengeService: FakePhotoChallengeService())
    await viewModel.submit(photo)

    viewModel.prepareShare(addPost)

    #expect(addPost.taggedPlace?.id == "petra")
    #expect(addPost.images == [photo])
    #expect(addPost.hashtags == ["PhotoChallenge"])
    #expect(addPost.canPost)
  }
}

// MARK: - Bundled Model

@MainActor
struct LandmarkModelTests {

  @Test func bundledModelHasTheExpectedLabelsAndThreshold() throws {
    let url = try #require(Bundle.main.url(forResource: "LandmarkClassifier", withExtension: "mlmodelc"))
    let model = try MLModel(contentsOf: url)
    let labels = try #require(model.modelDescription.classLabels as? [String])
    #expect(Set(labels) == CoreMLLandmarkRecognitionService().supportedPlaceSlugs.union(["other"]))

    let metadata = try #require(model.modelDescription.metadata[.creatorDefinedKey] as? [String: String])
    let threshold = try #require(metadata["confidenceThreshold"].flatMap(Double.init))
    #expect((0.3...0.99).contains(threshold))
  }

  @Test func classifiesAnImageOnDevice() async throws {
    let image = UIGraphicsImageRenderer(size: CGSize(width: 320, height: 240)).image { context in
      UIColor.systemTeal.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 320, height: 240))
    }
    let data = try #require(image.jpegData(compressionQuality: 0.9))

    let prediction = try await CoreMLLandmarkRecognitionService().recognize(imageData: data)

    #expect((0...1).contains(prediction.confidence))
    #expect(prediction.placeSlug == nil || ["petra", "qusayr-amra", "qasr-kharana"].contains(prediction.placeSlug!))
  }

  @Test func rejectsBytesThatAreNotAnImage() async {
    await #expect(throws: LandmarkRecognitionError.unreadableImage) {
      try await CoreMLLandmarkRecognitionService().recognize(imageData: Data("not an image".utf8))
    }
  }
}
