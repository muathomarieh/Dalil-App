//
//  AddPostViewModel.swift
//  Dalil
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

@MainActor
@Observable
final class AddPostViewModel {

  // MARK: - Properties
  var title = ""
  var text = ""
  var location = ""
  var category: CommunityCategories = .personal
  /// Attached photos, already encoded for upload.
  private(set) var images: [ImageUpload] = []

  private(set) var isSubmitting = false
  var errorMessage: String?

  let maxCharacters = PostDraft.maxTextLength
  let maxImages = PostDraft.maxImages

  var remainingCharacters: Int { maxCharacters - text.count }
  var remainingImageSlots: Int { max(0, maxImages - images.count) }

  /// Mirrors `PostService` validation so the Post button only enables when the server would accept it.
  var canPost: Bool {
    !isSubmitting &&
    (!trimmedText.isEmpty || !images.isEmpty) &&
    text.count <= maxCharacters &&
    images.count <= maxImages
  }

  var hasDraft: Bool {
    !title.isEmpty || !text.isEmpty || !images.isEmpty || !location.isEmpty
  }

  /// Hashtags parsed from the text, e.g. "#Petra" → "Petra" (deduplicated, case-insensitive).
  var hashtags: [String] {
    var seen = Set<String>()
    return text.split(whereSeparator: \.isWhitespace).compactMap { word in
      guard word.hasPrefix("#") else { return nil }
      let tag = String(word.dropFirst().filter { $0.isLetter || $0.isNumber || $0 == "_" })
      guard !tag.isEmpty, seen.insert(tag.lowercased()).inserted else { return nil }
      return tag
    }
  }

  // MARK: - Dependencies
  private let postService: PostServiceProtocol

  // MARK: - Init
  init(postService: PostServiceProtocol) {
    self.postService = postService
  }

  // MARK: - Actions

  /// Appends photos up to `maxImages`; oversize images are skipped with a message.
  func addImages(_ uploads: [ImageUpload]) {
    let accepted = uploads.filter { $0.data.count <= ImageUpload.maxBytes }
    if accepted.count < uploads.count {
      errorMessage = "Some photos are larger than 10 MB and were skipped."
    }
    images.append(contentsOf: accepted.prefix(remainingImageSlots))
  }

  func removeImage(at index: Int) {
    guard images.indices.contains(index) else { return }
    images.remove(at: index)
  }

  func insertHashtag() {
    if let last = text.last, !last.isWhitespace {
      text += " "
    }
    text += "#"
  }

  /// Publishes the post. Returns `true` on success so the screen can dismiss.
  @discardableResult
  func submit() async -> Bool {
    guard canPost else { return false }
    isSubmitting = true
    errorMessage = nil
    defer { isSubmitting = false }

    let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedLocation = location.trimmingCharacters(in: .whitespacesAndNewlines)
    let draft = PostDraft(
      title: trimmedTitle.isEmpty ? nil : trimmedTitle,
      text: trimmedText,
      hashtags: hashtags,
      category: category.postCategory,
      placeId: nil,
      location: trimmedLocation.isEmpty ? nil : trimmedLocation
    )

    do {
      _ = try await postService.createPost(draft, images: images)
      return true
    } catch {
      errorMessage = (error as? DataError) == .unauthorized
        ? "Sign in to share a post."
        : error.localizedDescription
      return false
    }
  }

  // MARK: - Helpers
  private var trimmedText: String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}
