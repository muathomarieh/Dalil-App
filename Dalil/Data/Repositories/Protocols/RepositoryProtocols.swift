//
//  RepositoryProtocols.swift
//  Dalil
//
//  Created by Muath Omarieh on 09/02/2026.
//

import Foundation

// Repositories speak domain models only and throw `DataError`.
// Implementations: `Supabase*Repository` (the backend) and `InMemory*Repository` (previews, tests, offline fallback).

// MARK: - Auth Repository Protocol (§1)
/// The backend's identity API. The session (tokens) never leaves the implementation: it persists and
/// refreshes itself (supabase-swift keeps it in the Keychain). `RemoteAuthService` builds on this;
/// in-memory builds use `InMemoryAuthService` instead.
protocol AuthRepositoryProtocol: Sendable {
  /// A session is stored on this device (it may still need a refresh). Checked at launch.
  var hasStoredSession: Bool { get }
  /// Emits when the backend ends the stored session on its own (refresh token revoked, user deleted).
  func sessionEnded() -> AsyncStream<Void>
  func signIn(email: String, password: String) async throws
  /// `false` when the account must confirm its email before it can sign in (no session yet).
  func signUp(email: String, password: String, displayName: String, userType: UserType) async throws -> Bool
  /// `nonce` is the raw value whose SHA-256 was put in the provider request.
  func signIn(with provider: IdentityProvider, idToken: String, accessToken: String?, nonce: String?) async throws
  /// First Apple / Google sign-in only; ignored once the account type was chosen.
  func chooseUserType(_ userType: UserType) async throws
  /// Revokes this device's session (best effort) and always clears it locally.
  func signOut() async
  /// Emails a password-reset link that opens the app at `redirectTo` (`DeepLink.resetPassword`).
  func sendPasswordReset(email: String, redirectTo: URL) async throws
  /// Signs in with the one-time code of a password-reset link.
  func signIn(fromPasswordResetLink url: URL) async throws
  /// Sets a new password for the signed-in user.
  func updatePassword(_ password: String) async throws
}

// MARK: - User Repository Protocol (§2)
protocol UserRepositoryProtocol: Sendable {
  /// The signed-in user (`GET /me`)
  func me() async throws -> UserModel
  func updateMe(_ update: UserProfileUpdate) async throws -> UserModel
  /// Deletes the signed-in account and everything it owns (`DELETE /me`)
  func deleteMe() async throws
  func summary(id: String) async throws -> UserSummary
  /// Any user's public profile (signed in only).
  func profile(id: String) async throws -> PublicProfile
}

// MARK: - Place Repository Protocol (§3)
protocol PlaceRepositoryProtocol: Sendable {
  func list(category: PlaceCategory?, query: String?, cursor: String?, limit: Int) async throws -> Page<Place>
  /// Ordered by `rating * reviewCount` desc
  func trending(limit: Int) async throws -> [Place]
  func get(id: String) async throws -> Place
}

// MARK: - AR Experience Repository Protocol (§3)
protocol ARExperienceRepositoryProtocol: Sendable {
  func getByPlace(placeId: String) async throws -> ARExperience
  /// Grants the `first-ar` achievement once; `true` when it was newly granted.
  func recordView(experienceId: String) async throws -> Bool
}

// MARK: - Post Repository Protocol (§4)
protocol PostRepositoryProtocol: Sendable {
  func list(_ filter: PostFilter, cursor: String?, limit: Int) async throws -> Page<Post>
  func get(id: String) async throws -> Post
  func create(_ draft: PostDraft) async throws -> Post
  func update(id: String, _ update: PostUpdate) async throws -> Post
  func delete(id: String) async throws
  /// Idempotent like / unlike; the server owns the count.
  func setLiked(_ liked: Bool, postId: String) async throws -> PostLikeState
}

// MARK: - Post Comment Repository Protocol
protocol PostCommentRepositoryProtocol: Sendable {
  /// A post's comments, oldest first.
  func list(postId: String, cursor: String?, limit: Int) async throws -> Page<PostComment>
  /// `text` is already trimmed and 1–500 characters. A missing post is `DataError.notFound`.
  func create(postId: String, text: String) async throws -> PostComment
  /// Allowed for the comment's author, the post's author and admins; anyone else gets
  /// `DataError.notFound`.
  func delete(id: String) async throws
}

// MARK: - Achievement Repository Protocol (§2, §5)
protocol AchievementRepositoryProtocol: Sendable {
  func getAll() async throws -> [Achievement]
  /// Achievements earned by the signed-in user (`GET /me/achievements`)
  func mine() async throws -> [Achievement]
  /// Achievements another user has earned, newest first (public to signed-in users).
  func earned(by userId: String) async throws -> [Achievement]
}

// MARK: - Photo Challenge Repository Protocol
protocol PhotoChallengeRepositoryProtocol: Sendable {
  /// Records a confirmed Photo Challenge for the signed-in user. Idempotent per place: the first call
  /// pays XP, later ones report `alreadyCompleted`.
  func complete(placeId: String) async throws -> PhotoChallengeReward
}

// MARK: - Review Repository Protocol
protocol ReviewRepositoryProtocol: Sendable {
  /// Newest first.
  func list(placeId: String, cursor: String?, limit: Int) async throws -> Page<Review>
  /// The signed-in user's review of the place, if any.
  func mine(placeId: String) async throws -> Review?
  func create(placeId: String, _ draft: ReviewDraft) async throws -> Review
  /// Author only; anyone else gets `DataError.notFound`.
  func update(id: String, _ draft: ReviewDraft) async throws -> Review
  func delete(id: String) async throws
}

// MARK: - Bug Report Repository Protocol
protocol BugReportRepositoryProtocol: Sendable {
  /// Sends a report as the signed-in user.
  func submit(_ draft: BugReportDraft) async throws
}

// MARK: - AI Chat Repository Protocol (docs/AI_PLAN.md)
protocol AIChatRepositoryProtocol: Sendable {
  /// Streams the guide's reply. Cancelling the consuming task stops the request.
  /// Fails with `DataError` (`.validation` carries the server's message, e.g. the daily limit).
  func streamReply(to request: AIChatRequest) -> AsyncThrowingStream<AIChatEvent, Error>
}

// MARK: - Speech Synthesis Repository Protocol
protocol SpeechSynthesisRepositoryProtocol: Sendable {
  /// Streams the spoken `request.text` as raw PCM: signed 16-bit little-endian, mono, 24 kHz, in
  /// chunks of whole samples. Cancelling the consuming task stops the request.
  /// Fails with `DataError` (`.validation` carries the server's message, e.g. the daily voice limit).
  func streamSpeech(_ request: SpeechRequest) -> AsyncThrowingStream<Data, Error>
}

// MARK: - Speech Recognition Repository Protocol
/// Server speech-to-text for the Apple Watch, which has no Speech framework (`ai-transcribe`).
protocol SpeechRecognitionRepositoryProtocol: Sendable {
  /// The words in `request.audio`, trimmed; empty when nothing was understood.
  /// Fails with `DataError` (`.validation` carries the server's message, e.g. the daily limit).
  func transcribe(_ request: TranscriptionRequest) async throws -> String
}

// MARK: - Watch Link Repository Protocol
/// Hands the signed-in user's session to their Apple Watch (`watch-session`).
protocol WatchLinkRepositoryProtocol: Sendable {
  /// A one-time token the watch exchanges for its own session. `DataError.unauthorized` when signed out.
  func makeWatchSignInToken() async throws -> WatchSignInToken
}

// MARK: - Upload Repository Protocol (§6)
protocol UploadRepositoryProtocol: Sendable {
  /// Uploads the bytes (two-step `/uploads` flow) and returns the public URL to reference later.
  func upload(_ image: ImageUpload, kind: UploadKind) async throws -> String
}

// MARK: - §7 Store
// Commerce repositories (products, cart, orders, entitlements) are added in their own files
// under `Repositories/Protocols/Commerce/` with matching `API`/`InMemory` implementations.
