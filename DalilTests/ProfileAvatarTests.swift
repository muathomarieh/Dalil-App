//
//  ProfileAvatarTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation
import Testing
import UIKit
@testable import Dalil

// MARK: - Avatar (AppViewModel)

@MainActor
struct ProfileAvatarTests {

  private let photo = ImageUpload(data: Data([0xFF, 0xD8, 0xFF]), contentType: .jpeg)

  /// A signed-in `AppViewModel` over the sample traveler, with `userService` swapped for a fake.
  private func makeAppViewModel(_ userService: UserServiceProtocol) async -> AppViewModel {
    let store = SampleData.makeStore(signedIn: true)
    let achievements = AchievementService(repository: InMemoryAchievementRepository(store: store))
    let viewModel = AppViewModel(authService: InMemoryAuthService(store: store),
                                 userService: userService,
                                 achievementService: achievements)
    while viewModel.user == nil { await Task.yield() }
    return viewModel
  }

  @Test func uploadShowsProgressThenTheNewPhoto() async {
    let service = FakeAvatarUserService(holdsUpload: true)
    let viewModel = await makeAppViewModel(service)
    #expect(viewModel.user?.avatarURL == SampleData.traveler.avatarURL)

    let upload = Task { await viewModel.updateAvatar(photo) }
    await service.waitForUpload()
    #expect(viewModel.isUploadingAvatar)

    // A second pick while uploading is ignored.
    await viewModel.updateAvatar(photo)
    #expect(service.uploads.count == 1)

    service.finishUpload()
    await upload.value
    #expect(!viewModel.isUploadingAvatar)
    #expect(viewModel.user?.avatarURL == FakeAvatarUserService.newURL)
    #expect(viewModel.avatarErrorMessage == nil)
    #expect(service.uploads == [photo])
  }

  @Test func failedUploadKeepsTheOldPhotoAndShowsAnError() async {
    let service = FakeAvatarUserService(avatarError: DataError.validation(reason: "Images must be 10 MB or smaller."))
    let viewModel = await makeAppViewModel(service)

    await viewModel.updateAvatar(photo)
    #expect(!viewModel.isUploadingAvatar)
    #expect(viewModel.user?.avatarURL == SampleData.traveler.avatarURL)
    #expect(viewModel.avatarErrorMessage != nil)
    // Profile-edit errors stay separate.
    #expect(viewModel.errorMessage == nil)

    // The next successful upload clears the error.
    service.avatarError = nil
    await viewModel.updateAvatar(photo)
    #expect(viewModel.avatarErrorMessage == nil)
    #expect(viewModel.user?.avatarURL == FakeAvatarUserService.newURL)
  }

  @Test func unreadablePhotoShowsAnErrorWithoutUploading() async {
    let service = FakeAvatarUserService()
    let viewModel = await makeAppViewModel(service)

    viewModel.avatarPhotoUnreadable()
    #expect(viewModel.avatarErrorMessage != nil)
    #expect(service.uploads.isEmpty)
  }

  @Test func inMemoryUploadUpdatesTheProfileAndItsPosts() async throws {
    let store = SampleData.makeStore(signedIn: true)
    let service = UserService(repository: InMemoryUserRepository(store: store), uploads: InMemoryUploadRepository())
    let viewModel = await makeAppViewModel(service)

    await viewModel.updateAvatar(photo)
    let url = try #require(viewModel.user?.avatarURL)
    #expect(url != SampleData.traveler.avatarURL)
    #expect(try Data(contentsOf: #require(URL(string: url))) == photo.data)

    // Community shows the new photo on the author's posts.
    let posts = PostService(repository: InMemoryPostRepository(store: store), uploads: InMemoryUploadRepository())
    let page = try await posts.getPosts(PostFilter(authorId: SampleData.traveler.id), cursor: nil)
    #expect(!page.items.isEmpty)
    #expect(page.items.allSatisfy { $0.author.avatarURL == url })
  }

  // MARK: - Square crop

  @Test func avatarPhotosAreCenterCroppedSquaresWithinTheMaxSide() async throws {
    let wide = UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 2000),
                                       format: { let f = UIGraphicsImageRendererFormat.default(); f.scale = 1; return f }())
      .image { context in
        UIColor.red.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 3000, height: 2000))
      }
    let encoded = try #require(await ImageEncoder.squareJPEGUpload(from: wide))
    #expect(encoded.preview.size == CGSize(width: ImageEncoder.avatarSide, height: ImageEncoder.avatarSide))
    #expect(encoded.upload.contentType == .jpeg)

    // Smaller photos are cropped but not upscaled.
    let small = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 500),
                                        format: { let f = UIGraphicsImageRendererFormat.default(); f.scale = 1; return f }())
      .image { _ in }
    let smallEncoded = try #require(await ImageEncoder.squareJPEGUpload(from: small))
    #expect(smallEncoded.preview.size == CGSize(width: 300, height: 300))
  }
}

// MARK: - Test Doubles

/// `UserServiceProtocol` whose avatar upload can fail or be held open to observe progress.
@MainActor
private final class FakeAvatarUserService: UserServiceProtocol {

  static let newURL = "https://example.com/avatars/new.jpg"

  var avatarError: Error?
  private(set) var uploads: [ImageUpload] = []
  private let holdsUpload: Bool
  private var uploadGate: CheckedContinuation<Void, Never>?
  private var uploadStarted: CheckedContinuation<Void, Never>?

  init(avatarError: Error? = nil, holdsUpload: Bool = false) {
    self.avatarError = avatarError
    self.holdsUpload = holdsUpload
  }

  func waitForUpload() async {
    if uploadGate != nil { return }
    await withCheckedContinuation { uploadStarted = $0 }
  }

  func finishUpload() {
    uploadGate?.resume()
    uploadGate = nil
  }

  func updateAvatar(_ image: ImageUpload) async throws -> UserModel {
    uploads.append(image)
    if holdsUpload {
      await withCheckedContinuation { continuation in
        uploadGate = continuation
        uploadStarted?.resume()
        uploadStarted = nil
      }
    }
    if let avatarError { throw avatarError }
    var user = SampleData.traveler
    user.avatarURL = Self.newURL
    return user
  }

  func getCurrentUser() async throws -> UserModel { SampleData.traveler }
  func updateProfile(displayName: String?, bio: String?) async throws -> UserModel { SampleData.traveler }
  func updateSettings(_ settings: UserSettings) async throws -> UserModel { SampleData.traveler }
  func getUserSummary(id: String) async throws -> UserSummary { SampleData.traveler.summary }
  func getProfile(id: String) async throws -> PublicProfile { throw DataError.notFound }
}
